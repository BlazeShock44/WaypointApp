import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum JourneyRouter {
    private static let session = URLSession(configuration: .ephemeral)

    static func routes(from start: SelectedCoordinate, to end: SelectedCoordinate,
                       avoidTolls: Bool) async throws -> [DrivingRoute] {
        let options: [String: Any] = [
            "locations": [start, end].map { ["lat": $0.latitude, "lon": $0.longitude] },
            "costing": "auto", "alternates": 2,
            "costing_options": ["auto": avoidTolls ? ["use_tolls": 0] : [:]],
            "format": "osrm", "shape_format": "geojson",
            "filters": ["action": "include", "attributes": ["shape_attributes.speed_limit", "edge.speed_limit"]]
        ]
        let json = try JSONSerialization.data(withJSONObject: options)
        var components = URLComponents(string: "https://valhalla1.openstreetmap.de/route")!
        components.queryItems = [URLQueryItem(name: "json", value: String(decoding: json, as: UTF8.self))]
        guard let url = components.url else { throw URLError(.badURL) }
        var request = URLRequest(url: url, timeoutInterval: 25)
        request.setValue("Waypoint/1.1 (github.com/BlazeShock44/WaypointApp)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if http.statusCode == 400 { throw RoutingError.noRoute }
        guard http.statusCode == 200 else { throw RoutingError.unavailable }
        return try decode(data, avoidTolls: avoidTolls)
    }

    static func decode(_ data: Data, avoidTolls: Bool) throws -> [DrivingRoute] {
        let response = try JSONDecoder().decode(Response.self, from: data)
        let routes = response.routes.compactMap { route -> DrivingRoute? in
            guard let leg = route.legs.first, route.legs.count == 1 else { return nil }
            let hasTolls = leg.steps.contains { step in
                step.intersections.contains {
                    $0.classes?.contains("toll") == true || $0.toll_collection != nil
                }
            }
            let coords = route.geometry.coordinates
            guard coords.allSatisfy({ $0.count >= 2 }) else { return nil }
            let points = coords.map { SelectedCoordinate(latitude: $0[1], longitude: $0[0]) }
            return DrivingRoute(name: leg.summary, points: points,
                                limits: leg.annotation?.maxspeed?.map { $0?.metersPerSecond } ?? [],
                                hasTolls: hasTolls, seconds: route.duration)
        }
        guard !routes.isEmpty else { throw RoutingError.noRoute }
        // Valhalla treats use_tolls as a preference. Reject known tolls as well.
        let choices = routes.filter { !avoidTolls || !$0.hasTolls }
        guard !choices.isEmpty else { throw RoutingError.tolls }
        return choices
    }

    private struct Response: Decodable {
        let routes: [Route]
        struct Route: Decodable {
            let geometry: Geometry
            let legs: [Leg]
            let duration: Double
        }
        struct Geometry: Decodable { let coordinates: [[Double]] }
        struct Leg: Decodable {
            let summary: String
            let steps: [Step]
            let annotation: Annotation?
        }
        struct Step: Decodable { let intersections: [Intersection] }
        struct Intersection: Decodable {
            let classes: [String]?
            let toll_collection: Toll?
            struct Toll: Decodable {}
        }
        struct Annotation: Decodable { let maxspeed: [Limit?]? }
        struct Limit: Decodable {
            let speed: Double?
            let unit: String?

            var metersPerSecond: Double? {
                guard let speed, speed > 0, speed < 255,
                      let unit, let scale = SpeedUnit(rawValue: unit) else { return nil }
                return speed * scale.factor
            }
        }
    }

    enum RoutingError: LocalizedError {
        case noRoute, tolls, unavailable

        var errorDescription: String? {
            switch self {
            case .noRoute: return "No driving route found. Try different places or a shorter trip."
            case .tolls: return "All returned routes include tolls. Change the route or turn off Avoid tolls."
            case .unavailable: return "The routing service is unavailable. Try again later."
            }
        }
    }
}
