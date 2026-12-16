import Runestone
import UIKit

/// Editor colours for Lua, in light and dark appearance.
final class LuaTheme: Runestone.Theme {
    let font = UIFont.monospacedSystemFont(ofSize: 14, weight: .regular)
    let textColor = UIColor.label
    let gutterBackgroundColor = UIColor.secondarySystemBackground
    let gutterHairlineColor = UIColor.separator
    let lineNumberColor = UIColor.tertiaryLabel
    let lineNumberFont = UIFont.monospacedSystemFont(ofSize: 12, weight: .regular)
    let selectedLineBackgroundColor = UIColor.label.withAlphaComponent(0.05)
    let selectedLinesLineNumberColor = UIColor.secondaryLabel
    let selectedLinesGutterBackgroundColor = UIColor.secondarySystemBackground
    let invisibleCharactersColor = UIColor.tertiaryLabel
    let pageGuideHairlineColor = UIColor.separator
    let pageGuideBackgroundColor = UIColor.secondarySystemBackground
    let markedTextBackgroundColor = UIColor.systemFill

    private static func color(light: UInt32, dark: UInt32) -> UIColor {
        UIColor { traits in
            let rgb = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((rgb >> 16) & 0xFF) / 255,
                           green: CGFloat((rgb >> 8) & 0xFF) / 255,
                           blue: CGFloat(rgb & 0xFF) / 255,
                           alpha: 1)
        }
    }

    private static let keyword = color(light: 0x9B2393, dark: 0xFC5FA3)
    private static let string = color(light: 0xC41A16, dark: 0xFC6A5D)
    private static let number = color(light: 0x1C00CF, dark: 0xD0BF69)
    private static let comment = color(light: 0x5D6C79, dark: 0x7F8C98)
    private static let function = color(light: 0x326D74, dark: 0x67B7A4)
    private static let constant = color(light: 0x6C36A9, dark: 0xA167E6)
    private static let field = color(light: 0x0F68A0, dark: 0x41A1C0)
    private static let label = color(light: 0x643820, dark: 0xFD8F3F)

    /// Names come from the highlight query of the tree-sitter Lua grammar,
    /// for example `keyword.function` or `punctuation.bracket`.
    func textColor(for highlightName: String) -> UIColor? {
        switch highlightName {
        case "variable.builtin", "function.builtin", "constant.builtin": return Self.constant
        default: break
        }
        switch highlightName.split(separator: ".").first ?? "" {
        case "keyword", "conditional", "repeat": return Self.keyword
        case "string": return Self.string
        case "number", "boolean": return Self.number
        case "comment": return Self.comment
        case "function", "method": return Self.function
        case "constant", "constructor": return Self.constant
        case "field", "property": return Self.field
        case "label": return Self.label
        default: return nil
        }
    }

    func fontTraits(for highlightName: String) -> FontTraits {
        switch highlightName.split(separator: ".").first ?? "" {
        case "keyword", "conditional", "repeat": return .bold
        case "comment": return .italic
        default: return []
        }
    }
}
