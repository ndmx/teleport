#!/usr/bin/env python3
"""
Check iPhone connection and Developer Mode status
"""

from pymobiledevice3.lockdown import create_using_usbmux

try:
    print("🔌 Checking iPhone connection...\n")
    lockdown = create_using_usbmux()

    print("✅ iPhone Connected!")
    print(f"📱 Device Name: {lockdown.display_name}")
    print(f"📱 Device Type: {lockdown.product_type}")
    print(f"📍 iOS Version: {lockdown.product_version}")
    print(f"🔢 UDID: {lockdown.udid}")

    # Check Developer Mode
    try:
        dev_mode = lockdown.get_value(key='DeveloperModeStatus')
        if dev_mode:
            print(f"\n✅ Developer Mode: Enabled")
            print("   You're ready to spoof locations!")
        else:
            print(f"\n⚠️  Developer Mode: Not enabled")
            print("   Please enable it to use location spoofing")
    except:
        print(f"\n⚠️  Developer Mode: Unknown (may need to be enabled)")

    print(f"\n💡 To use the location spoofer, run:")
    print(f"   python3 spoof_location.py --preset nyc")

except Exception as e:
    print(f"❌ Could not connect to iPhone")
    print(f"   Error: {e}")
    print(f"\n💡 Make sure:")
    print(f"   - iPhone is connected via USB")
    print(f"   - iPhone is unlocked")
    print(f"   - You tapped 'Trust' on your iPhone")
