import Foundation
import PrivateMobileDeviceBridge

enum LocationServiceError: LocalizedError {
    case invalidLatitude
    case invalidLongitude
    case device(String)

    var errorDescription: String? {
        switch self {
        case .invalidLatitude:
            return "Latitude must be between -90 and 90."
        case .invalidLongitude:
            return "Longitude must be between -180 and 180."
        case .device(let message):
            if message.contains("InvalidService") || message.contains("Developer") {
                return "Developer Mode is required. On the iPhone, open Settings > Privacy & Security > Developer Mode, enable it, then restart."
            }
            return message
        }
    }
}

struct LocationService {
    func set(latitude: Double, longitude: Double) async throws {
        guard (-90...90).contains(latitude) else { throw LocationServiceError.invalidLatitude }
        guard (-180...180).contains(longitude) else { throw LocationServiceError.invalidLongitude }

        try await Task.detached {
            var error: UnsafeMutablePointer<CChar>?
            let result = LSSetSimulatedLocation(latitude, longitude, &error)
            guard result == 0 else {
                throw LocationServiceError.device(MobileDeviceService.consume(error) ?? "Location simulation failed.")
            }
        }.value
    }

    func clear() async throws {
        try await Task.detached {
            var error: UnsafeMutablePointer<CChar>?
            let result = LSClearSimulatedLocation(&error)
            guard result == 0 else {
                throw LocationServiceError.device(MobileDeviceService.consume(error) ?? "Resetting location failed.")
            }
        }.value
    }
}
