import LuaCompletion
import Runestone
import UIKit

/// Shows where blocks start and end: highlights the partner of the block
/// keyword or bracket at the caret, and draws a marker along the edge of
/// the editor for each block that spans lines.
@MainActor
final class BlockMarkersController {
    private unowned let textView: LuaTextView
    let markersView = BlockMarkersView()

    private(set) var structure = LuaBlockStructure(tokens: [])
    private var textSnapshot: NSString = ""
    /// The block at the caret, if any.
    private(set) var activeBlock: LuaBlockStructure.Block?

    var display = BlockDisplay() {
        didSet {
            guard display != oldValue else { return }
            updateLayoutWidth()
            applyDisplay()
            updateHighlights()
        }
    }

    static let highlightPrefix = "block-match-"

    init(textView: LuaTextView) {
        self.textView = textView
        markersView.controller = self
        textView.addSubview(markersView)
        textView.blockMarkers = self
        applyDisplay()
    }

    func textDidChange() {
        let text = textView.text
        textSnapshot = text as NSString
        structure = LuaBlockStructure(text: text)
        updateLineInfo()
        updateLayoutWidth()
        updateHighlights()
        markersView.setNeedsDisplay()
    }

    func selectionDidChange() {
        updateHighlights()
    }

    // MARK: Highlights

    private func updateHighlights() {
        let selection = textView.selectedRange
        var block: LuaBlockStructure.Block?
        var unmatched: Range<Int>?
        let finding = textView.findInteraction?.isFindNavigatorVisible == true
        if display.highlightsMatches, !finding, selection.length == 0, selection.location != NSNotFound {
            let caret = selection.location
            block = structure.block(at: caret)
            if block == nil {
                unmatched = structure.unmatchedClosers.first { $0.lowerBound <= caret && caret <= $0.upperBound }
            }
        }
        if block != activeBlock {
            activeBlock = block
            markersView.setNeedsDisplay()
        }

        var ranges: [HighlightedRange] = []
        let matched = UIColor.systemBlue.withAlphaComponent(0.22)
        let missing = UIColor.systemRed.withAlphaComponent(0.25)
        if let block {
            // A block with no end, or an end with no start, shows in red.
            let color = block.closer == nil ? missing : matched
            let parts = block.isKeywordBlock ? block.parts : [block.opener] + (block.closer.map { [$0] } ?? [])
            for (index, part) in parts.enumerated() {
                ranges.append(HighlightedRange(id: Self.highlightPrefix + "\(index)",
                                               range: NSRange(location: part.lowerBound, length: part.count),
                                               color: color, cornerRadius: 3))
            }
        } else if let unmatched {
            ranges.append(HighlightedRange(id: Self.highlightPrefix + "0",
                                           range: NSRange(location: unmatched.lowerBound, length: unmatched.count),
                                           color: missing, cornerRadius: 3))
        }
        // Keep highlights that others, such as Find, put there.
        let others = textView.highlightedRanges.filter { !$0.id.hasPrefix(Self.highlightPrefix) }
        let current = textView.highlightedRanges.filter { $0.id.hasPrefix(Self.highlightPrefix) }
        if current != ranges {
            textView.highlightedRanges = others + ranges
        }
    }

    // MARK: Markers

    /// Markers sit in a strip between the line numbers and the code (or at
    /// the right edge), one column per nesting level, so that each level is
    /// at the same horizontal position everywhere in the file and outer
    /// markers enclose inner ones.
    static let columnSpacing: CGFloat = 5
    static let edgePadding: CGFloat = 3
    /// Room between the innermost column and the code, for its arms.
    static let armRoom: CGFloat = 5
    static let tickLength: CGFloat = 4
    /// Levels deeper than this share the innermost column.
    static let maxColumns = 6

    /// The width of the marker strip.
    private(set) var columnsWidth: CGFloat = 0
    /// UTF-16 offsets where lines start.
    private var lineStarts: [Int] = [0]
    /// Each line's indentation in characters, counting a tab as one
    /// indentation level; nil when the line is blank.
    private var lineIndents: [Int?] = [nil]

