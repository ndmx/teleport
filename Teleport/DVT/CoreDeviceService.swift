import Foundation

struct CoreDeviceDetails {
    var name: String?
    var productType: String?
    var marketingName: String?
    var osVersion: String?
    var udid: String?
    var developerModeEnabled: Bool?
    var ddiServicesAvailable: Bool?
}

enum CoreDeviceServiceError: LocalizedError {
    case commandFailed(String)

    var errorDescription: String? {
        switch self {
        case .commandFailed(let message):
            return message
        }
    }
}

struct CoreDeviceService {
    func details(for deviceIdentifier: String) async throws -> CoreDeviceDetails {
        let jsonURL = temporaryJSONURL(prefix: "teleport-details")
        defer { try? FileManager.default.removeItem(at: jsonURL) }

        _ = try await runDevicectl([
            "device", "info", "details",
            "--device", deviceIdentifier,
            "--timeout", "30",
            "--json-output", jsonURL.path
        ])

        let data = try Data(contentsOf: jsonURL)
        let payload = try JSONDecoder().decode(DetailsPayload.self, from: data)

        return CoreDeviceDetails(
            name: payload.result.deviceProperties.name,
            productType: payload.result.hardwareProperties.productType,
            marketingName: payload.result.hardwareProperties.marketingName,
            osVersion: payload.result.deviceProperties.osVersionNumber,
            udid: payload.result.hardwareProperties.udid,
            developerModeEnabled: payload.result.deviceProperties.developerModeStatus == "enabled",
            ddiServicesAvailable: payload.result.deviceProperties.ddiServicesAvailable
        )
    }

    func prepareDeveloperDiskImage(for deviceIdentifier: String?) async throws {
        guard let deviceIdentifier, !deviceIdentifier.isEmpty, deviceIdentifier != "Unknown UDID" else {
            return
        }

        let jsonURL = temporaryJSONURL(prefix: "teleport-ddi")
        defer { try? FileManager.default.removeItem(at: jsonURL) }

        _ = try await runDevicectl([
            "device", "info", "ddiServices",
            "--device", deviceIdentifier,
            "--auto-mount-ddis",
            "--timeout", "60",
            "--json-output", jsonURL.path
        ])
    }

    private func runDevicectl(_ arguments: [String]) async throws -> String {
        try await Task.detached {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
            process.arguments = ["devicectl"] + arguments

            let output = Pipe()
            let error = Pipe()
            process.standardOutput = output
            process.standardError = error

            try process.run()
            process.waitUntilExit()

            let outputText = String(data: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let errorText = String(data: error.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let combined = ([outputText, errorText].filter { !$0.isEmpty }).joined(separator: "\n")

            guard process.terminationStatus == 0 else {
                throw CoreDeviceServiceError.commandFailed(combined.isEmpty ? "devicectl failed." : combined)
            }

            return combined
        }.value
    }

    private func temporaryJSONURL(prefix: String) -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString).json")
    }
}

private struct DetailsPayload: Decodable {
    let result: DetailsResult
}

private struct DetailsResult: Decodable {
    let hardwareProperties: HardwareProperties
    let deviceProperties: DeviceProperties
}

private struct HardwareProperties: Decodable {
    let productType: String?
    let marketingName: String?
    let udid: String?
}

private struct DeviceProperties: Decodable {
    let name: String?
    let osVersionNumber: String?
    let developerModeStatus: String?
    let ddiServicesAvailable: Bool?
}
