import MapKit
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var mobileDevice: MobileDeviceService
    @State private var latitude = "40.7128"
    @State private var longitude = "-74.0060"
    @State private var selectedPresetID: String?
    @State private var mapCoordinate = CLLocationCoordinate2D(latitude: 40.7128, longitude: -74.0060)
    @State private var isBusy = false
    @State private var alertMessage: String?

    private let locationService = LocationService()
    private let presets = LocationPreset.defaults

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            deviceStatus

            GroupBox("Map") {
                VStack(alignment: .leading, spacing: 8) {
                    MapPinPicker(coordinate: $mapCoordinate) { coordinate in
                        updateCoordinateFields(coordinate)
                        mobileDevice.append(String(format: "Dropped pin at %.6f, %.6f.", coordinate.latitude, coordinate.longitude))
                    }
                    .frame(minHeight: 280)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                    Text(String(format: "Selected: %.6f, %.6f", mapCoordinate.latitude, mapCoordinate.longitude))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                .padding(.top, 4)
            }

            GroupBox("Presets") {
                PresetView(
                    presets: presets,
                    selectedPresetID: selectedPresetID,
                    isBusy: isBusy,
                    onSelect: setPreset
                )
                .padding(.top, 4)
            }

            GroupBox("Custom Coordinates") {
                HStack(spacing: 12) {
                    TextField("Latitude", text: $latitude)
                        .textFieldStyle(.roundedBorder)
                    TextField("Longitude", text: $longitude)
                        .textFieldStyle(.roundedBorder)
                    Button("Set") {
                        setCustom()
                    }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(isBusy)
                }
                .padding(.top, 4)
            }

            HStack {
                Button("Reset to Real GPS") {
                    resetLocation()
                }
                .disabled(isBusy)

                Button("Refresh Device") {
                    mobileDevice.refresh()
                }
                .disabled(isBusy)

                if isBusy {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            GroupBox("Status Log") {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(Array(mobileDevice.log.enumerated()), id: \.offset) { index, line in
                                Text(line)
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id(index)
                            }
                        }
                    }
                    .frame(minHeight: 110)
                    .onChange(of: mobileDevice.log.count) { _ in
                        if let last = mobileDevice.log.indices.last {
                            proxy.scrollTo(last, anchor: .bottom)
                        }
                    }
                }
            }
        }
        .padding(20)
        .frame(minWidth: 760, minHeight: 860)
        .alert("Teleport", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(alertMessage ?? "")
        }
        .onAppear {
            mobileDevice.becomeActiveNotificationTarget()
            mobileDevice.refresh()
        }
    }

    private var deviceStatus: some View {
        HStack(alignment: .top, spacing: 12) {
            Circle()
                .fill(statusColor)
                .frame(width: 10, height: 10)
                .padding(.top, 5)

            VStack(alignment: .leading, spacing: 4) {
                Text(statusTitle)
                    .font(.headline)
                Text(statusDetail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            Spacer()
        }
        .padding(14)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
    }

    private var statusColor: Color {
        switch mobileDevice.state {
        case .connected:
            return .green
        case .waiting:
            return .orange
        case .disconnected:
            return .red
        }
    }

    private var statusTitle: String {
        switch mobileDevice.state {
        case .connected(let device):
            return "Connected: \(device.name)"
        case .waiting:
            return "Waiting for iPhone"
        case .disconnected:
            return "Not Connected"
        }
    }

    private var statusDetail: String {
        switch mobileDevice.state {
        case .connected(let device):
            let developer = device.developerModeEnabled ? "Developer Mode enabled" : "Developer Mode not confirmed"
            return "\(device.productType) | iOS \(device.productVersion) | \(developer) | \(device.udid)"
        case .waiting:
            return "Plug in an unlocked iPhone and trust this Mac."
        case .disconnected(let reason):
            return reason
        }
    }

    private func setPreset(_ preset: LocationPreset) {
        latitude = String(preset.latitude)
        longitude = String(preset.longitude)
        mapCoordinate = CLLocationCoordinate2D(latitude: preset.latitude, longitude: preset.longitude)
        selectedPresetID = preset.id
        perform("Setting \(preset.name)") {
            try await locationService.set(latitude: preset.latitude, longitude: preset.longitude, deviceIdentifier: currentDeviceIdentifier)
            return "Location set to \(preset.name). Open Maps on the iPhone to verify."
        }
    }

    private func setCustom() {
        guard let lat = Double(latitude), let lon = Double(longitude) else {
            alertMessage = "Enter valid numeric latitude and longitude."
            return
        }
        mapCoordinate = CLLocationCoordinate2D(latitude: lat, longitude: lon)
        selectedPresetID = nil
        perform("Setting custom location") {
            try await locationService.set(latitude: lat, longitude: lon, deviceIdentifier: currentDeviceIdentifier)
            return String(format: "Location set to %.6f, %.6f.", lat, lon)
        }
    }

    private func resetLocation() {
        selectedPresetID = nil
        perform("Resetting location") {
            try await locationService.clear(deviceIdentifier: currentDeviceIdentifier)
            return "Location reset to real GPS."
        }
    }

    private func updateCoordinateFields(_ coordinate: CLLocationCoordinate2D) {
        selectedPresetID = nil
        latitude = String(format: "%.6f", coordinate.latitude)
        longitude = String(format: "%.6f", coordinate.longitude)
    }

    private var currentDeviceIdentifier: String? {
        if case .connected(let device) = mobileDevice.state {
            return device.udid
        }
        return nil
    }

    private func perform(_ logPrefix: String, operation: @escaping () async throws -> String) {
        isBusy = true
        mobileDevice.append("\(logPrefix)...")

        Task {
            do {
                let success = try await operation()
                mobileDevice.append(success)
                alertMessage = success
            } catch {
                let message = error.localizedDescription
                mobileDevice.append("Error: \(message)")
                alertMessage = message
            }
            isBusy = false
        }
    }
}
