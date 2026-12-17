import Foundation
import Observation

/// How the editor shows the start and end of blocks.
struct BlockDisplay: Equatable {
    enum Style: String, CaseIterable, Identifiable {
        case brackets, lines
        var id: Self { self }
        var title: String { self == .brackets ? "Brackets" : "Lines" }
    }

    enum Side: String, CaseIterable, Identifiable {
        case left, right
        var id: Self { self }
        var title: String { self == .left ? "Beside Line Numbers" : "Right Edge" }
    }

    /// Highlights the partner of the `if`, `end`, bracket... at the caret.
    var highlightsMatches = true
    /// Draws a marker from the start to the end of each multi-line block.
    var showsMarkers = true
    var style = Style.brackets
    var side = Side.right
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
        static let side = "blocks.side"
        static let coloursByDepth = "blocks.coloursByDepth"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        var display = BlockDisplay()
        if let value = defaults.object(forKey: Key.highlightsMatches) as? Bool { display.highlightsMatches = value }
        if let value = defaults.object(forKey: Key.showsMarkers) as? Bool { display.showsMarkers = value }
        if let value = defaults.string(forKey: Key.style).flatMap(BlockDisplay.Style.init) { display.style = value }
        if let value = defaults.string(forKey: Key.side).flatMap(BlockDisplay.Side.init) { display.side = value }
        if let value = defaults.object(forKey: Key.coloursByDepth) as? Bool { display.coloursByDepth = value }
        blockDisplay = display
    }

    private func save() {
        defaults.set(blockDisplay.highlightsMatches, forKey: Key.highlightsMatches)
        defaults.set(blockDisplay.showsMarkers, forKey: Key.showsMarkers)
        defaults.set(blockDisplay.style.rawValue, forKey: Key.style)
        defaults.set(blockDisplay.side.rawValue, forKey: Key.side)
        defaults.set(blockDisplay.coloursByDepth, forKey: Key.coloursByDepth)
    }
}
