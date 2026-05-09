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

struct CoreDevicePreflight {
    var requestedDeviceIdentifier: String?
    var xcodeDeveloperDir: String
    var xcodeVersion: String
    var details: CoreDeviceDetails?
    var detailsError: String?
    var ddiPreparation: String

    var report: String {
        var lines = [
            "CoreDevice preflight:",
            "- Requested device: \(requestedDeviceIdentifier ?? "none")",
            "- Xcode: \(xcodeVersion)",
            "- Developer dir: \(xcodeDeveloperDir)"
        ]

        if let details {
            let deviceName = details.name ?? "Unknown name"
            let model = [details.marketingName, details.productType].compactMap { $0 }.joined(separator: " ")
            let os = details.osVersion ?? "Unknown iOS"
            let developerMode = details.developerModeEnabled.map { $0 ? "enabled" : "disabled" } ?? "unknown"
            let ddiAvailable = details.ddiServicesAvailable.map { $0 ? "available" : "not available" } ?? "unknown"

            lines.append("- Device: \(deviceName)")
            lines.append("- Model: \(model.isEmpty ? "Unknown model" : model)")
            lines.append("- iOS: \(os)")
            lines.append("- Developer Mode: \(developerMode)")
            lines.append("- DDI services before mount: \(ddiAvailable)")
            if let udid = details.udid {
                lines.append("- CoreDevice UDID: \(udid)")
            }
        } else {
            lines.append("- Device details: failed")
        }

        if let detailsError {
            lines.append("- Details error: \(detailsError)")
        }

        lines.append("- DDI preparation: \(ddiPreparation)")
        return lines.joined(separator: "\n")
    }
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
    func preflight(for deviceIdentifier: String?) async -> CoreDevicePreflight {
        async let developerDir = processOutput(executable: "/usr/bin/xcode-select", arguments: ["-p"])
        async let version = processOutput(executable: "/usr/bin/xcodebuild", arguments: ["-version"])

        let resolvedDeveloperDir = (try? await developerDir.trimmingCharacters(in: .whitespacesAndNewlines)) ?? "Unavailable"
        let resolvedVersion = (try? await version.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\n", with: " ")) ?? "Unavailable"

        guard let deviceIdentifier, !deviceIdentifier.isEmpty, deviceIdentifier != "Unknown UDID" else {
            return CoreDevicePreflight(
                requestedDeviceIdentifier: deviceIdentifier,
                xcodeDeveloperDir: resolvedDeveloperDir,
                xcodeVersion: resolvedVersion,
                details: nil,
                detailsError: "No CoreDevice identifier was available from MobileDevice.",
                ddiPreparation: "skipped"
            )
        }

        let detailsResult: Result<CoreDeviceDetails, Error>
        do {
            detailsResult = .success(try await details(for: deviceIdentifier))
        } catch {
            detailsResult = .failure(error)
        }

        let ddiPreparation: String
        do {
            try await prepareDeveloperDiskImage(for: deviceIdentifier)
            ddiPreparation = "succeeded"
        } catch {
            ddiPreparation = "failed: \(error.localizedDescription)"
        }

        switch detailsResult {
        case .success(let details):
            return CoreDevicePreflight(
                requestedDeviceIdentifier: deviceIdentifier,
                xcodeDeveloperDir: resolvedDeveloperDir,
                xcodeVersion: resolvedVersion,
                details: details,
                detailsError: nil,
                ddiPreparation: ddiPreparation
            )
        case .failure(let error):
            return CoreDevicePreflight(
                requestedDeviceIdentifier: deviceIdentifier,
                xcodeDeveloperDir: resolvedDeveloperDir,
                xcodeVersion: resolvedVersion,
                details: nil,
                detailsError: error.localizedDescription,
                ddiPreparation: ddiPreparation
            )
        }
    }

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
        try await processOutput(executable: "/usr/bin/xcrun", arguments: ["devicectl"] + arguments)
    }

    private func processOutput(executable: String, arguments: [String]) async throws -> String {
        try await Task.detached {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments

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
                throw CoreDeviceServiceError.commandFailed(combined.isEmpty ? "\(executable) failed." : combined)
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
