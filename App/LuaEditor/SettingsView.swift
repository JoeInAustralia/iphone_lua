import LuaRuntime
import SwiftUI

/// Editor settings, shown in a sheet.
struct SettingsView: View {
    @Bindable var settings: EditorSettings
    @Environment(\.dismiss) private var dismiss
    @State private var phoneName = NearbyPhones.shared.phoneName ?? ""
    @State private var phones = NearbyPhones.shared.allowed
    /// The secrets, with the scripts that may use them.
    @State private var secrets = SettingsView.savedSecrets()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Highlight Matching Start and End", isOn: $settings.blockDisplay.highlightsMatches)
                        .accessibilityIdentifier("highlightMatchesToggle")
                } footer: {
                    Text("With the cursor on a block keyword such as if, function or end, or on a bracket, its partners are highlighted. A start with no end shows in red.")
                }
                Section {
                    Toggle("Show Block Markers", isOn: $settings.blockDisplay.showsMarkers)
                        .accessibilityIdentifier("showMarkersToggle")
                    Picker("Style", selection: $settings.blockDisplay.style) {
                        ForEach(BlockDisplay.Style.allCases) { Text($0.title).tag($0) }
                    }
                    .accessibilityIdentifier("markerStylePicker")
                    .disabled(!settings.blockDisplay.showsMarkers)
                    Picker("Position", selection: $settings.blockDisplay.placement) {
                        ForEach(BlockDisplay.Placement.allCases) { Text($0.title).tag($0) }
                    }
                    .accessibilityIdentifier("markerSidePicker")
                    .disabled(!settings.blockDisplay.showsMarkers)
                    Toggle("Extend Arms into Code", isOn: $settings.blockDisplay.armsReachCode)
                        .accessibilityIdentifier("armsReachCodeToggle")
                        .disabled(!settings.blockDisplay.showsMarkers
                                  || settings.blockDisplay.style != .brackets
                                  || settings.blockDisplay.placement != .left)
                    Toggle("Colour Each Level", isOn: $settings.blockDisplay.coloursByDepth)
                        .accessibilityIdentifier("colourByDepthToggle")
                    .disabled(!settings.blockDisplay.showsMarkers)
                } header: {
                    Text("Block Markers")
                } footer: {
                    Text("A marker runs from the start to the end of each block that spans several lines. Each nesting level has its own column, the same everywhere in the file, and outer markers enclose inner ones. Bracket arms stop at a margin all brackets share; Extend Arms into Code takes them on to just before the block's first and last lines. Fix Indentation in the ··· menu tidies the file. The block at the cursor is drawn in the accent colour. The toolbar button turns markers on and off.")
                }
                Section {
                    TextField("Name of This Phone", text: $phoneName)
                        .accessibilityIdentifier("phoneNameField")
                        .onChange(of: phoneName) { _, name in NearbyPhones.shared.setPhoneName(name) }
                } header: {
                    Text("Nearby Phones")
                } footer: {
                    Text("Other phones see this name when their scripts connect to yours with the nearby library.")
                }
                if !phones.isEmpty {
                    Section {
                        ForEach(phones) { phone in
                            LabeledContent(phone.name, value: phone.script)
                        }
                        .onDelete { offsets in
                            for phone in offsets.map({ phones[$0] }) { NearbyPhones.shared.forget(phone) }
                            phones = NearbyPhones.shared.allowed
                        }
                    } header: {
                        Text("Allowed Phones")
                    } footer: {
                        Text("These phones connect to the script beside them without a question. Swipe left to remove one; it is then asked about again.")
                    }
                }
                if !secrets.isEmpty {
                    Section {
                        ForEach(secrets, id: \.name) { secret in
                            LabeledContent {
                                Text(secret.info.scripts.joined(separator: ", "))
                            } label: {
                                if secret.info.needsConfirmation {
                                    Label(secret.name, systemImage: "faceid")
                                } else {
                                    Text(secret.name)
                                }
                            }
                        }
                        .onDelete { offsets in
                            for index in offsets { _ = try? SharedFolder.secrets.removeSecret(named: secrets[index].name) }
                            secrets = Self.savedSecrets()
                        }
                    } header: {
                        Text("Secrets")
                    } footer: {
                        Text("The scripts beside a secret can use it without a question. Those with the Face ID symbol need your confirmation every time. Swipe left to delete one from this phone.")
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private static func savedSecrets() -> [(name: String, info: LuaSecretInfo)] {
        ((try? SharedFolder.secrets.secrets()) ?? [:]).sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }
}
