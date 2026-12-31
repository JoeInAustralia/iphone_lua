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
        /// Between the line numbers and the code.
        case left
        case right
        var id: Self { self }
        var title: String { self == .left ? "Left of Code" : "Right Edge" }

        /// Reads a saved value, including those of earlier versions.
        init?(saved: String) {
            switch saved {
            case "left", "gutter", "indentation": self = .left
            case "right": self = .right
            default: return nil
            }
        }
    }

    /// Highlights the partner of the `if`, `end`, bracket... at the caret.
    var highlightsMatches = true
    /// Draws a marker from the start to the end of each multi-line block.
    var showsMarkers = true
    var style = Style.brackets
    var placement = Placement.left
    /// Whether bracket arms go on into the code, to just before the first
    /// character of the block's first and last lines, rather than stopping
    /// at the margin all brackets share.
    var armsReachCode = false
    /// Gives each nesting level its own color.
    var colorsByDepth = true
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
        static let colorsByDepth = "blocks.coloursByDepth"  // as it was first saved
        static let armsReachCode = "blocks.armsReachCode"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        var display = BlockDisplay()
        if let value = defaults.object(forKey: Key.highlightsMatches) as? Bool { display.highlightsMatches = value }
        if let value = defaults.object(forKey: Key.showsMarkers) as? Bool { display.showsMarkers = value }
        if let value = defaults.string(forKey: Key.style).flatMap(BlockDisplay.Style.init) { display.style = value }
        if let value = defaults.string(forKey: Key.placement).flatMap(BlockDisplay.Placement.init(saved:)) {
            display.placement = value
        }
        if let value = defaults.object(forKey: Key.colorsByDepth) as? Bool { display.colorsByDepth = value }
        if let value = defaults.object(forKey: Key.armsReachCode) as? Bool { display.armsReachCode = value }
        blockDisplay = display
    }

    private func save() {
        defaults.set(blockDisplay.highlightsMatches, forKey: Key.highlightsMatches)
        defaults.set(blockDisplay.showsMarkers, forKey: Key.showsMarkers)
        defaults.set(blockDisplay.style.rawValue, forKey: Key.style)
        defaults.set(blockDisplay.placement.rawValue, forKey: Key.placement)
        defaults.set(blockDisplay.colorsByDepth, forKey: Key.colorsByDepth)
        defaults.set(blockDisplay.armsReachCode, forKey: Key.armsReachCode)
    }
}
