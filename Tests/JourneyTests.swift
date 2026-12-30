import Foundation

@main
struct JourneyTests {
    static func main() async throws {
        let first = SelectedCoordinate(latitude: 0, longitude: 0)
        let second = SelectedCoordinate(latitude: 0, longitude: 0.001)
        let last = SelectedCoordinate(latitude: 0, longitude: 0.002)
        let route = DrivingRoute(name: "Test", points: [first, first, second, last],
                                 limits: [nil, 10, nil], hasTolls: false, seconds: 30)!
        var trip = Journey(route: route, fallback: 5, unit: .kph)
        trip.advance(seconds: 1)
        precondition(!trip.usingFallback && trip.speed == 10 && trip.traveled == 10)
        trip.advance(seconds: route.lengths[1] / 10 + 1)
        precondition(trip.usingFallback && trip.speed == 5)
        precondition(abs(trip.traveled - route.lengths[1] - 10) < 0.001)
        precondition(abs(trip.coordinate.longitude - 0.00109) < 0.000001)
        trip.advance(seconds: 60)
        trip.advance(seconds: 5)
        precondition(trip.arrived && trip.coordinate == last && trip.speed == 0)
        precondition(SpeedUnit.kph.fallback("36") == 10)
        precondition(abs(SpeedUnit.mph.fallback("12,5")! - 5.588) < 0.0001)
        for value in ["", "-2", "0", "NaN", "inf", "301", "slow"] {
            precondition(SpeedUnit.mph.fallback(value) == nil)
        }

        let fixture = """
        {"routes":[
          {"geometry":{"coordinates":[[0,0],[1,0],[2,0],[3,0]]},"duration":500,
           "legs":[{"summary":"Free","steps":[],"annotation":{"maxspeed":[
             {"speed":36,"unit":"km/h"},{"speed":20,"unit":"mph"},{"unknown":true}
           ]}}]},
          {"geometry":{"coordinates":[[0,0],[3,0]]},"duration":300,
           "legs":[{"summary":"Toll","steps":[{"intersections":[{"classes":["toll"]}]}]}]}
        ]}
        """
        let choices = try JourneyRouter.decode(Data(fixture.utf8), avoidTolls: false)
        precondition(choices.count == 2 && choices[1].hasTolls && choices[1].limits == [nil])
        let free = try JourneyRouter.decode(Data(fixture.utf8), avoidTolls: true)
        precondition(free.count == 1 && free[0].limits == [10, 20 * 0.44704, nil])
        let allTolls = fixture.replacingOccurrences(of: #""steps":[]"#,
            with: #""steps":[{"intersections":[{"toll_collection":{"type":"toll_booth"}}]}]"#)
        do {
            _ = try JourneyRouter.decode(Data(allTolls.utf8), avoidTolls: true)
            fatalError("Expected all tolls to be excluded")
        } catch JourneyRouter.RoutingError.tolls {}
        print("Journey tests passed")

        if CommandLine.arguments.contains("--live") {
            let routes = try await JourneyRouter.routes(
                from: SelectedCoordinate(latitude: 48.85, longitude: 2.35),
                to: SelectedCoordinate(latitude: 48.89, longitude: 2.32),
                avoidTolls: true
            )
            for route in routes {
                let known = route.limits.compactMap { $0 }.count
                print(route.name, known, "known limits of", route.lengths.count, "segments")
                precondition(known > 0 && !route.hasTolls)
            }
        }
    }
}
