import Foundation
import PrivateMobileDeviceBridge

struct ConnectedDevice: Equatable {
    var name: String
    var productType: String
    var productVersion: String
    var udid: String
    var developerModeEnabled: Bool
}

enum DeviceConnectionState: Equatable {
    case waiting
    case connected(ConnectedDevice)
    case disconnected(String)
}

@MainActor
final class MobileDeviceService: ObservableObject {
    @Published private(set) var state: DeviceConnectionState = .waiting
    @Published private(set) var log: [String]
    private let coreDevice = CoreDeviceService()
    private let logStore = AppLogStore.shared

    init() {
        log = logStore.recentLines(limit: 80)
        Self.activeInstance = self
        startNotifications()
    }

    func refresh() {
        var error: UnsafeMutablePointer<CChar>?
        guard let pointer = LSCopyCurrentDevice(&error) else {
            state = .disconnected(Self.consume(error) ?? "No iPhone is connected over USB.")
            append("Waiting for a USB iPhone.")
            return
        }

        let device = Self.device(from: pointer.pointee)
        LSFreeDeviceInfo(pointer)
        state = .connected(device)
        append("Connected to \(device.name).")
        enrichFromCoreDevice(device)
    }

    func append(_ message: String) {
        let timestamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        let line = "[\(timestamp)] \(message)"
        log.append(line)
        logStore.append(line)
        if log.count > 80 {
            log.removeFirst(log.count - 80)
        }
    }

    private func startNotifications() {
        var error: UnsafeMutablePointer<CChar>?
        let result = LSStartDeviceNotifications({ event, devicePointer, _ in
            let device = devicePointer.map { MobileDeviceService.device(from: $0.pointee) }
            Task { @MainActor in
                MobileDeviceService.sharedCallback(event: event, device: device)
            }
        }, nil, &error)

        if result != 0 {
            state = .disconnected(Self.consume(error) ?? "Device notifications could not start.")
            return
        }

        append("Watching for USB iPhone connections.")
    }

    private static weak var activeInstance: MobileDeviceService?

    private static func sharedCallback(event: Int32, device: ConnectedDevice?) {
        activeInstance?.handle(event: event, device: device)
    }

    private func handle(event: Int32, device: ConnectedDevice?) {
        switch event {
        case 1:
            if let device {
                state = .connected(device)
                append("Connected to \(device.name).")
                enrichFromCoreDevice(device)
            } else {
                refresh()
            }
        case 2:
            state = .disconnected("iPhone disconnected.")
            append("iPhone disconnected.")
        default:
            break
        }
    }

    nonisolated private static func device(from info: LSDeviceInfo) -> ConnectedDevice {
        ConnectedDevice(
            name: string(info.name) ?? "iPhone",
            productType: string(info.productType) ?? "Unknown model",
            productVersion: string(info.productVersion) ?? "Unknown iOS",
            udid: string(info.udid) ?? "Unknown UDID",
            developerModeEnabled: info.developerModeEnabled
        )
    }

    nonisolated private static func string(_ pointer: UnsafeMutablePointer<CChar>?) -> String? {
        guard let pointer else { return nil }
        return String(cString: pointer)
    }

    nonisolated static func consume(_ pointer: UnsafeMutablePointer<CChar>?) -> String? {
        guard let pointer else { return nil }
        let message = String(cString: pointer)
        LSFreeCString(pointer)
        return message
    }

    func becomeActiveNotificationTarget() {
        Self.activeInstance = self
    }

    private func enrichFromCoreDevice(_ device: ConnectedDevice) {
        Task {
            do {
                let details = try await coreDevice.details(for: device.udid)
                var enriched = device
                enriched.name = details.name ?? enriched.name
                if let marketingName = details.marketingName, let productType = details.productType {
                    enriched.productType = "\(marketingName) (\(productType))"
                } else {
                    enriched.productType = details.marketingName ?? details.productType ?? enriched.productType
                }
                enriched.productVersion = details.osVersion ?? enriched.productVersion
                enriched.udid = details.udid ?? enriched.udid
                enriched.developerModeEnabled = details.developerModeEnabled ?? enriched.developerModeEnabled

                if case .connected(let current) = state, current.udid == device.udid {
                    state = .connected(enriched)
                    if details.ddiServicesAvailable == true {
                        append("CoreDevice ready: Developer Mode and DDI services are available.")
                    } else {
                        append("CoreDevice details loaded; DDI services are not available yet.")
                    }
                }
            } catch {
                append("CoreDevice details failed: \(error.localizedDescription)")
            }
        }
    }
}
