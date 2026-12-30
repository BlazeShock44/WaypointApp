#if canImport(CoreLocation)
import CoreLocation
#endif
import Foundation

struct SelectedCoordinate: Codable, Equatable, Sendable {
    var latitude: Double
    var longitude: Double

    init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    #if canImport(CoreLocation)
    init(_ coordinate: CLLocationCoordinate2D) {
        self.init(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }

    var coreLocationCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
    #endif

    var isValid: Bool {
        #if canImport(CoreLocation)
        return CLLocationCoordinate2DIsValid(coreLocationCoordinate)
        #else
        return (-90.0...90.0).contains(latitude)
            && (-180.0...180.0).contains(longitude)
        #endif
    }
}

