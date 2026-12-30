import Foundation

struct DrivingRoute: Identifiable, Sendable {
    let id = UUID()
    let name: String
    let points: [SelectedCoordinate]
    let limits: [Double?] // meters per second, one per segment
    let lengths: [Double]
    let distance: Double
    let hasTolls: Bool
    let estimatedMinutes: Int

    init?(name: String, points: [SelectedCoordinate], limits: [Double?], hasTolls: Bool, seconds: Double) {
        guard points.count > 1, points.allSatisfy(\.isValid),
              seconds >= 0, seconds < 1e9 else { return nil }
        let lengths = zip(points, points.dropFirst()).map { $0.distance(to: $1) }
        let total = lengths.reduce(0, +)
        guard total > 0 else { return nil }
        self.name = name
        self.points = points
        self.hasTolls = hasTolls
        self.estimatedMinutes = max(1, Int((seconds / 60).rounded()))
        self.lengths = lengths
        self.distance = total
        // A mismatched annotation array cannot be safely aligned to the road geometry.
        self.limits = limits.count == lengths.count ? limits : Array(repeating: nil, count: lengths.count)
    }
}

private extension SelectedCoordinate {
    func distance(to other: Self) -> Double {
        let radians = Double.pi / 180
        let a = pow(sin((other.latitude - latitude) * radians / 2), 2)
            + cos(latitude * radians) * cos(other.latitude * radians)
            * pow(sin((other.longitude - longitude) * radians / 2), 2)
        return 12_742_000 * asin(sqrt(min(1, a)))
    }

    func interpolated(to other: Self, fraction: Double) -> Self {
        var delta = other.longitude - longitude
        if abs(delta) > 180 { delta += delta > 0 ? -360 : 360 }
        var lon = longitude + delta * fraction
        if abs(lon) > 180 { lon += lon > 0 ? -360 : 360 }
        return Self(latitude: latitude + (other.latitude - latitude) * fraction, longitude: lon)
    }
}

enum SpeedUnit: String, CaseIterable {
    case mph
    case kph = "km/h"

    var factor: Double { self == .mph ? 0.44704 : 1 / 3.6 }

    func fallback(_ input: String) -> Double? {
        guard let value = Double(input.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")), (1...300).contains(value) else { return nil }
        return value * factor
    }
}

struct Journey {
    let route: DrivingRoute
    let fallback: Double
    let unit: SpeedUnit
    private(set) var segment = 0
    private(set) var traveled = 0.0
    private var offset = 0.0

    init(route: DrivingRoute, fallback: Double, unit: SpeedUnit) {
        self.route = route
        self.fallback = fallback
        self.unit = unit
    }

    var arrived: Bool { segment == route.lengths.count }
    var usingFallback: Bool { !arrived && route.limits[segment] == nil }
    var speed: Double { arrived ? 0 : (route.limits[segment] ?? fallback) }
    var coordinate: SelectedCoordinate {
        let point = route.points[segment]
        guard !arrived, route.lengths[segment] > 0 else { return point }
        return point.interpolated(to: route.points[segment + 1], fraction: offset / route.lengths[segment])
    }

    mutating func advance(seconds: Double) {
        var remaining = seconds
        // Consume time, not distance, so each crossed segment uses its own limit.
        while !arrived && remaining > 0 {
            let length = route.lengths[segment] - offset
            let duration = length / speed
            if remaining < duration {
                let step = speed * remaining
                offset += step
                traveled += step
                return
            }
            remaining -= duration
            traveled += length
            segment += 1
            offset = 0
        }
        if arrived { traveled = route.distance }
    }
}
