import SwiftUI
import UniformTypeIdentifiers

struct RouteListView: View {
    @Environment(RouteStore.self) private var store
    @State private var showImporter = false
    @State private var path: [SavedRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if store.routes.isEmpty {
                    ContentUnavailableView {
                        Label("No routes yet", systemImage: "mountain.2")
                    } description: {
                        Text("Import the GPX file of your hike to see its elevation profile.")
                    } actions: {
                        Button("Import GPX", action: presentImporter)
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    List {
                        ForEach(store.routes) { route in
                            NavigationLink(value: route) {
                                Label(route.name, systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                            }
                        }
                        .onDelete { offsets in
                            offsets.map { store.routes[$0] }.forEach(store.delete)
                        }
                    }
                }
            }
            .navigationTitle("iHike")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(action: presentImporter) {
                        Label("Import GPX", systemImage: "plus")
                    }
                }
            }
            .navigationDestination(for: SavedRoute.self) { route in
                RouteDetailView(savedRoute: route)
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.gpx, .xml],
                          allowsMultipleSelection: false) { result in
                showImporter = false
                switch result {
                case .success(let urls): if let url = urls.first { open(url) }
                case .failure(let error): store.importError = error.localizedDescription
                }
            } onCancellation: {
                showImporter = false
            }
            // "Open in iHike" from the Files app, AirDrop, Mail, etc.
            .onOpenURL { url in open(url) }
            .overlay {
                if store.isImporting {
                    ProgressView("Importing route…")
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .disabled(store.isImporting)
            .alert("Couldn't import the file", isPresented: showingError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(store.importError ?? "")
            }
        }
    }

    private var showingError: Binding<Bool> {
        Binding(get: { store.importError != nil },
                set: { if !$0 { store.importError = nil } })
    }

    /// Shows the file picker. When the picker is closed by swiping it down,
    /// SwiftUI can leave `showImporter` stuck at `true`, so setting it to `true`
    /// again changes nothing and the import buttons seem dead. If the flag is
    /// still set, clear it first and present on the next run loop turn.
    private func presentImporter() {
        guard showImporter else {
            showImporter = true
            return
        }
        showImporter = false
        DispatchQueue.main.async { showImporter = true }
    }

    private func open(_ url: URL) {
        Task {
            if let route = await store.importGPX(from: url) {
                path = [route]
            }
        }
    }
}
