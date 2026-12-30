import MapKit
import SwiftUI

struct JourneyView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var origin = JourneyOrigin()
    @State private var start = ""
    @State private var end = ""
    @State private var useCurrent = false
    @State private var avoidTolls = false
    @State private var planning = false
    @State private var routes: [DrivingRoute] = []
    @State private var selected: DrivingRoute?
    @State private var endpoints = ""
    @State private var showingFallback = false
    @State private var confirmed: Journey?

    var body: some View {
        Group {
            if let trip = model.journey {
                JourneyMap(route: trip.route, position: trip.coordinate)
                    .safeAreaInset(edge: .bottom, spacing: 0) { liveControls(trip) }
            } else if model.simulatedCoordinate != nil && !model.isCellularLaunchRunning {
                VStack {
                    ContentUnavailableView("Simulation active", systemImage: "location.fill",
                        description: Text("Stop the current simulation before planning a journey."))
                    stopButton.padding()
                }
            } else if let selected {
                preview(selected)
            } else {
                planner
            }
        }
        .navigationTitle("Journey")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: model.simulatedCoordinate == nil) { _, stopped in
            if stopped && useCurrent {
                // The next plan needs a fresh GPS fix, even if the addresses didn't change.
                selected = nil
                routes = []
            }
        }
        .task(id: planning) {
            if planning { await findRoutes() }
        }
        .onDisappear {
            planning = false
            origin.cancel()
        }
        .sheet(isPresented: $showingFallback, onDismiss: {
            if let confirmed {
                model.startJourney(confirmed)
                self.confirmed = nil
            }
        }) {
            if let selected {
                FallbackSpeedView(route: selected) { trip in
                    confirmed = trip
                    showingFallback = false
                }
            }
        }
    }

    private var planner: some View {
        Form {
            Section {
                HStack {
                    Image(systemName: "circle.circle.fill").foregroundStyle(.blue)
                    if useCurrent {
                        Text("Current Location").foregroundStyle(.blue)
                        Spacer()
                        Button("Edit") { useCurrent = false }.buttonStyle(.borderless)
                    } else {
                        TextField("Starting location", text: $start)
                    }
                }
                HStack {
                    Image(systemName: "mappin.circle.fill").foregroundStyle(.red)
                    TextField("Ending location", text: $end)
                }
                if !useCurrent {
                    Button { useCurrent = true } label: {
                        Label("Start at Current Location", systemImage: "location.fill")
                    }
                }
            } header: {
                Text("Plan a drive")
            }
            Section {
                Toggle("Avoid tolls", isOn: $avoidTolls)
            } footer: {
                Text("Apple Maps searches for places. Waypoint sends both coordinates to the public Valhalla service for routing, including your position if you choose Current Location.")
            }
            Section {
                Button { planning = true } label: {
                    HStack {
                        Spacer()
                        if planning { ProgressView() }
                        Text(planning ? "Finding routes…" : "Find routes").bold()
                        Spacer()
                    }
                }
                .disabled(!canPlan)
            } footer: {
                Link("Road data © OpenStreetMap contributors", destination: JourneyMap.attribution)
            }
        }
        .disabled(planning)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            if planning {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        planning = false
                        origin.cancel()
                    }
                }
            }
        }
    }

    private var canPlan: Bool {
        (useCurrent || !start.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            && !end.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func preview(_ route: DrivingRoute) -> some View {
        VStack(spacing: 0) {
            JourneyMap(route: route, position: nil)
                .id(route.id)
            VStack(alignment: .leading, spacing: 10) {
                Text(endpoints).font(.subheadline.bold()).lineLimit(2)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(routes) { option in
                            let active = option.id == route.id
                            Button {
                                selected = option
                            } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    Label("\(option.estimatedMinutes) min · \(distance(option.distance))",
                                          systemImage: active ? "checkmark.circle.fill" : "circle")
                                        .font(.subheadline.bold())
                                    Text(option.name.isEmpty ? "Driving route" : option.name)
                                        .font(.caption).lineLimit(2)
                                    if option.hasTolls {
                                        Text("Tolls").font(.caption.bold()).foregroundStyle(.orange)
                                    }
                                }
                                .frame(width: 185, alignment: .leading)
                                .padding(12)
                                .background(active ? Color.accentColor.opacity(0.14) : Color.secondary.opacity(0.08),
                                            in: RoundedRectangle(cornerRadius: 14))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(active ? .isSelected : [])
                        }
                    }
                }
                Text(routes.count == 1 ? "Only one route found." : "Select a route to preview it.")
                    .font(.caption).foregroundStyle(.secondary)
                Button { showingFallback = true } label: {
                    Text("Continue").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
            }
            .padding()
            .background(.regularMaterial)
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Edit") { selected = nil; routes = [] }
            }
        }
    }

    private func liveControls(_ trip: Journey) -> some View {
        VStack(spacing: 10) {
            HStack {
                if model.areLocationWritesPausedForCellularHandoff {
                    Text("Paused · See Map for connection options")
                } else if trip.arrived {
                    Text("Arrived · Holding destination")
                } else {
                    VStack(alignment: .leading) {
                        Text("\(Int((trip.speed / trip.unit.factor).rounded())) \(trip.unit.rawValue)")
                            .font(.title2.bold().monospacedDigit())
                        Text(trip.usingFallback ? "Fallback speed" : "Road speed limit").font(.caption)
                    }
                    Spacer()
                    Text("\(distance(max(0, trip.route.distance - trip.traveled))) left")
                }
            }
            ProgressView(value: min(1, trip.traveled / trip.route.distance))
            stopButton
            Text("Stop restores your real GPS location.").font(.caption).foregroundStyle(.secondary)
        }
        .padding().background(.regularMaterial)
    }

    private var stopButton: some View {
        Button(role: .destructive) {
            Task { await model.stopSimulation() }
        } label: {
            Label("Stop", systemImage: "stop.fill").frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent).controlSize(.large)
        .disabled(model.isChangingSimulation || model.isCellularLaunchRunning)
    }

    private func distance(_ meters: Double) -> String {
        MKDistanceFormatter().string(fromDistance: meters)
    }

    private func findRoutes() async {
        defer { if !Task.isCancelled { planning = false } }
        do {
            let from: (SelectedCoordinate, String)
            if useCurrent {
                from = (try await origin.current(), "Current Location")
            } else {
                from = try await resolve(start)
            }
            let to = try await resolve(end)
            try Task.checkCancellation()
            let results = try await JourneyRouter.routes(from: from.0, to: to.0, avoidTolls: avoidTolls)
            try Task.checkCancellation()
            endpoints = "\(from.1) → \(to.1)"
            routes = results
            selected = results.first
        } catch {
            guard !Task.isCancelled, planning else { return }
            let message = error is CLError
                ? "Couldn’t get a current GPS fix. Allow location access in Settings or enter a starting address."
                : error.localizedDescription
            model.presentError(title: "Couldn’t plan journey", message: message)
        }
    }

    private func resolve(_ text: String) async throws -> (SelectedCoordinate, String) {
        try Task.checkCancellation()
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        let result = try await MKLocalSearch(request: request).start()
        try Task.checkCancellation()
        guard let item = result.mapItems.first else { throw PlaceSearchError.noResults }
        return (SelectedCoordinate(item.placemark.coordinate), item.placemark.title ?? item.name ?? text)
    }
}
