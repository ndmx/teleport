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
    @Published private(set) var log: [String] = []

    init() {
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
    }

    func append(_ message: String) {
        let timestamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        log.append("[\(timestamp)] \(message)")
        if log.count > 80 {
            log.removeFirst(log.count - 80)
        }
    }

    private func startNotifications() {
        var error: UnsafeMutablePointer<CChar>?
        let result = LSStartDeviceNotifications({ event, devicePointer, _ in
            Task { @MainActor in
                MobileDeviceService.sharedCallback(event: event, devicePointer: devicePointer)
            }
        }, nil, &error)

        if result != 0 {
            state = .disconnected(Self.consume(error) ?? "Device notifications could not start.")
            return
        }

        append("Watching for USB iPhone connections.")
    }

    private static weak var activeInstance: MobileDeviceService?

    private static func sharedCallback(event: Int32, devicePointer: UnsafePointer<LSDeviceInfo>?) {
        activeInstance?.handle(event: event, devicePointer: devicePointer)
    }

    private func handle(event: Int32, devicePointer: UnsafePointer<LSDeviceInfo>?) {
        switch event {
        case 1:
            if let devicePointer {
                let device = Self.device(from: devicePointer.pointee)
                state = .connected(device)
                append("Connected to \(device.name).")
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

    private static func device(from info: LSDeviceInfo) -> ConnectedDevice {
        ConnectedDevice(
            name: string(info.name) ?? "iPhone",
            productType: string(info.productType) ?? "Unknown model",
            productVersion: string(info.productVersion) ?? "Unknown iOS",
            udid: string(info.udid) ?? "Unknown UDID",
            developerModeEnabled: info.developerModeEnabled
        )
    }

    private static func string(_ pointer: UnsafeMutablePointer<CChar>?) -> String? {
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
}
