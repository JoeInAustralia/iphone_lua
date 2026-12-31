import SwiftUI

/// Shows what is in a zip archive, and asks whether to add it.
struct FolderImportView: View {
    enum Choice {
        case add, replace
    }

    let folder: FolderImport
    let onChoose: (Choice?) -> Void

    var body: some View {
        NavigationStack {
            List {
                if folder.isTaken {
                    Section {
                        Button("Keep Both") { onChoose(.add) }
                        Button("Replace", role: .destructive) { onChoose(.replace) }
                    } header: {
                        Text("You already have a different folder named \(folder.name).")
                            .textCase(nil)
                    } footer: {
                        Text("Replacing deletes everything in your folder, with the files that its scripts have made. Scripts with the same name keep their stored values. Shortcuts and widgets that use its scripts run the new ones.")
                    }
                }
                Section {
                    ForEach(folder.files) { file in
                        HStack {
                            Label(file.path, systemImage: file.isScript ? "doc.text" : "doc")
                            Spacer()
                            Text(Int64(file.size), format: .byteCount(style: .file))
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    Text(summary)
                } footer: {
                    Text("Nothing runs until you run it.")
                }
            }
            .navigationTitle(folder.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { onChoose(nil) }
                }
                if !folder.isTaken {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Import") { onChoose(.add) }
                    }
                }
            }
        }
    }

    private var summary: String {
        let files = folder.files.count
        let scripts = folder.files.filter(\.isScript).count
        return "\(files) \(files == 1 ? "file" : "files"), \(scripts) \(scripts == 1 ? "script" : "scripts")"
    }
}

/// The system's share sheet.
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
