import Foundation
import LuaCapabilities

/// A mistake in a library description.
public struct ValidationIssue: Hashable, Sendable, CustomStringConvertible {
    public let library: String
    public let entry: String?
    public let message: String

    public var description: String {
        entry.map { "\(library): \($0): \(message)" } ?? "\(library): \(message)"
    }
}

extension Catalog {
    /// Checks every library for mistakes that loading does not catch:
    /// duplicate names, bad type expressions, unknown types, misplaced
    /// optional or variadic parameters, bad fields, snippets that do not parse
    /// and references to entries that do not exist.
    public func validate() -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        var seenEntries = Set<String>()
        var seenTypes = Set<String>()
        let knownTypes = TypeExpression.builtinNames.union(types.keys)

        for library in libraries {
            func issue(_ entry: String?, _ message: String) {
                issues.append(ValidationIssue(library: library.name, entry: entry, message: message))
            }
            if library.format != LibraryDescription.currentFormat {
                issue(nil, "format \(library.format) is not the current format \(LibraryDescription.currentFormat)")
            }
            if library.summary.isEmpty { issue(nil, "empty summary") }

            for type in library.types {
                if !seenTypes.insert(type.name).inserted { issue(nil, "type \(type.name) is declared twice") }
                if TypeExpression.builtinNames.contains(type.name) { issue(nil, "type \(type.name) is a built-in type") }
                if type.luaType != "table" && type.luaType != "userdata" {
                    issue(nil, "type \(type.name): luaType must be table or userdata")
                }
                for (f, field) in type.fields.enumerated() {
                    let what = "type \(type.name), field \(field.name)"
                    if !Self.isIdentifier(field.name) { issue(nil, "\(what): not a valid name") }
                    if (try? TypeExpression(parsing: field.type))?.names.isSubset(of: knownTypes) != true {
                        issue(nil, "\(what): bad type \(field.type)")
                    }
                    // Two can have one name when they are never there together.
                    for other in type.fields[..<f] where other.name == field.name {
                        if other.when.isEmpty || field.when.isEmpty || !Set(other.when).isDisjoint(with: field.when) {
                            issue(nil, "\(what): defined twice")
                        }
                    }
                }
            }

            for (list, parameters) in library.shared.sorted(by: { $0.key < $1.key }) {
                for parameter in parameters {
                    guard let expression = try? TypeExpression(parsing: parameter.type),
                          expression.names.isSubset(of: knownTypes) else {
                        issue(nil, "shared \(list), \(parameter.name): bad type \(parameter.type)")
                        continue
                    }
                    if !parameter.optional { issue(nil, "shared \(list), \(parameter.name): must be optional") }
                }
            }

            for unknown in library.capabilities where LuaCapability(rawValue: unknown) == nil {
                issue(nil, "unknown capability \(unknown)")
            }

            for entry in library.entries {
                let name = entry.name
                func problem(_ message: String) { issue(name, message) }
                for unknown in (entry.capabilities ?? []) + entry.capabilityChoices where LuaCapability(rawValue: unknown) == nil {
                    problem("unknown capability \(unknown)")
                }
                if !seenEntries.insert(name).inserted { problem("defined more than once") }
                if entry.summary.isEmpty { problem("empty summary") }

                func checkType(_ text: String, _ what: String) {
                    do {
                        let expression = try TypeExpression(parsing: text)
                        for unknown in expression.names.subtracting(knownTypes).sorted() {
                            problem("\(what): unknown type \(unknown)")
                        }
                    } catch {
                        problem("\(what): \(error)")
                    }
                }
                func checkSnippet(_ text: String, _ what: String) {
                    do { _ = try Snippet(parsing: text) } catch { problem("\(what): \(error)") }
                }

                switch entry.kind {
                case .function, .value:
                    if !Self.isDottedName(name) { problem("not a valid name") }
                    if library.origin != .language, library.name != "_G", entry.owner == nil {
                        problem("should be named \(library.name).\(name)")
                    }
                case .method:
                    let parts = name.split(separator: ":", omittingEmptySubsequences: false)
                    if parts.count != 2 || !Self.isDottedName(String(parts[0])) || !Self.isIdentifier(String(parts[1])) {
                        problem("a method is named type:method")
                    } else if types[String(parts[0])] == nil {
                        problem("unknown type \(parts[0])")
                    }
                case .keyword:
                    if !Self.isIdentifier(name) { problem("not a valid keyword") }
                case .template:
                    if entry.snippet == nil { problem("a template needs a snippet") }
                    if entry.trigger?.isEmpty ?? true { problem("a template needs a trigger") }
                }

                switch entry.kind {
                case .function, .method:
                    if entry.signatures.isEmpty { problem("a function needs at least one signature") }
                    if entry.type != nil { problem("type is for values; functions have signatures") }
                case .value:
                    if let type = entry.type { checkType(type, "type") } else { problem("a value needs a type") }
                    if !entry.signatures.isEmpty { problem("a value has no signatures") }
                case .keyword, .template:
                    if !entry.signatures.isEmpty { problem("signatures are for functions") }
                }

                for (s, signature) in entry.signatures.enumerated() {
                    let label = entry.signatures.count > 1 ? "signature \(s + 1)" : "signature"
                    var sawOptional = false
                    var parameterNames = Set<String>()
                    let style = signature.arguments
                    if library.origin == .bundled, style == nil, !signature.parameters.isEmpty {
                        problem("\(label): says nothing of how its arguments are named")
                    }
                    if let shared = signature.shared, library.shared[shared] == nil {
                        problem("\(label): there is no shared list \(shared)")
                    }
                    if style == .value, signature.parameters.isEmpty {
                        problem("\(label): a value style needs a first parameter")
                    }
                    let allNames = Set(signature.parameters.map(\.name))
                    for (p, parameter) in signature.parameters.enumerated() {
                        let what = "\(label), parameter \(parameter.name)"
                        if parameter.name.isEmpty { problem("\(label): parameter \(p + 1) has no name") }
                        if !parameterNames.insert(parameter.name).inserted { problem("\(what): name used twice") }
                        checkType(parameter.type, what)
                        for value in parameter.calledWith { checkType(value.type, "\(what), called with") }
                        if !parameter.calledWith.isEmpty,
                           (try? TypeExpression(parsing: parameter.type))?.names.contains("function") != true {
                            problem("\(what): only a function is called")
                        }
                        if parameter.subject && (style != .named || p != 0) {
                            problem("\(what): only the first of named arguments can be the subject")
                        }
                        if let whole = parameter.partOf, style != .named || whole == parameter.name || !allNames.contains(whole) {
                            problem("\(what): part of \(whole), which is not another named argument")
                        }
                        if let style, style != .list, !parameter.variadic, !Self.isIdentifier(parameter.name) {
                            problem("\(what): not a valid name")
                        }
                        if parameter.variadic && style != .fields && p != signature.parameters.count - 1 {
                            problem("\(what): only the last parameter can be variadic")
                        }
                        if !parameter.optional && !parameter.variadic && sawOptional && (style == nil || style == .list) {
                            problem("\(what): a required parameter cannot follow an optional one")
                        }
                        sawOptional = sawOptional || parameter.optional
                        if parameter.default != nil && !parameter.optional {
                            problem("\(what): only optional parameters have defaults")
                        }
                        for suggestion in parameter.suggestions {
                            checkSnippet(suggestion.insert, "\(what), suggestion \(suggestion.insert)")
                        }
                    }
                    for (r, value) in signature.returns.enumerated() {
                        checkType(value.type, "\(label), return value \(r + 1)")
                        if value.variadic && r != signature.returns.count - 1 {
                            problem("\(label): only the last return value can be variadic")
                        }
                    }
                    checkSnippet(entry.snippet(signature: s), "generated snippet for \(label)")
                }

                if let snippet = entry.snippet { checkSnippet(snippet, "snippet") }
                if entry.stringMethod {
                    let first = entry.signatures.first?.parameters.first
                    if entry.kind != .function || first.map({ (try? TypeExpression(parsing: $0.type))?.names.contains("string") }) != true {
                        problem("stringMethod needs a function whose first parameter is a string")
                    }
                }
                for example in entry.examples where example.code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    problem("an example has no code")
                }
            }
        }

        // References are checked once every name is known.
        for library in libraries {
            for entry in library.entries {
                for reference in entry.seeAlso where self.entry(named: reference) == nil {
                    issues.append(ValidationIssue(library: library.name, entry: entry.name,
                                                  message: "seeAlso: no entry named \(reference)"))
                }
            }
        }
        return issues
    }

    static func isIdentifier(_ text: String) -> Bool {
        guard let first = text.first, first == "_" || (first.isASCII && first.isLetter) else { return false }
        return text.allSatisfy { $0 == "_" || ($0.isASCII && ($0.isLetter || $0.isNumber)) }
    }

    static func isDottedName(_ text: String) -> Bool {
        text.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { isIdentifier(String($0)) }
    }
}
