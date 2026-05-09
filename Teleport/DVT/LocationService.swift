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
            if message.contains("kAMDInvalidServiceError") || message.contains("0xe8000022") || message.contains("InvalidService") {
                return """
                The iPhone refused the developer location service.

                Make sure the iPhone is unlocked, trusted, and has Developer Mode enabled at Settings > Privacy & Security > Developer Mode. If it was just enabled, restart the iPhone and reconnect USB.

                \(message)
                """
            }
            if message.localizedCaseInsensitiveContains("Developer") {
                return """
                Developer Mode is required. On the iPhone, open Settings > Privacy & Security > Developer Mode, enable it, restart, and reconnect USB.

                \(message)
                """
            }
            return message
        }
    }
}

struct LocationService {
    private let coreDevice = CoreDeviceService()

    func set(latitude: Double, longitude: Double, deviceIdentifier: String?) async throws {
        guard (-90...90).contains(latitude) else { throw LocationServiceError.invalidLatitude }
        guard (-180...180).contains(longitude) else { throw LocationServiceError.invalidLongitude }

        try await coreDevice.prepareDeveloperDiskImage(for: deviceIdentifier)

        try await Task.detached {
            var error: UnsafeMutablePointer<CChar>?
            let result = LSSetSimulatedLocation(latitude, longitude, &error)
            guard result == 0 else {
                throw LocationServiceError.device(MobileDeviceService.consume(error) ?? "Location simulation failed.")
            }
        }.value
    }

    func clear(deviceIdentifier: String?) async throws {
        try await coreDevice.prepareDeveloperDiskImage(for: deviceIdentifier)

        try await Task.detached {
            var error: UnsafeMutablePointer<CChar>?
            let result = LSClearSimulatedLocation(&error)
            guard result == 0 else {
                throw LocationServiceError.device(MobileDeviceService.consume(error) ?? "Resetting location failed.")
            }
        }.value
    }
}
