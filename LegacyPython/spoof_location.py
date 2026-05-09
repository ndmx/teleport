#!/usr/bin/env python3
"""
iPhone Location Spoofer
A tool to set custom GPS locations on your iPhone using pymobiledevice3
"""

import sys
import argparse
from pymobiledevice3.lockdown import create_using_usbmux
from pymobiledevice3.services.dvt.dvt_secure_socket_proxy import DvtSecureSocketProxyService
from pymobiledevice3.services.dvt.instruments.location_simulation import LocationSimulation


class iPhoneLocationSpoofer:
    def __init__(self):
        """Initialize connection to iPhone"""
        try:
            print("🔌 Connecting to iPhone...")
            self.lockdown = create_using_usbmux()
            print(f"✅ Connected to: {self.lockdown.display_name}")
            print(f"📱 Device: {self.lockdown.product_type}")
            print(f"📍 iOS Version: {self.lockdown.product_version}")
        except Exception as e:
            print(f"❌ Error: Could not connect to iPhone")
            print(f"   Make sure your iPhone is:")
            print(f"   1. Connected via USB")
            print(f"   2. Unlocked")
            print(f"   3. Trusted this computer")
            print(f"\n   Technical error: {e}")
            sys.exit(1)

    def set_location(self, latitude, longitude):
        """Set custom GPS location"""
        try:
            print(f"\n🌍 Setting location to: {latitude}, {longitude}")

            with DvtSecureSocketProxyService(lockdown=self.lockdown) as dvt:
                location = LocationSimulation(dvt)
                location.set(latitude, longitude)

            print(f"✅ Location set successfully!")
            print(f"📍 Latitude: {latitude}")
            print(f"📍 Longitude: {longitude}")
            print(f"\n💡 Tip: Open Maps app to verify the new location")

        except Exception as e:
            error_msg = str(e)
            if "InvalidService" in error_msg or "DeveloperDiskImageMountFailed" in error_msg:
                print(f"❌ Developer Mode not enabled!")
                print(f"\n📱 To enable Developer Mode on your iPhone:")
                print(f"   1. Open Settings app")
                print(f"   2. Go to 'Privacy & Security'")
                print(f"   3. Scroll down to 'Developer Mode'")
                print(f"   4. Toggle it ON")
                print(f"   5. Restart your iPhone")
                print(f"   6. After restart, confirm enabling Developer Mode")
                print(f"\n   Then run this tool again!")
            else:
                print(f"❌ Error setting location: {e}")
            sys.exit(1)

    def reset_location(self):
        """Reset to real GPS location"""
        try:
            print("\n🔄 Resetting to real GPS location...")

            with DvtSecureSocketProxyService(lockdown=self.lockdown) as dvt:
                location = LocationSimulation(dvt)
                location.clear()

            print("✅ Location reset! Using real GPS now.")

        except Exception as e:
            print(f"❌ Error resetting location: {e}")
            sys.exit(1)


# Popular location presets
LOCATIONS = {
    "nyc": (40.7128, -74.0060, "New York City"),
    "la": (34.0522, -118.2437, "Los Angeles"),
    "london": (51.5074, -0.1278, "London"),
    "paris": (48.8566, 2.3522, "Paris"),
    "tokyo": (35.6762, 139.6503, "Tokyo"),
    "dubai": (25.2048, 55.2708, "Dubai"),
    "sydney": (-33.8688, 151.2093, "Sydney"),
    "miami": (25.7617, -80.1918, "Miami"),
    "vegas": (36.1699, -115.1398, "Las Vegas"),
    "sf": (37.7749, -122.4194, "San Francisco"),
    "chicago": (41.8781, -87.6298, "Chicago"),
    "seattle": (47.6062, -122.3321, "Seattle"),
}


def main():
    parser = argparse.ArgumentParser(
        description="🌍 iPhone Location Spoofer - Set custom GPS locations on your iPhone",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
  Set location by coordinates:
    python spoof_location.py --lat 40.7128 --lon -74.0060

  Set location using preset:
    python spoof_location.py --preset nyc

  Reset to real GPS:
    python spoof_location.py --reset

  List all presets:
    python spoof_location.py --list
        """
    )

    parser.add_argument("--lat", type=float, help="Latitude (-90 to 90)")
    parser.add_argument("--lon", type=float, help="Longitude (-180 to 180)")
    parser.add_argument("--preset", type=str, help="Use a preset location (e.g., nyc, london, tokyo)")
    parser.add_argument("--reset", action="store_true", help="Reset to real GPS location")
    parser.add_argument("--list", action="store_true", help="List all available preset locations")

    args = parser.parse_args()

    # List presets
    if args.list:
        print("\n📍 Available Location Presets:\n")
        for key, (lat, lon, name) in LOCATIONS.items():
            print(f"  {key:12} - {name:20} ({lat:8.4f}, {lon:9.4f})")
        print("\nUse with: python spoof_location.py --preset <name>")
        return

    # Initialize spoofer
    spoofer = iPhoneLocationSpoofer()

    # Reset location
    if args.reset:
        spoofer.reset_location()
        return

    # Set location by preset
    if args.preset:
        preset = args.preset.lower()
        if preset not in LOCATIONS:
            print(f"❌ Unknown preset: {preset}")
            print(f"💡 Use --list to see all available presets")
            sys.exit(1)

        lat, lon, name = LOCATIONS[preset]
        print(f"📍 Using preset: {name}")
        spoofer.set_location(lat, lon)
        return

    # Set location by coordinates
    if args.lat is not None and args.lon is not None:
        if not (-90 <= args.lat <= 90):
            print("❌ Latitude must be between -90 and 90")
            sys.exit(1)
        if not (-180 <= args.lon <= 180):
            print("❌ Longitude must be between -180 and 180")
            sys.exit(1)

        spoofer.set_location(args.lat, args.lon)
        return

    # No valid arguments
    print("❌ Please provide coordinates (--lat --lon), a preset (--preset), or --reset")
    print("💡 Use --help for more information")
    sys.exit(1)


if __name__ == "__main__":
    main()
