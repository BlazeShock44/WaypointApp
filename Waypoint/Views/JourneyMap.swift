import MapKit
import SwiftUI

struct JourneyMap: View {
    static let attribution = URL(string: "https://www.openstreetmap.org/copyright")!
    let route: DrivingRoute
    let position: SelectedCoordinate?
    @State private var camera: MapCameraPosition = .automatic
    @State private var line: MKPolyline?
    @State private var following = true

    var body: some View {
        Map(position: $camera) {
            if let line {
                MapPolyline(line)
                    .stroke(.blue, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
            }
            if let start = route.points.first, let end = route.points.last {
                Marker("Start", systemImage: "flag.fill", coordinate: start.coreLocationCoordinate)
                    .tint(.green)
                Marker("End", systemImage: "flag.checkered", coordinate: end.coreLocationCoordinate)
                    .tint(.red)
            }
            if let position {
                Annotation("Journey", coordinate: position.coreLocationCoordinate) {
                    Image(systemName: "car.fill")
                        .foregroundStyle(.white)
                        .padding(9)
                        .background(.blue, in: Circle())
                        .overlay(Circle().stroke(.white, lineWidth: 3))
                        .shadow(radius: 3)
                }
            }
        }
        .onChange(of: route.id, initial: true) { _, _ in
            let coords = route.points.map(\.coreLocationCoordinate)
            line = MKPolyline(coordinates: coords, count: coords.count)
            if let position {
                center(on: position)
            } else {
                camera = .automatic
            }
        }
        .onChange(of: camera.positionedByUser) { _, manual in
            if manual { following = false }
        }
        .onChange(of: position, initial: true) { _, point in
            if let point, following {
                withAnimation(.linear(duration: 0.45)) { center(on: point) }
            }
        }
        .overlay(alignment: .topLeading) {
            Link("© OpenStreetMap", destination: Self.attribution)
                .font(.caption2).padding(6).background(.regularMaterial, in: Capsule()).padding(8)
        }
        .overlay(alignment: .bottomTrailing) {
            if let position, !following {
                Button {
                    following = true
                    center(on: position)
                } label: {
                    Image(systemName: "location.fill").frame(width: 44, height: 44)
                        .background(.regularMaterial, in: Circle())
                }
                .accessibilityLabel("Follow journey")
                .padding()
            }
        }
    }

    private func center(on point: SelectedCoordinate) {
        camera = .region(MKCoordinateRegion(center: point.coreLocationCoordinate,
                                          latitudinalMeters: 950, longitudinalMeters: 950))
    }
}

struct FallbackSpeedView: View {
    @Environment(\.dismiss) private var dismiss
    let route: DrivingRoute
    let onStart: (Journey) -> Void
    @State private var input = ""
    @State private var unit: SpeedUnit = Locale.current.measurementSystem == .us ? .mph : .kph
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Enter speed", text: $input)
                        .keyboardType(.decimalPad)
                        .focused($focused)
                    Picker("Speed unit", selection: $unit) {
                        ForEach(SpeedUnit.allCases, id: \.self) { Text($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Fallback speed")
                } footer: {
                    Text("Enter 1–300. This speed applies only where no numeric road limit is available. The simulated journey time can differ from the route estimate.")
                }
                Button {
                    guard let fallback = unit.fallback(input) else { return }
                    onStart(Journey(route: route, fallback: fallback, unit: unit))
                } label: {
                    Text("Start journey").fontWeight(.semibold).frame(maxWidth: .infinity)
                }
                .disabled(unit.fallback(input) == nil)
            }
            .navigationTitle("Journey speed")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .onAppear { focused = true }
        }
    }
}
