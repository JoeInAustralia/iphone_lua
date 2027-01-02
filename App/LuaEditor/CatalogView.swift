import LuaCompletion
import LuaMetadata
import SwiftUI

/// What the catalog sheet opens with.
struct CatalogRequest: Identifiable {
    let id = UUID()
    /// Search text to start with.
    var query: String = ""
    /// An entry to show straight away.
    var entryName: String?
    /// Whether inserting replaces the word at the caret.
    var replacesWord = false
    /// Whether to insert into the console prompt instead of the script.
    var isForPrompt = false
}

/// An insertion chosen in the catalog, rather than merely the entry being viewed.
enum CatalogInsertion {
    case entry(Entry, signature: Int)
    case example(String)
}

/// The searchable, categorized list of everything that can be inserted:
/// templates, keywords and library functions, with their documentation.
struct CatalogView: View {
    let catalog: Catalog
    let request: CatalogRequest
    let onInsert: (CatalogInsertion) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var path: [Route] = []

    init(catalog: Catalog, request: CatalogRequest, onInsert: @escaping (CatalogInsertion) -> Void) {
        self.catalog = catalog
        self.request = request
        self.onInsert = onInsert
    }

    enum Route: Hashable {
        case library(String)
        case templates
        case keywords
        case entry(String)
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    browseSections
                } else {
                    let results = catalog.search(query)
                    let libraries = catalog.searchLibraries(query)
                    if results.isEmpty && libraries.isEmpty {
                        ContentUnavailableView.search(text: query)
                    }
                    if !libraries.isEmpty {
                        Section("Libraries") {
                            ForEach(libraries, id: \.name) { library in
                                libraryLink(library)
                            }
                        }
                    }
                    if !results.isEmpty {
                        Section("Entries") {
                            ForEach(results, id: \.name) { entry in
                                EntryRow(entry: entry, onInsert: insert)
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Search help")
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .navigationTitle("Catalog")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .navigationDestination(for: Route.self, destination: destination)
        }
        .onAppear {
            query = request.query
            if let name = request.entryName { path = [.entry(name)] }
        }
    }

    @ViewBuilder
    private var browseSections: some View {
        Section("Language") {
            NavigationLink(value: Route.templates) {
                LibraryRow(title: "Templates", summary: "Statements with placeholders: if, for, function, …")
            }
            NavigationLink(value: Route.keywords) {
                LibraryRow(title: "Keywords", summary: "The reserved words of Lua.")
            }
        }
        ForEach([LibraryDescription.Origin.standard, .bundled, .user], id: \.self) { origin in
            let libraries = catalog.libraries.filter { $0.origin == origin }
            if !libraries.isEmpty {
                Section(Self.title(for: origin)) {
                    ForEach(libraries, id: \.name) { library in
                        libraryLink(library)
                    }
                }
            }
        }
    }

    private func libraryLink(_ library: LibraryDescription) -> some View {
        NavigationLink(value: Route.library(library.name)) {
            LibraryRow(title: library.name == "_G" ? "Basic functions" : library.name,
                       summary: library.summary)
        }
        .accessibilityIdentifier("library.\(library.name)")
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .templates:
            entryList(title: "Templates", entries: catalog.entries.filter { $0.kind == .template })
        case .keywords:
            entryList(title: "Keywords", entries: catalog.entries.filter { $0.kind == .keyword })
        case .library(let name):
            if let library = catalog.library(named: name) {
                entryList(title: name == "_G" ? "Basic functions" : name,
                          entries: library.entries, library: library)
            }
        case .entry(let name):
            if let entry = catalog.entry(named: name) {
                EntryDetailView(entry: entry, catalog: catalog, onInsert: insert)
            } else {
                ContentUnavailableView("No entry named \(name)", systemImage: "questionmark")
            }
        }
    }

    /// Entries grouped by category, in the order the categories first appear.
    private func entryList(title: String, entries: [Entry], library: LibraryDescription? = nil) -> some View {
        var categories: [String] = []
        for entry in entries {
            let category = entry.category ?? "Other"
            if !categories.contains(category) { categories.append(category) }
        }
        return List {
            if let library {
                Section("About") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(library.summary).font(.body)
                        if let description = library.description, !description.isEmpty {
                            Text(catalogMarkdown(description))
                                .font(.callout)
                                .accessibilityIdentifier("libraryDescription.\(library.name)")
                        }
                    }
                    .textSelection(.enabled)
                }
            }
            ForEach(categories, id: \.self) { category in
                Section(category) {
                    ForEach(entries.filter { ($0.category ?? "Other") == category }, id: \.name) { entry in
                        EntryRow(entry: entry, onInsert: insert)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(title)
    }

    private func insert(_ entry: Entry) {
        insert(.entry(entry, signature: 0))
    }

    private func insert(_ insertion: CatalogInsertion) {
        onInsert(insertion)
        dismiss()
    }

    private static func title(for origin: LibraryDescription.Origin) -> String {
        switch origin {
        case .language: return "Language"
        case .standard: return "Standard library"
        case .bundled: return "App libraries"
        case .user: return "Your libraries"
        }
    }
}

private struct LibraryRow: View {
    let title: String
    let summary: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.body.monospaced())
            Text(summary).font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
    }
}

/// A catalog entry in a list: its call or outline, summary and an insert
/// button. Tapping the row opens the documentation.
private struct EntryRow: View {
    let entry: Entry
    let onInsert: (Entry) -> Void

