#pragma once

// Minimal private MobileDevice.framework surface used by the Objective-C bridge.
// This file documents the boundary for the Swift app; the concrete declarations
// live in PrivateMobileDeviceBridge/MobileDeviceBridge.m so SwiftUI stays clear
// of private C symbols.

typedef struct am_device *AMDeviceRef;
typedef struct am_device_notification *AMDeviceNotificationRef;

typedef struct am_device_notification_callback_info {
    AMDeviceRef device;
    unsigned int message;
    void *subscription;
} AMDeviceNotificationCallbackInfo;
