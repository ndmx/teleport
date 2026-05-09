# Teleport

A native macOS SwiftUI app for simulating iPhone GPS locations over USB.

The active app is the Swift package in `Teleport/` with a small Objective-C bridge to Apple's private `MobileDevice.framework`.

## What It Does

- Detects connected USB iPhones through native MobileDevice notifications
- Uses Xcode CoreDevice to confirm model/iOS/Developer Mode and prepare DDI services
- Shows device name, model, iOS version, UDID, and Developer Mode status
- Drops a pin on an interactive map to choose the target location
- Sets preset locations from the main window or menu bar
- Sets custom latitude and longitude values
- Resets the iPhone back to real GPS
- Builds without Python, `pymobiledevice3`, or a terminal runtime dependency

## Requirements

- macOS 13 or newer
- Xcode installed at `/Applications/Xcode.app`
- iPhone connected over USB
- The iPhone must be unlocked and trusted by this Mac
- Developer Mode must be enabled on the iPhone for location simulation

On iPhone, enable Developer Mode at:

`Settings > Privacy & Security > Developer Mode`

## Build And Run

Run directly from SwiftPM:

```bash
swift run Teleport
```

Build a local `.app` bundle:

```bash
Scripts/build_app.sh
open build/Teleport.app
```

## Architecture

```text
Teleport/
├── MobileDevice/
│   ├── MobileDevice.h
│   └── MobileDeviceService.swift
├── DVT/
│   ├── CoreDeviceService.swift
│   └── LocationService.swift
├── Views/
│   ├── ContentView.swift
│   ├── MapPinPicker.swift
│   └── PresetView.swift
└── Models/
    ├── AppLogStore.swift
    └── LocationPreset.swift

PrivateMobileDeviceBridge/
├── include/MobileDeviceBridge.h
└── MobileDeviceBridge.m
```

The Swift app calls into `PrivateMobileDeviceBridge`, which handles private framework calls. Location simulation tries Xcode's DVT path first:

- MobileDevice starts `com.apple.instruments.remoteserver.DVTSecureSocketProxy`
- Xcode's `DTXConnectionServices.framework` opens the DTX channel
- The app sends `simulateLocationWithLatitude:longitude:` or `stopLocationSimulation`

If DVT is unavailable, it tries Xcode's DTDeviceKit helper:

- `com.apple.dt.simulatelocation`
- `DTDKSimulateLocation`
- `DTDKStopSimulatingLocation`

Status logs are persisted at:

`~/Library/Application Support/Teleport/Teleport.log`

## Notes

This uses private Apple frameworks, the same family of APIs used by Xcode. It is intended as a local developer tool, not something to ship through the Mac App Store.

## Troubleshooting

`kAMDInvalidServiceError (0xE8000022)` means the iPhone refused one of the developer services Teleport tried to start. Teleport now includes a CoreDevice preflight report in this error, including Xcode version, selected developer directory, device model/iOS, Developer Mode status, and DDI preparation status.

Teleport asks Xcode CoreDevice to prepare Developer Disk Image services before setting or clearing location. If Developer Mode and DDI preparation both show as OK but service startup still fails, the connected iOS/Xcode pair likely requires the newer CoreDevice service-socket path rather than MobileDevice service startup.

If this happens:

1. Unlock the iPhone.
2. Reconnect USB and tap Trust if prompted.
3. Confirm Developer Mode is enabled at `Settings > Privacy & Security > Developer Mode`.
4. Restart the iPhone if Developer Mode was recently changed.
5. Open Xcode once with the phone connected if developer services still refuse to start.