    var body: some View {
        HStack(spacing: 12) {
            NavigationLink(value: CatalogView.Route.entry(entry.name)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.displayTitle)
                        .font(.callout.monospaced())
                        .lineLimit(2)
                    Text(entry.summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            if entry.unavailable == nil {
                Button {
                    onInsert(entry)
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Insert \(entry.name)")
                .accessibilityIdentifier("insert.\(entry.name)")
            }
        }
    }
}

struct EntryDetailView: View {
    let entry: Entry
    let catalog: Catalog
    let onInsert: (CatalogInsertion) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(entry.summary)
                    .font(.body)
                if let reason = entry.unavailable {
                    Label(reason, systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
                if entry.kind == .template || entry.kind == .keyword {
                    let snippet = entry.snippet()
                    code((try? Snippet(parsing: snippet))?.plainText ?? snippet)
                }
                if entry.kind == .value, let type = entry.type {
                    heading("Type")
                    Text(type).font(.callout.monospaced())
                }
                ForEach(entry.signatures.indices, id: \.self) { index in
                    signature(entry.signatures[index], index: index)
                }
                if let description = entry.description {
                    Text(catalogMarkdown(description))
                        .font(.callout)
                }
                if !entry.examples.isEmpty {
                    heading(entry.examples.count == 1 ? "Example" : "Examples")
                    ForEach(entry.examples.indices, id: \.self) { index in
                        let example = entry.examples[index]
                        VStack(alignment: .leading, spacing: 6) {
                            if let description = example.description {
                                Text(description).font(.callout)
                            }
                            code(example.code)
                            if entry.unavailable == nil {
                                Button {
                                    onInsert(.example(example.code))
                                } label: {
                                    Label("Insert Example", systemImage: "plus.circle")
                                }
                                .buttonStyle(.bordered)
                                .accessibilityIdentifier("insertExample.\(index)")
                            }
                            if let output = example.output {
                                Text("Prints").font(.caption).foregroundStyle(.secondary)
                                code(output)
                            }
                        }
                    }
                }
                if !entry.seeAlso.isEmpty {
                    heading("See also")
                    FlowRow(names: entry.seeAlso.filter { catalog.entry(named: $0) != nil })
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(entry.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Insert") { onInsert(.entry(entry, signature: 0)) }
                    .disabled(entry.unavailable != nil)
                    .accessibilityIdentifier("insertEntry")
            }
        }
    }

    @ViewBuilder
    private func signature(_ signature: Signature, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            code(entry.callLabel(signature: index)
                 + (signature.returns.isEmpty ? "" : "\n  → " + signature.returnLabel))
            if entry.signatures.count > 1, entry.unavailable == nil {
                Button {
                    onInsert(.entry(entry, signature: index))
                } label: {
                    Label("Insert Form \(index + 1)", systemImage: "plus.circle")
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("insertSignature.\(index)")
            }
            if let summary = signature.summary {
                Text(summary).font(.callout)
            }
            parameters(signature.parameters, title: "Arguments")
            parameters(catalog.sharedParameters(of: signature, in: entry), title: "As every widget")
            if !signature.returns.isEmpty {
                heading("Returns")
                ForEach(signature.returns.indices, id: \.self) { i in
                    let value = signature.returns[i]
                    HStack(alignment: .firstTextBaseline) {
                        Text(value.type + (value.variadic ? "…" : "")).font(.callout.monospaced())
                        if let description = value.description {
                            Text(catalogMarkdown(description)).font(.callout)
                        }
                    }
                    fields(of: [value.type])
                }
            }
        }
    }

    @ViewBuilder
    private func parameters(_ list: [Parameter], title: String) -> some View {
        if !list.isEmpty {
            heading(title)
            ForEach(list.indices, id: \.self) { i in
                let parameter = list[i]
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(parameter.name).font(.callout.monospaced().weight(.semibold))
                        Text(parameter.type).font(.caption.monospaced()).foregroundStyle(.secondary)
                        if parameter.optional {
                            Text(parameter.default.map { "optional, default \($0)" } ?? "optional")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    if let description = parameter.description {
                        Text(catalogMarkdown(description)).font(.callout)
                    }
                    fields(of: parameter.calledWith.map(\.type))
                    if !parameter.suggestions.isEmpty {
                        Text(parameter.suggestions.map { $0.label ?? CompletionEngine.outline(of: $0.insert) }
                                .joined(separator: "  "))
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    /// The fields of the tables that a function returns or gives to a
    /// callback, folded away.
    @ViewBuilder
    private func fields(of expressions: [String]) -> some View {
        let types = catalog.tables(in: expressions)
        ForEach(types, id: \.name) { type in
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(type.fields.indices, id: \.self) { i in
                        let field = type.fields[i]
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(field.name).font(.caption.monospaced().weight(.semibold))
                                Text(field.type).font(.caption2.monospaced()).foregroundStyle(.secondary)
                                if field.optional {
                                    Text("can be missing").font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                            if let description = field.description {
                                Text(catalogMarkdown(description)).font(.caption)
                            }
                            if !field.when.isEmpty {
                                Text("For " + field.when.joined(separator: ", ")).font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
            } label: {
                Text("Fields of \(type.name)").font(.caption)
            }
            .accessibilityIdentifier("fields.\(type.name)")
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
    }

    private func code(_ text: String) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Text(text)
                .font(.callout.monospaced())
                .textSelection(.enabled)
                .padding(10)
        }
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
    }

}

/// Parse inline Markdown without losing paragraph and list line breaks.
private func catalogMarkdown(_ text: String) -> AttributedString {
    (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
        ?? AttributedString(text)
}

/// Links to other entries, wrapping as needed.
private struct FlowRow: View {
    let names: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(names, id: \.self) { name in
                NavigationLink(value: CatalogView.Route.entry(name)) {
                    Text(name).font(.callout.monospaced())
                }
            }
        }
    }
}

private extension Entry {
    /// How the entry is listed: a call for functions, an outline for templates.
    var displayTitle: String {
        switch kind {
        case .function, .method:
            return callLabel()
        case .template:
            return CompletionEngine.outline(of: snippet())
        case .keyword, .value:
            return name
        }
    }
}
