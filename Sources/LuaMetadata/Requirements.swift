@_exported import LuaCapabilities

/// What an entry takes of the phone and of where the script runs, from the
/// capabilities that its description names.
public struct Requirements: Equatable, Sendable {
    /// In sentences, such as "Needs iOS 26 or later."
    public var restrictions: [String] = []
    /// What `app.capability` can tell about it in advance.
    public var capabilities: [LuaCapability] = []

    public init(restrictions: [String] = [], capabilities: [LuaCapability] = []) {
        self.restrictions = restrictions
        self.capabilities = capabilities
    }
}

extension Catalog {
    /// The capabilities that a function always uses, by name.
    func capabilityNames(of entry: Entry) -> [String] {
        if let own = entry.capabilities { return own }
        guard entry.kind == .function || entry.kind == .method, entry.capabilityChoices.isEmpty else { return [] }
        return library(containing: entry.name)?.capabilities ?? []
    }

    public func requirements(of entry: Entry) -> Requirements {
        let always = capabilityNames(of: entry).compactMap(LuaCapability.init)
        let choices = entry.capabilityChoices.compactMap(LuaCapability.init)
        var result = Requirements(capabilities: always + choices)
        let choiceRestrictions = choices.map(\.restrictions)
        // What goes for every choice needs no names.
        let shared = (choiceRestrictions.first ?? []).filter { text in choiceRestrictions.allSatisfy { $0.contains(text) } }
        for text in always.flatMap(\.restrictions) + shared where !result.restrictions.contains(text) {
            result.restrictions.append(text)
        }
        let all = always + choices
        let isOnScreen = always.contains { $0.details.places == [.screen] } || (always.isEmpty && !choices.isEmpty
            && all.allSatisfy { $0.details.places == [.screen] })
        // Then that says it all.
        func isNew(_ text: String) -> Bool {
            !result.restrictions.contains(text) && !(isOnScreen && text == LuaCapability.notInWidgetRefresh)
        }
        if isOnScreen { result.restrictions.removeAll { $0 == LuaCapability.notInWidgetRefresh } }
        for (choice, texts) in zip(choices, choiceRestrictions) {
            let rest = texts.filter(isNew)
            if !rest.isEmpty { result.restrictions.append("`\(choice.rawValue)`: " + rest.joined(separator: " ")) }
        }
        return result
    }
}
