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
            applyDisplay()
            refreshPlacements()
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
        refreshPlacements()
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

    /// Space between nesting levels, and the length of a bracket's ticks.
    static let columnSpacing: CGFloat = 5
    static let tickLength: CGFloat = 4
    static let edgePadding: CGFloat = 3
    /// Levels deeper than this share the innermost column.
    static let maxColumns = 6
    /// Extra space left of the text in indentation placement, so that a
    /// marker for an unindented block clears the gutter.
    static let indentationLeading: CGFloat = 5

    /// The width of the marker columns at the edge or in the gutter.
    private(set) var columnsWidth: CGFloat = 0
    /// For indentation placement: the indentation, in characters, of each
    /// block's first line, by opener location; nil for a block drawn in the
    /// gutter because one of its lines is indented less.
    private(set) var indentColumns: [Int: Int?] = [:]
    /// UTF-16 offsets where lines start.
    private var lineStarts: [Int] = [0]

    /// Each line's indentation in characters (Int.max when blank) and its
    /// length in characters, counting a tab as one indentation level.
    private var lineIndents: [Int] = [Int.max]
    private var lineLengths: [Int] = [0]
    /// The text width that placements were last worked out for.
    private var placementWidth: CGFloat = 0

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

        var indents: [Int] = []
        var lengths: [Int] = []
        indents.reserveCapacity(starts.count)
        lengths.reserveCapacity(starts.count)
        for (line, start) in starts.enumerated() {
            let end = line + 1 < starts.count ? starts[line + 1] - 1 : length
            var column = 0
            var indent: Int?
            var i = start
            while i < end {
                let c = textSnapshot.character(at: i)
                if c == 0x09 {
                    column += LuaIndenter.indentWidth
                } else {
                    if c != 0x20 && indent == nil { indent = column }
                    column += 1
                }
                i += 1
            }
            // Blank lines are never in the way: report them as deep.
            indents.append(indent ?? Int.max)
            lengths.append(column)
        }
        lineIndents = indents
        lineLengths = lengths
    }

    /// How many characters fit on a line before it wraps; nil when lines
    /// don't wrap or the view has no width yet.
    private var wrapColumns: Int? {
        guard textView.isLineWrappingEnabled else { return nil }
        let width = textView.bounds.width - textLeft - textView.textContainerInset.right
        guard width > 0 else { return nil }
        return Int((width / characterWidth).rounded(.down))
    }

    /// Decides, for indentation placement, which blocks have their marker
    /// beside their first line and which fall back to the gutter: those with
    /// a line indented less than the first, since a wrapped line goes on at
    /// the left margin those with a line that wraps, and the blocks around
    /// any of those.
    private func updatePlacements() {
        placementWidth = textView.bounds.width
        let wrap = wrapColumns
        var columns: [Int: Int?] = [:]
        for block in structure.blocks where block.isKeywordBlock {
            guard let closer = block.closer else { continue }
            let first = line(of: block.opener.lowerBound)
            let last = line(of: closer.lowerBound)
            guard last > first else { continue }
            let start = lineIndents[first]
            var fits = true
            for lineIndex in first...last {
                if lineIndents[lineIndex] < start || (start > 0 && wrap.map { lineLengths[lineIndex] > $0 } == true) {
                    fits = false
                    break
                }
            }
            columns.updateValue(fits ? start : nil, forKey: block.opener.lowerBound)
        }
        // Gutter columns are left of the text, so a block whose marker moved
        // there would sit outside the markers of the blocks around it. Move
        // those blocks to the gutter too, so that outer markers always
        // enclose inner ones.
        var enclosing: [LuaBlockStructure.Block] = []
        for block in structure.blocks where block.isKeywordBlock {
            guard let closer = block.closer else { continue }
            while let last = enclosing.last, let lastCloser = last.closer,
                  lastCloser.lowerBound < block.opener.lowerBound {
                enclosing.removeLast()
            }
            if columns[block.opener.lowerBound] == .some(nil) {
                for outer in enclosing where columns[outer.opener.lowerBound] != nil {
                    columns.updateValue(nil, forKey: outer.opener.lowerBound)
                }
            }
            if closer.lowerBound > block.opener.lowerBound { enclosing.append(block) }
        }
        indentColumns = columns
    }

    /// Works out placements and the space the gutter needs. Giving the gutter
    /// more room can make more lines wrap, so this settles in two passes.
    private func refreshPlacements() {
        for _ in 0..<2 {
            updatePlacements()
            guard updateLayoutWidth() else { break }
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

    /// Whether a block's marker goes in the edge or gutter columns.
    fileprivate func usesColumns(_ block: LuaBlockStructure.Block) -> Bool {
        display.placement != .indentation || indentColumns[block.opener.lowerBound] == .some(nil)
    }

    /// Returns whether the width changed.
    @discardableResult
    private func updateLayoutWidth() -> Bool {
        var width: CGFloat = 0
        if display.showsMarkers {
            let depths = structure.blocks.lazy
                .filter { $0.isKeywordBlock && $0.closer != nil && self.usesColumns($0) }
                .map(\.depth)
            if let deepest = depths.max() {
                let columns = min(deepest + 1, Self.maxColumns)
                width = 2 * Self.edgePadding + CGFloat(columns - 1) * Self.columnSpacing + Self.tickLength + 2
            }
        }
        guard width != columnsWidth else { return false }
        columnsWidth = width
        applyDisplay()
        return true
    }

    private func applyDisplay() {
        let shows = display.showsMarkers
        let width = shows ? columnsWidth : 0
        let right: CGFloat = 8 + (display.placement == .right ? width : 0)
        let left: CGFloat = 4 + (shows && display.placement == .indentation ? Self.indentationLeading : 0)
        let gutterTrailing: CGFloat = 6 + (display.placement == .right ? 0 : width)
        if textView.textContainerInset.right != right || textView.textContainerInset.left != left {
            var inset = textView.textContainerInset
            inset.right = right
            inset.left = left
            textView.textContainerInset = inset
        }
        if textView.gutterTrailingPadding != gutterTrailing {
            textView.gutterTrailingPadding = gutterTrailing
        }
        markersView.isHidden = !shows
        textView.setNeedsLayout()
        markersView.setNeedsDisplay()
    }

    /// Positions the markers over the visible part of the text view.
    func layoutMarkers() {
        guard display.showsMarkers else { return }
        if textView.bounds.width != placementWidth {
            refreshPlacements()  // rotation: lines wrap differently
        }
        let frame = textView.bounds
        if markersView.frame != frame {
            markersView.frame = frame
        }
        textView.bringSubviewToFront(markersView)
        markersView.setNeedsDisplay()
    }

    /// Where a block's marker goes, in the text view's content coordinates,
    /// and which way its ticks point.
    func markerPosition(for block: LuaBlockStructure.Block) -> (x: CGFloat, tick: CGFloat) {
        let tick = Self.tickLength
        if !usesColumns(block), let column = indentColumns[block.opener.lowerBound] ?? nil {
            return (textLeft + CGFloat(column) * characterWidth - tick - 1.5, tick)
        }
        let columnIndex = CGFloat(min(block.depth, Self.maxColumns - 1))
        let inset = Self.edgePadding + columnIndex * Self.columnSpacing + 1
        switch display.placement {
        case .right:
            return (textView.bounds.maxX - inset, -tick)
        case .gutter, .indentation:
            let start = textView.gutterWidth - textView.gutterTrailingPadding
            return (start + inset, tick)
        }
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

            // Ticks point towards the text.
            let (contentX, tick) = controller.markerPosition(for: block)
            let x = contentX - visible.minX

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
                if openerRect != nil {
                    path.move(to: CGPoint(x: x + tick, y: top))
                    path.addLine(to: CGPoint(x: x, y: top))
                } else {
                    path.move(to: CGPoint(x: x, y: top))
                }
                path.addLine(to: CGPoint(x: x, y: bottom))
                if closerRect != nil {
                    path.addLine(to: CGPoint(x: x + tick, y: bottom))
                }
                // Short ticks at `else` and `elseif`.
                if block.kind == .if {
                    for middle in block.middles where visibleRange.contains(middle.lowerBound) {
                        let text = controller.word(at: middle)
                        guard text == "else" || text == "elseif",
                              let rect = controller.lineRect(at: middle.lowerBound) else { continue }
                        let y = rect.midY - visible.minY
                        path.move(to: CGPoint(x: x, y: y))
                        path.addLine(to: CGPoint(x: x + tick / 2, y: y))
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
