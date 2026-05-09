# Teleport

A native macOS SwiftUI app for simulating iPhone GPS locations over USB.

The original Python prototype has been moved to `LegacyPython/` for reference. The active app is now the Swift package in `Teleport/` with a small Objective-C bridge to Apple's private `MobileDevice.framework`.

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
    └── LocationPreset.swift

PrivateMobileDeviceBridge/
├── include/MobileDeviceBridge.h
└── MobileDeviceBridge.m
```

The Swift app calls into `PrivateMobileDeviceBridge`, which handles private framework calls. Location simulation tries Xcode's DVT path first:

- MobileDevice starts `com.apple.instruments.remoteserver.DVTSecureSocketProxy`
- Xcode's `DTXConnectionServices.framework` opens the DTX channel
- The app sends `simulateLocationWithLatitude:longitude:` or `stopLocationSimulation`

If DVT is unavailable, it falls back to the older lockdown developer service:

- `com.apple.dt.simulatelocation`
- command `0` plus latitude/longitude strings to set
- command `1` to clear

## Notes

This uses private Apple frameworks, the same family of APIs used by Xcode. It is intended as a local developer tool, not something to ship through the Mac App Store.

## Troubleshooting

`kAMDInvalidServiceError (0xE8000022)` means the iPhone refused one of the developer services Teleport tried to start. Usually that means the iPhone is locked, has not trusted this Mac, Developer Mode is off, or the phone needs to be restarted after enabling Developer Mode.

Teleport asks Xcode CoreDevice to prepare Developer Disk Image services before setting or clearing location. If service startup still fails, open Xcode once with the phone connected and wait for device preparation to finish.

If this happens:

1. Unlock the iPhone.
2. Reconnect USB and tap Trust if prompted.
3. Confirm Developer Mode is enabled at `Settings > Privacy & Security > Developer Mode`.
4. Restart the iPhone if Developer Mode was recently changed.
5. Open Xcode once with the phone connected if developer services still refuse to start.
