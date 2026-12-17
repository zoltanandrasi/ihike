import SwiftUI

/// Asks for a Google Maps directions link and hands it to `onImport`.
struct LinkImportView: View {
    let onImport: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var focused: Bool

    private var hasLink: Bool { GoogleMapsLink.firstURL(in: text) != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("https://maps.app.goo.gl/…", text: $text, axis: .vertical)
                        .lineLimit(3...6)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focused)
                    PasteButton(payloadType: String.self) { strings in
                        if let first = strings.first { text = first }
                    }
                } header: {
                    Text("Google Maps link")
                } footer: {
                    Text("In Google Maps, plan the route with Directions, then tap Share › Copy link and paste it here.")
                }

                Section {
                    Label {
                        Text("The link only contains the stops, not Google's path. iHike draws the path between them with Apple Maps walking directions, so it can differ from what Google Maps showed, and adds the elevation from a terrain model. Add more stops in Google Maps to keep the route on the trail you want.")
                    } icon: {
                        Image(systemName: "info.circle")
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Import from Google Maps")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") {
                        let link = text
                        dismiss()
                        onImport(link)
                    }
                    .disabled(!hasLink)
                }
            }
            .onAppear { focused = true }
        }
    }
}
