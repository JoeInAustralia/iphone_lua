import Foundation
import Observation

/// How the editor shows the start and end of blocks.
struct BlockDisplay: Equatable {
    enum Style: String, CaseIterable, Identifiable {
        case brackets, lines
        var id: Self { self }
        var title: String { self == .brackets ? "Brackets" : "Lines" }
    }

    enum Placement: String, CaseIterable, Identifiable {
        /// Just left of each block's first line, in its indentation. A block
        /// with a line indented less than its first falls back to the gutter.
        case indentation
        /// In columns beside the line numbers.
        case gutter
        case right
        var id: Self { self }
        var title: String {
            switch self {
            case .indentation: return "At Block Indentation"
            case .gutter: return "Beside Line Numbers"
            case .right: return "Right Edge"
            }
        }
    }

    /// Highlights the partner of the `if`, `end`, bracket... at the caret.
    var highlightsMatches = true
    /// Draws a marker from the start to the end of each multi-line block.
    var showsMarkers = true
    var style = Style.brackets
    var placement = Placement.indentation
    /// Gives each nesting level its own colour.
    var coloursByDepth = true
}

/// Editor preferences, kept in user defaults.
@MainActor @Observable
final class EditorSettings {
    var blockDisplay: BlockDisplay {
        didSet { save() }
    }

    private let defaults: UserDefaults

    private enum Key {
        static let highlightsMatches = "blocks.highlightsMatches"
        static let showsMarkers = "blocks.showsMarkers"
        static let style = "blocks.style"
        static let placement = "blocks.placement"
        static let coloursByDepth = "blocks.coloursByDepth"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        var display = BlockDisplay()
        if let value = defaults.object(forKey: Key.highlightsMatches) as? Bool { display.highlightsMatches = value }
        if let value = defaults.object(forKey: Key.showsMarkers) as? Bool { display.showsMarkers = value }
        if let value = defaults.string(forKey: Key.style).flatMap(BlockDisplay.Style.init) { display.style = value }
        if let value = defaults.string(forKey: Key.placement).flatMap(BlockDisplay.Placement.init) {
            display.placement = value
        }
        if let value = defaults.object(forKey: Key.coloursByDepth) as? Bool { display.coloursByDepth = value }
        blockDisplay = display
    }

    private func save() {
        defaults.set(blockDisplay.highlightsMatches, forKey: Key.highlightsMatches)
        defaults.set(blockDisplay.showsMarkers, forKey: Key.showsMarkers)
        defaults.set(blockDisplay.style.rawValue, forKey: Key.style)
        defaults.set(blockDisplay.placement.rawValue, forKey: Key.placement)
        defaults.set(blockDisplay.coloursByDepth, forKey: Key.coloursByDepth)
    }
}