    private func updateLineInfo() {
        var starts = [0]
        let length = textSnapshot.length
        var location = 0
        while location < length {
            let found = textSnapshot.range(of: "\n", range: NSRange(location: location, length: length - location))
            if found.location == NSNotFound { break }
            starts.append(found.upperBound)
            location = found.upperBound
        }
        lineStarts = starts
        lineIndents = starts.enumerated().map { line, start in
            let end = line + 1 < starts.count ? starts[line + 1] - 1 : length
            var column = 0
            var i = start
            while i < end {
                let c = textSnapshot.character(at: i)
                if c == 0x20 { column += 1 } else if c == 0x09 { column += LuaIndenter.indentWidth } else { return column }
                i += 1
            }
            return nil
        }
    }

    /// The line, from 0, holding `location`.
    fileprivate func line(of location: Int) -> Int {
        var low = 0
        var high = lineStarts.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if lineStarts[mid] <= location { low = mid } else { high = mid - 1 }
        }
        return low
    }

    private func updateLayoutWidth() {
        var width: CGFloat = 0
        if display.showsMarkers {
            let depths = structure.blocks.lazy
                .filter { $0.isKeywordBlock && $0.closer != nil }
                .map(\.depth)
            if let deepest = depths.max() {
                let columns = min(deepest + 1, Self.maxColumns)
                width = 2 * Self.edgePadding + CGFloat(columns - 1) * Self.columnSpacing + Self.armRoom
            }
        }
        guard width != columnsWidth else { return }
        columnsWidth = width
        applyDisplay()
    }

    private func applyDisplay() {
        let width = display.showsMarkers ? columnsWidth : 0
        let isLeft = display.placement == .left
        var inset = textView.textContainerInset
        inset.left = 4 + (isLeft ? width : 0)
        inset.right = 8 + (isLeft ? 0 : width)
        if textView.textContainerInset != inset {
            textView.textContainerInset = inset
        }
        // The grey gutter is only as wide as the line numbers.
        if textView.gutterTrailingPadding != 6 {
            textView.gutterTrailingPadding = 6
        }
        markersView.isHidden = !display.showsMarkers
        textView.setNeedsLayout()
        markersView.setNeedsDisplay()
    }

    /// Positions the markers over the visible part of the text view.
    func layoutMarkers() {
        guard display.showsMarkers else { return }
        let frame = textView.bounds
        if markersView.frame != frame {
            markersView.frame = frame
        }
        textView.bringSubviewToFront(markersView)
        markersView.setNeedsDisplay()
    }

    /// Where a block's marker goes, and the margin that its arms reach, in
    /// the text view's content coordinates. The margin is the same for every
    /// block: the edge of the code.
    func markerPosition(for block: LuaBlockStructure.Block) -> (x: CGFloat, margin: CGFloat) {
        let column = CGFloat(min(block.depth, Self.maxColumns - 1))
        let offset = Self.edgePadding + column * Self.columnSpacing
        switch display.placement {
        case .left:
            let start = textView.gutterWidth
            return (start + offset, textLeft - 1)
        case .right:
            let end = textView.bounds.maxX
            return (end - offset, end - columnsWidth + 1)
        }
    }

    /// Where an arm on the line holding `location` ends: at the margin, or,
    /// when arms reach the code, just before the line's first character.
    func armEnd(forLineAt location: Int, margin: CGFloat) -> CGFloat {
        guard display.armsReachCode, display.placement == .left,
              let indent = lineIndents[line(of: location)], indent > 0 else { return margin }
        return max(margin, textLeft + CGFloat(indent) * characterWidth - 3)
    }

    private var characterWidth: CGFloat {
        ("M" as NSString).size(withAttributes: [.font: textView.theme.font]).width
    }

    /// The vertical extent, in the text view's content coordinates, of the
    /// line holding `location`.
    fileprivate func lineRect(at location: Int) -> CGRect? {
        guard let position = textView.position(from: textView.beginningOfDocument, offset: location) else {
            return nil
        }
        return textView.caretRect(for: position)
    }

    /// The text offset closest to a point in content coordinates.
    fileprivate func offset(closestTo point: CGPoint) -> Int? {
        guard let position = textView.closestPosition(to: point) else { return nil }
        return textView.offset(from: textView.beginningOfDocument, to: position)
    }

    fileprivate var visibleBounds: CGRect { textView.bounds }
    fileprivate var textLeft: CGFloat { textView.gutterWidth + textView.textContainerInset.left }
}

/// Draws the block markers. It sits over the visible part of the text view
/// and lets touches through.
final class BlockMarkersView: UIView {
    fileprivate weak var controller: BlockMarkersController?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private static let depthColours: [UIColor] = [
        .systemBlue, .systemOrange, .systemGreen, .systemPurple, .systemPink, .systemTeal,
    ]

