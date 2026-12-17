import SwiftUI

/// Editor settings, shown in a sheet.
struct SettingsView: View {
    @Bindable var settings: EditorSettings
    @Environment(\.dismiss) private var dismiss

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
                    Picker("Position", selection: $settings.blockDisplay.side) {
                        ForEach(BlockDisplay.Side.allCases) { Text($0.title).tag($0) }
                    }
                    .accessibilityIdentifier("markerSidePicker")
                    .disabled(!settings.blockDisplay.showsMarkers)
                    Toggle("Colour Each Level", isOn: $settings.blockDisplay.coloursByDepth)
                        .accessibilityIdentifier("colourByDepthToggle")
                    .disabled(!settings.blockDisplay.showsMarkers)
                } header: {
                    Text("Block Markers")
                } footer: {
                    Text("A marker runs from the start to the end of each block that spans several lines, one column per nesting level. The block at the cursor is drawn in the accent colour. The toolbar button turns markers on and off.")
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
}
