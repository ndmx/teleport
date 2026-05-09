import Foundation
import PrivateMobileDeviceBridge

enum LocationServiceError: LocalizedError {
    case invalidLatitude
    case invalidLongitude
    case device(String, diagnostics: String?)

    var errorDescription: String? {
        switch self {
        case .invalidLatitude:
            return "Latitude must be between -90 and 90."
        case .invalidLongitude:
            return "Longitude must be between -180 and 180."
        case .device(let message, let diagnostics):
            let diagnosticBlock = diagnostics.map { "\n\n\($0)" } ?? ""
            if message.contains("kAMDInvalidServiceError") || message.contains("0xe8000022") || message.contains("InvalidService") {
                return """
                The iPhone refused the developer location service.

                Teleport could connect to the phone, but iOS did not allow either developer location service to start. Check the preflight below: if Developer Mode and DDI preparation are both OK, this iOS/Xcode pair likely requires the newer CoreDevice service-socket path instead of the older MobileDevice service start path.

                \(message)\(diagnosticBlock)
                """
            }
            if message.localizedCaseInsensitiveContains("Developer") {
                return """
                Developer Mode is required. On the iPhone, open Settings > Privacy & Security > Developer Mode, enable it, restart, and reconnect USB.

                \(message)\(diagnosticBlock)
                """
            }
            return "\(message)\(diagnosticBlock)"
        }
    }
}

struct LocationService {
    private let coreDevice = CoreDeviceService()

    func set(latitude: Double, longitude: Double, deviceIdentifier: String?) async throws {
        guard (-90...90).contains(latitude) else { throw LocationServiceError.invalidLatitude }
        guard (-180...180).contains(longitude) else { throw LocationServiceError.invalidLongitude }

        let preflight = await coreDevice.preflight(for: deviceIdentifier)

        try await Task.detached {
            var error: UnsafeMutablePointer<CChar>?
            let result = LSSetSimulatedLocation(latitude, longitude, &error)
            guard result == 0 else {
                throw LocationServiceError.device(
                    MobileDeviceService.consume(error) ?? "Location simulation failed.",
                    diagnostics: preflight.report
                )
            }
        }.value
    }

    func clear(deviceIdentifier: String?) async throws {
        let preflight = await coreDevice.preflight(for: deviceIdentifier)

        try await Task.detached {
            var error: UnsafeMutablePointer<CChar>?
            let result = LSClearSimulatedLocation(&error)
            guard result == 0 else {
                throw LocationServiceError.device(
                    MobileDeviceService.consume(error) ?? "Resetting location failed.",
                    diagnostics: preflight.report
                )
            }
        }.value
    }
}
