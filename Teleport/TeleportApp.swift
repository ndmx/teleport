import SwiftUI

@main
struct TeleportApp: App {
    @StateObject private var mobileDevice = MobileDeviceService()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(mobileDevice)
        }
        .windowStyle(.titleBar)

        MenuBarExtra("Teleport", systemImage: "location.fill") {
            MenuBarView()
                .environmentObject(mobileDevice)
        }
    }
}

private struct MenuBarView: View {
    @EnvironmentObject private var mobileDevice: MobileDeviceService
    @State private var isBusy = false

    private let locationService = LocationService()

    var body: some View {
        VStack(alignment: .leading) {
            Text(menuTitle)
                .font(.headline)

            Divider()

            ForEach(LocationPreset.defaults.prefix(6)) { preset in
                Button(preset.name) {
                    set(preset)
                }
                .disabled(isBusy)
            }

            Divider()

            Button("Reset to Real GPS") {
                reset()
            }
            .disabled(isBusy)

            Button("Refresh Device") {
                mobileDevice.refresh()
            }
            .disabled(isBusy)

            Divider()

            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
        }
        .padding(8)
        .onAppear {
            mobileDevice.becomeActiveNotificationTarget()
        }
    }

    private var menuTitle: String {
        if case .connected(let device) = mobileDevice.state {
            return device.name
        }
        return "No iPhone Connected"
    }

    private func set(_ preset: LocationPreset) {
        run("Menu preset: \(preset.name)") {
            try await locationService.set(latitude: preset.latitude, longitude: preset.longitude, deviceIdentifier: currentDeviceIdentifier)
            return "Location set to \(preset.name)."
        }
    }

    private func reset() {
        run("Menu reset") {
            try await locationService.clear(deviceIdentifier: currentDeviceIdentifier)
            return "Location reset to real GPS."
        }
    }

    private var currentDeviceIdentifier: String? {
        if case .connected(let device) = mobileDevice.state {
            return device.udid
        }
        return nil
    }

    private func run(_ label: String, operation: @escaping () async throws -> String) {
        isBusy = true
        mobileDevice.append("\(label)...")
        Task {
            do {
                mobileDevice.append(try await operation())
            } catch {
                mobileDevice.append("Error: \(error.localizedDescription)")
            }
            isBusy = false
        }
    }
}
