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

    /// Space between nesting levels, and the length of a bracket's ticks.
    static let columnSpacing: CGFloat = 5
    static let tickLength: CGFloat = 4
    static let edgePadding: CGFloat = 3
    /// Levels deeper than this share the innermost column.
    static let maxColumns = 6

    /// The width the markers take, given the deepest block.
    private(set) var markersWidth: CGFloat = 0

    private func updateLayoutWidth() {
        let deepest = structure.blocks.lazy.filter { $0.isKeywordBlock }.map(\.depth).max() ?? 0
        let columns = min(deepest + 1, Self.maxColumns)
        let width = display.showsMarkers
            ? 2 * Self.edgePadding + CGFloat(columns - 1) * Self.columnSpacing + Self.tickLength + 2
            : 0
        if width != markersWidth {
            markersWidth = width
            applyDisplay()
        }
    }

    private func applyDisplay() {
        if display.showsMarkers && markersWidth == 0 {
            updateLayoutWidth()
            return
        }
        let width = display.showsMarkers ? markersWidth : 0
        let right: CGFloat = 8 + (display.side == .right ? width : 0)
        let gutterTrailing: CGFloat = 6 + (display.side == .left ? width : 0)
        if textView.textContainerInset.right != right {
            var inset = textView.textContainerInset
            inset.right = right
            textView.textContainerInset = inset
        }
        if textView.gutterTrailingPadding != gutterTrailing {
            textView.gutterTrailingPadding = gutterTrailing
        }
        markersView.isHidden = !display.showsMarkers
        textView.setNeedsLayout()
        markersView.setNeedsDisplay()
    }

    /// Positions the markers over the visible part of the text view.
    func layoutMarkers() {
        guard display.showsMarkers else { return }
        let bounds = textView.bounds
        let x: CGFloat
        switch display.side {
        case .right: x = bounds.maxX - markersWidth
        case .left: x = textView.gutterWidth - 6 - markersWidth
        }
        let frame = CGRect(x: x, y: bounds.minY, width: markersWidth, height: bounds.height)
        if markersView.frame != frame {
            markersView.frame = frame
        }
        textView.bringSubviewToFront(markersView)
        markersView.setNeedsDisplay()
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
        let isRight = display.side == .right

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

            let column = CGFloat(min(block.depth, BlockMarkersController.maxColumns - 1))
            let inset = BlockMarkersController.edgePadding + column * BlockMarkersController.columnSpacing
            let x = isRight ? bounds.width - inset - 1 : inset + 1
            // Ticks point towards the text.
            let tick = (isRight ? -1 : 1) * BlockMarkersController.tickLength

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
