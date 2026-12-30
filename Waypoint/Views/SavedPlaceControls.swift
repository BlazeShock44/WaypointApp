import SwiftUI

struct SavedPlace: Codable, Identifiable {
    let id: UUID
    let name: String
    let coordinate: SelectedCoordinate
}

struct SavedPlaceControls: View {
    let selection: SelectedCoordinate
    let onSelect: (SavedPlace) -> Void
    @AppStorage("savedPlaces") private var data = Data()
    @State private var showingList = false
    @State private var showingSave = false
    @State private var name = ""

    private var places: [SavedPlace] {
        (try? JSONDecoder().decode([SavedPlace].self, from: data)) ?? []
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        HStack {
            Button { showingList = true } label: {
                icon("book.fill")
            }
            .accessibilityLabel("Saved locations")
            Spacer()
            Button {
                name = ""
                showingSave = true
            } label: {
                icon("plus")
            }
            .accessibilityLabel("Save location")
        }
        .padding(.horizontal, 16)
        .alert("Save location?", isPresented: $showingSave) {
            TextField("Location name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let place = SavedPlace(id: UUID(), name: trimmedName, coordinate: selection)
                store([place] + places)
            }
            .disabled(trimmedName.isEmpty)
        }
        .sheet(isPresented: $showingList) {
            NavigationStack {
                List {
                    ForEach(places) { place in
                        Button {
                            showingList = false
                            onSelect(place)
                        } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(place.name).foregroundStyle(.primary)
                                    Text(String(format: "%.5f, %.5f", place.coordinate.latitude,
                                                place.coordinate.longitude))
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: "mappin.circle.fill").foregroundStyle(.red)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .onDelete { indices in
                        var updated = places
                        updated.remove(atOffsets: indices)
                        store(updated)
                    }
                }
                .overlay {
                    if places.isEmpty {
                        ContentUnavailableView("No saved locations", systemImage: "book",
                                               description: Text("Tap + on the map to save a pin."))
                    }
                }
                .navigationTitle("Saved locations")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    Button("Done") { showingList = false }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private func icon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.title3.weight(.semibold))
            .frame(width: 48, height: 48)
            .background(.regularMaterial, in: Circle())
            .shadow(color: .black.opacity(0.14), radius: 5, y: 2)
    }

    private func store(_ values: [SavedPlace]) {
        if let encoded = try? JSONEncoder().encode(values) { data = encoded }
    }
}