    override func draw(_ rect: CGRect) {
        guard let controller, let context = UIGraphicsGetCurrentContext() else { return }
        let display = controller.display
        let visible = controller.visibleBounds
        let probeX = controller.textLeft + 1
        guard let first = controller.offset(closestTo: CGPoint(x: probeX, y: visible.minY)),
              let last = controller.offset(closestTo: CGPoint(x: visible.maxX, y: visible.maxY))
        else { return }
        let visibleRange = first...max(first, last)
        let active = controller.activeBlock

        context.setLineCap(.round)
        context.setLineJoin(.round)

        // Draw the active block last, so that it is on top.
        var blocks = controller.structure.blocks.filter { block in
            guard block.isKeywordBlock, let closer = block.closer else { return false }
            return block.opener.lowerBound <= visibleRange.upperBound && closer.lowerBound >= visibleRange.lowerBound
        }
        if let active, let index = blocks.firstIndex(of: active) {
            blocks.append(blocks.remove(at: index))
        }

        for block in blocks {
            guard let closer = block.closer else { continue }
            let openerVisible = visibleRange.contains(block.opener.lowerBound)
            let closerVisible = visibleRange.contains(closer.lowerBound)
            let openerRect = openerVisible ? controller.lineRect(at: block.opener.lowerBound) : nil
            let closerRect = closerVisible ? controller.lineRect(at: closer.lowerBound) : nil
            // Blocks on one line need no marker.
            if let openerRect, let closerRect, abs(openerRect.minY - closerRect.minY) < 1 { continue }

            // Content coordinates to this view's.
            let top = (openerRect.map { $0.midY } ?? visible.minY - 4) - visible.minY
            let bottom = (closerRect.map { $0.midY } ?? visible.maxY + 4) - visible.minY

            let (contentX, margin) = controller.markerPosition(for: block)
            let x = contentX - visible.minX
            func armEnd(at location: Int) -> CGFloat {
                controller.armEnd(forLineAt: location, margin: margin) - visible.minX
            }

            let isActive = block == active
            let colour: UIColor
            if isActive {
                colour = tintColor
            } else if display.coloursByDepth {
                colour = Self.depthColours[block.depth % Self.depthColours.count].withAlphaComponent(0.55)
            } else {
                colour = UIColor.secondaryLabel.withAlphaComponent(0.5)
            }
            context.setStrokeColor(colour.cgColor)
            context.setLineWidth(isActive ? 2.5 : 1.5)

            let path = CGMutablePath()
            switch display.style {
            case .lines:
                path.move(to: CGPoint(x: x, y: top))
                path.addLine(to: CGPoint(x: x, y: bottom))
            case .brackets:
                // Arms reach towards the code: to the shared margin, or into
                // the code up to the block's first and last lines.
                if openerRect != nil {
                    path.move(to: CGPoint(x: armEnd(at: block.opener.lowerBound), y: top))
                    path.addLine(to: CGPoint(x: x, y: top))
                } else {
                    path.move(to: CGPoint(x: x, y: top))
                }
                path.addLine(to: CGPoint(x: x, y: bottom))
                if closerRect != nil {
                    path.addLine(to: CGPoint(x: armEnd(at: closer.lowerBound), y: bottom))
                }
                // Short ticks at `else` and `elseif`, or arms when arms
                // reach the code.
                if block.kind == .if {
                    for middle in block.middles where visibleRange.contains(middle.lowerBound) {
                        let text = controller.word(at: middle)
                        guard text == "else" || text == "elseif",
                              let rect = controller.lineRect(at: middle.lowerBound) else { continue }
                        let y = rect.midY - visible.minY
                        let toward: CGFloat = margin - visible.minX > x ? 1 : -1
                        let end = display.armsReachCode
                            ? armEnd(at: middle.lowerBound)
                            : x + toward * BlockMarkersController.tickLength / 2
                        path.move(to: CGPoint(x: x, y: y))
                        path.addLine(to: CGPoint(x: end, y: y))
                    }
                }
            }
            context.addPath(path)
            context.strokePath()
        }
    }
}

extension BlockMarkersController {
    fileprivate func word(at range: Range<Int>) -> String {
        textSnapshot.substring(with: NSRange(location: range.lowerBound, length: range.count))
    }
}
