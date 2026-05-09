#!/usr/bin/env python3
"""
iPhone Location Spoofer GUI
A graphical interface to set custom GPS locations on your iPhone
"""

import tkinter as tk
from tkinter import ttk, messagebox, scrolledtext
import threading
from pymobiledevice3.lockdown import create_using_usbmux
from pymobiledevice3.services.dvt.dvt_secure_socket_proxy import DvtSecureSocketProxyService
from pymobiledevice3.services.dvt.instruments.location_simulation import LocationSimulation


# Popular location presets
LOCATIONS = {
    "New York City": (40.7128, -74.0060),
    "Los Angeles": (34.0522, -118.2437),
    "London": (51.5074, -0.1278),
    "Paris": (48.8566, 2.3522),
    "Tokyo": (35.6762, 139.6503),
    "Dubai": (25.2048, 55.2708),
    "Sydney": (-33.8688, 151.2093),
    "Miami": (25.7617, -80.1918),
    "Las Vegas": (36.1699, -115.1398),
    "San Francisco": (37.7749, -122.4194),
    "Chicago": (41.8781, -87.6298),
    "Seattle": (47.6062, -122.3321),
}


class iPhoneLocationSpooferGUI:
    def __init__(self, root):
        self.root = root
        self.root.title("iPhone Location Spoofer")
        self.root.geometry("600x700")
        self.root.resizable(False, False)

        # Configure style
        style = ttk.Style()
        style.theme_use('aqua' if tk.TkVersion >= 8.5 else 'default')

        self.lockdown = None
        self.device_connected = False
        self.current_location = None

        self.setup_ui()
        self.check_device_connection()

    def setup_ui(self):
        """Setup the user interface"""

        # Header
        header_frame = tk.Frame(self.root, bg="#2196F3", height=80)
        header_frame.pack(fill=tk.X)
        header_frame.pack_propagate(False)

        title_label = tk.Label(
            header_frame,
            text="🌍 iPhone Location Spoofer",
            font=("SF Pro Display", 24, "bold"),
            bg="#2196F3",
            fg="white"
        )
        title_label.pack(pady=20)

        # Main container
        main_frame = tk.Frame(self.root, padx=20, pady=20)
        main_frame.pack(fill=tk.BOTH, expand=True)

        # Device Status
        status_frame = tk.LabelFrame(main_frame, text="📱 Device Status", font=("SF Pro", 12, "bold"), padx=10, pady=10)
        status_frame.pack(fill=tk.X, pady=(0, 15))

        self.device_status_label = tk.Label(
            status_frame,
            text="Checking device...",
            font=("SF Pro", 11),
            justify=tk.LEFT
        )
        self.device_status_label.pack(anchor=tk.W)

        # Preset Locations
        preset_frame = tk.LabelFrame(main_frame, text="📍 Preset Locations", font=("SF Pro", 12, "bold"), padx=10, pady=10)
        preset_frame.pack(fill=tk.BOTH, expand=True, pady=(0, 15))

        # Create grid of preset buttons
        locations_grid = tk.Frame(preset_frame)
        locations_grid.pack(fill=tk.BOTH, expand=True)

        row, col = 0, 0
        for city, coords in LOCATIONS.items():
            btn = tk.Button(
                locations_grid,
                text=city,
                font=("SF Pro", 10),
                bg="#4CAF50",
                fg="white",
                activebackground="#45a049",
                cursor="hand2",
                command=lambda c=city, co=coords: self.set_preset_location(c, co),
                relief=tk.FLAT,
                padx=10,
                pady=8
            )
            btn.grid(row=row, column=col, padx=5, pady=5, sticky="ew")
            locations_grid.columnconfigure(col, weight=1)

            col += 1
            if col > 1:  # 2 columns
                col = 0
                row += 1

        # Custom Location
        custom_frame = tk.LabelFrame(main_frame, text="🎯 Custom Location", font=("SF Pro", 12, "bold"), padx=10, pady=10)
        custom_frame.pack(fill=tk.X, pady=(0, 15))

        coords_frame = tk.Frame(custom_frame)
        coords_frame.pack(fill=tk.X)

        tk.Label(coords_frame, text="Latitude:", font=("SF Pro", 10)).grid(row=0, column=0, sticky=tk.W, pady=5)
        self.lat_entry = tk.Entry(coords_frame, font=("SF Pro", 10), width=15)
        self.lat_entry.grid(row=0, column=1, padx=5, pady=5)
        self.lat_entry.insert(0, "40.7128")

        tk.Label(coords_frame, text="Longitude:", font=("SF Pro", 10)).grid(row=0, column=2, sticky=tk.W, padx=(15, 0), pady=5)
        self.lon_entry = tk.Entry(coords_frame, font=("SF Pro", 10), width=15)
        self.lon_entry.grid(row=0, column=3, padx=5, pady=5)
        self.lon_entry.insert(0, "-74.0060")

        set_custom_btn = tk.Button(
            custom_frame,
            text="Set Custom Location",
            font=("SF Pro", 11, "bold"),
            bg="#2196F3",
            fg="white",
            activebackground="#1976D2",
            cursor="hand2",
            command=self.set_custom_location,
            relief=tk.FLAT,
            padx=20,
            pady=10
        )
        set_custom_btn.pack(pady=(10, 0))

        # Control Buttons
        control_frame = tk.Frame(main_frame)
        control_frame.pack(fill=tk.X, pady=(0, 15))

        reset_btn = tk.Button(
            control_frame,
            text="🔄 Reset to Real GPS",
            font=("SF Pro", 11, "bold"),
            bg="#FF9800",
            fg="white",
            activebackground="#F57C00",
            cursor="hand2",
            command=self.reset_location,
            relief=tk.FLAT,
            padx=20,
            pady=10
        )
        reset_btn.pack(side=tk.LEFT, expand=True, fill=tk.X, padx=(0, 5))

        refresh_btn = tk.Button(
            control_frame,
            text="🔌 Refresh Device",
            font=("SF Pro", 11, "bold"),
            bg="#9C27B0",
            fg="white",
            activebackground="#7B1FA2",
            cursor="hand2",
            command=self.check_device_connection,
            relief=tk.FLAT,
            padx=20,
            pady=10
        )
        refresh_btn.pack(side=tk.RIGHT, expand=True, fill=tk.X, padx=(5, 0))

        # Status Log
        log_frame = tk.LabelFrame(main_frame, text="📋 Status Log", font=("SF Pro", 12, "bold"), padx=10, pady=10)
        log_frame.pack(fill=tk.BOTH, expand=True)

        self.log_text = scrolledtext.ScrolledText(
            log_frame,
            font=("Monaco", 9),
            height=8,
            state=tk.DISABLED,
            bg="#f5f5f5"
        )
        self.log_text.pack(fill=tk.BOTH, expand=True)

    def log_message(self, message, tag="info"):
        """Add message to status log"""
        self.log_text.config(state=tk.NORMAL)
        self.log_text.insert(tk.END, message + "\n")
        self.log_text.see(tk.END)
        self.log_text.config(state=tk.DISABLED)

    def check_device_connection(self):
        """Check if iPhone is connected"""
        self.log_message("🔌 Checking iPhone connection...")

        def connect():
            try:
                self.lockdown = create_using_usbmux()
                self.device_connected = True

                device_info = (
                    f"✅ Connected: {self.lockdown.display_name}\n"
                    f"   Model: {self.lockdown.product_type}\n"
                    f"   iOS: {self.lockdown.product_version}"
                )

                self.root.after(0, lambda: self.device_status_label.config(text=device_info, fg="green"))
                self.root.after(0, lambda: self.log_message(f"✅ Connected to {self.lockdown.display_name}"))

            except Exception as e:
                self.device_connected = False
                error_msg = "❌ Not Connected\nPlease connect your iPhone via USB"

                self.root.after(0, lambda: self.device_status_label.config(text=error_msg, fg="red"))
                self.root.after(0, lambda: self.log_message(f"❌ Connection failed: {str(e)}"))

        threading.Thread(target=connect, daemon=True).start()

    def set_preset_location(self, city, coords):
        """Set location using preset"""
        if not self.device_connected:
            messagebox.showerror("Error", "iPhone not connected!\nPlease connect your iPhone and click 'Refresh Device'")
            return

        lat, lon = coords
        self.log_message(f"📍 Setting location to {city}...")

        def set_loc():
            try:
                with DvtSecureSocketProxyService(lockdown=self.lockdown) as dvt:
                    location = LocationSimulation(dvt)
                    location.set(lat, lon)

                self.current_location = (lat, lon, city)
                self.root.after(0, lambda: self.log_message(f"✅ Location set to {city} ({lat}, {lon})"))
                self.root.after(0, lambda: messagebox.showinfo("Success", f"Location set to {city}!\n\nOpen Maps to verify."))

            except Exception as e:
                error_str = str(e)
                if "InvalidService" in error_str:
                    self.root.after(0, lambda: messagebox.showerror(
                        "Developer Mode Required",
                        "Please enable Developer Mode on your iPhone:\n\n"
                        "1. Settings → Privacy & Security\n"
                        "2. Developer Mode → ON\n"
                        "3. Restart iPhone\n"
                        "4. Confirm after restart"
                    ))
                    self.root.after(0, lambda: self.log_message("❌ Developer Mode not enabled"))
                else:
                    self.root.after(0, lambda: messagebox.showerror("Error", f"Failed to set location:\n{error_str}"))
                    self.root.after(0, lambda: self.log_message(f"❌ Error: {error_str}"))

        threading.Thread(target=set_loc, daemon=True).start()

    def set_custom_location(self):
        """Set custom location from coordinates"""
        if not self.device_connected:
            messagebox.showerror("Error", "iPhone not connected!\nPlease connect your iPhone and click 'Refresh Device'")
            return

        try:
            lat = float(self.lat_entry.get())
            lon = float(self.lon_entry.get())

            if not (-90 <= lat <= 90):
                messagebox.showerror("Invalid Input", "Latitude must be between -90 and 90")
                return
            if not (-180 <= lon <= 180):
                messagebox.showerror("Invalid Input", "Longitude must be between -180 and 180")
                return

            self.log_message(f"📍 Setting custom location ({lat}, {lon})...")

            def set_loc():
                try:
                    with DvtSecureSocketProxyService(lockdown=self.lockdown) as dvt:
                        location = LocationSimulation(dvt)
                        location.set(lat, lon)

                    self.current_location = (lat, lon, "Custom")
                    self.root.after(0, lambda: self.log_message(f"✅ Location set to ({lat}, {lon})"))
                    self.root.after(0, lambda: messagebox.showinfo("Success", f"Location set!\n\nLat: {lat}\nLon: {lon}\n\nOpen Maps to verify."))

                except Exception as e:
                    error_str = str(e)
                    if "InvalidService" in error_str:
                        self.root.after(0, lambda: messagebox.showerror(
                            "Developer Mode Required",
                            "Please enable Developer Mode on your iPhone:\n\n"
                            "1. Settings → Privacy & Security\n"
                            "2. Developer Mode → ON\n"
                            "3. Restart iPhone\n"
                            "4. Confirm after restart"
                        ))
                        self.root.after(0, lambda: self.log_message("❌ Developer Mode not enabled"))
                    else:
                        self.root.after(0, lambda: messagebox.showerror("Error", f"Failed to set location:\n{error_str}"))
                        self.root.after(0, lambda: self.log_message(f"❌ Error: {error_str}"))

            threading.Thread(target=set_loc, daemon=True).start()

        except ValueError:
            messagebox.showerror("Invalid Input", "Please enter valid numbers for latitude and longitude")

    def reset_location(self):
        """Reset to real GPS location"""
        if not self.device_connected:
            messagebox.showerror("Error", "iPhone not connected!\nPlease connect your iPhone and click 'Refresh Device'")
            return

        self.log_message("🔄 Resetting to real GPS...")

        def reset():
            try:
                with DvtSecureSocketProxyService(lockdown=self.lockdown) as dvt:
                    location = LocationSimulation(dvt)
                    location.clear()

                self.current_location = None
                self.root.after(0, lambda: self.log_message("✅ Location reset to real GPS"))
                self.root.after(0, lambda: messagebox.showinfo("Success", "Location reset!\n\nUsing real GPS now."))

            except Exception as e:
                error_str = str(e)
                self.root.after(0, lambda: messagebox.showerror("Error", f"Failed to reset location:\n{error_str}"))
                self.root.after(0, lambda: self.log_message(f"❌ Error: {error_str}"))

        threading.Thread(target=reset, daemon=True).start()


def main():
    root = tk.Tk()
    app = iPhoneLocationSpooferGUI(root)
    root.mainloop()


if __name__ == "__main__":
    main()
