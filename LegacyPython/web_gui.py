#!/usr/bin/env python3
"""
iPhone Location Spoofer Web GUI
A web-based interface to set custom GPS locations on your iPhone
"""

from fastapi import FastAPI, HTTPException, Security
from fastapi.responses import HTMLResponse, JSONResponse
from fastapi.staticfiles import StaticFiles
from fastapi.security.api_key import APIKeyHeader
from pydantic import BaseModel
import uvicorn
import secrets
import os
from pymobiledevice3.lockdown import create_using_usbmux, LockdownClient
from pymobiledevice3.usbmux import list_devices
from pymobiledevice3.services.dvt.dvt_secure_socket_proxy import DvtSecureSocketProxyService
from pymobiledevice3.services.dvt.instruments.location_simulation import LocationSimulation
from typing import Optional
import threading
import re
from urllib.parse import unquote
import openlocationcode as olc

app = FastAPI(title="iPhone Location Spoofer")

# Simple API token auth — set GUI_TOKEN env var, or a random one is printed on startup
_GUI_TOKEN = os.environ.get("GUI_TOKEN") or secrets.token_urlsafe(16)
_api_key_header = APIKeyHeader(name="X-GUI-Token", auto_error=False)

async def require_token(api_key: str = Security(_api_key_header)):
    if api_key != _GUI_TOKEN:
        raise HTTPException(status_code=401, detail="Invalid or missing X-GUI-Token header")

# Global lockdown connection
lockdown_client: Optional[any] = None
device_info = {}
selected_udid: Optional[str] = None

# Popular location presets
LOCATIONS = {
    "New York City": {"lat": 40.7128, "lon": -74.0060},
    "Los Angeles": {"lat": 34.0522, "lon": -118.2437},
    "London": {"lat": 51.5074, "lon": -0.1278},
    "Paris": {"lat": 48.8566, "lon": 2.3522},
    "Tokyo": {"lat": 35.6762, "lon": 139.6503},
    "Dubai": {"lat": 25.2048, "lon": 55.2708},
    "Sydney": {"lat": -33.8688, "lon": 151.2093},
    "Miami": {"lat": 25.7617, "lon": -80.1918},
    "Las Vegas": {"lat": 36.1699, "lon": -115.1398},
    "San Francisco": {"lat": 37.7749, "lon": -122.4194},
    "Chicago": {"lat": 41.8781, "lon": -87.6298},
    "Seattle": {"lat": 47.6062, "lon": -122.3321},
}


@app.get("/", response_class=HTMLResponse)
async def home():
    """Serve the main HTML page"""
    return """
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>iPhone Location Spoofer</title>
    <style>
        * {
            margin: 0;
            padding: 0;
            box-sizing: border-box;
        }

        body {
            font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', 'Roboto', sans-serif;
            background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
            min-height: 100vh;
            padding: 20px;
        }

        .container {
            max-width: 900px;
            margin: 0 auto;
            background: white;
            border-radius: 20px;
            box-shadow: 0 20px 60px rgba(0,0,0,0.3);
            overflow: hidden;
        }

        .header {
            background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
            color: white;
            padding: 30px;
            text-align: center;
        }

        .header h1 {
            font-size: 2.5em;
            margin-bottom: 10px;
        }

        .header p {
            opacity: 0.9;
            font-size: 1.1em;
        }

        .content {
            padding: 30px;
        }

        .device-status {
            background: #f8f9fa;
            border-radius: 10px;
            padding: 20px;
            margin-bottom: 30px;
            border-left: 4px solid #667eea;
        }

        .device-status h2 {
            font-size: 1.3em;
            margin-bottom: 10px;
            color: #333;
        }

        .device-info {
            font-size: 1em;
            color: #666;
            line-height: 1.6;
        }

        .device-info.connected {
            color: #28a745;
        }

        .device-info.error {
            color: #dc3545;
        }

        .section {
            margin-bottom: 30px;
        }

        .section h2 {
            font-size: 1.4em;
            margin-bottom: 15px;
            color: #333;
        }

        .presets-grid {
            display: grid;
            grid-template-columns: repeat(auto-fill, minmax(180px, 1fr));
            gap: 15px;
            margin-bottom: 20px;
        }

        .preset-btn {
            background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
            color: white;
            border: none;
            padding: 15px 20px;
            border-radius: 10px;
            font-size: 1em;
            cursor: pointer;
            transition: transform 0.2s, box-shadow 0.2s;
            font-weight: 600;
        }

        .preset-btn:hover {
            transform: translateY(-2px);
            box-shadow: 0 5px 15px rgba(102, 126, 234, 0.4);
        }

        .preset-btn:active {
            transform: translateY(0);
        }

        .custom-location {
            background: #f8f9fa;
            padding: 20px;
            border-radius: 10px;
        }

        .input-group {
            display: grid;
            grid-template-columns: 1fr 1fr;
            gap: 15px;
            margin-bottom: 15px;
        }

        .input-field {
            display: flex;
            flex-direction: column;
        }

        .input-field label {
            margin-bottom: 5px;
            font-weight: 600;
            color: #555;
        }

        .input-field input {
            padding: 12px;
            border: 2px solid #ddd;
            border-radius: 8px;
            font-size: 1em;
            transition: border-color 0.3s;
        }

        .input-field input:focus {
            outline: none;
            border-color: #667eea;
        }

        .btn {
            padding: 15px 30px;
            border: none;
            border-radius: 10px;
            font-size: 1em;
            font-weight: 600;
            cursor: pointer;
            transition: all 0.3s;
            display: inline-block;
            margin-right: 10px;
        }

        .btn-primary {
            background: #667eea;
            color: white;
        }

        .btn-primary:hover {
            background: #5568d3;
            transform: translateY(-2px);
        }

        .btn-warning {
            background: #ffc107;
            color: #333;
        }

        .btn-warning:hover {
            background: #e0a800;
            transform: translateY(-2px);
        }

        .btn-info {
            background: #17a2b8;
            color: white;
        }

        .btn-info:hover {
            background: #138496;
            transform: translateY(-2px);
        }

        .controls {
            display: flex;
            gap: 15px;
            margin-top: 30px;
        }

        .log {
            background: #1e1e1e;
            color: #d4d4d4;
            padding: 20px;
            border-radius: 10px;
            font-family: 'Monaco', 'Menlo', 'Courier New', monospace;
            font-size: 0.9em;
            max-height: 300px;
            overflow-y: auto;
            line-height: 1.6;
        }

        .log-entry {
            margin-bottom: 5px;
        }

        .log-success { color: #4CAF50; }
        .log-error { color: #f44336; }
        .log-info { color: #2196F3; }
        .log-warning { color: #ff9800; }

        @media (max-width: 768px) {
            .presets-grid {
                grid-template-columns: repeat(auto-fill, minmax(140px, 1fr));
            }

            .input-group {
                grid-template-columns: 1fr;
            }

            .controls {
                flex-direction: column;
            }

            .btn {
                width: 100%;
                margin-right: 0;
                margin-bottom: 10px;
            }
        }

        .spinner {
            display: inline-block;
            width: 14px;
            height: 14px;
            border: 2px solid rgba(255,255,255,.3);
            border-radius: 50%;
            border-top-color: #fff;
            animation: spin 0.6s linear infinite;
        }

        @keyframes spin {
            to { transform: rotate(360deg); }
        }
    </style>
</head>
<body>
    <div class="container">
        <div class="header">
            <h1>🌍 iPhone Location Spoofer</h1>
            <p>Set custom GPS locations on your iPhone</p>
        </div>

        <div class="content">
            <div class="device-status">
                <h2>📱 Device Status</h2>
                <div id="deviceInfo" class="device-info">Checking connection...</div>
                <div id="deviceSelector" style="margin-top: 15px; display: none;">
                    <label style="font-weight: 600; display: block; margin-bottom: 5px;">Select Device:</label>
                    <select id="deviceSelect" style="width: 100%; padding: 10px; border: 2px solid #ddd; border-radius: 8px; font-size: 1em;">
                        <option value="">Loading devices...</option>
                    </select>
                </div>
            </div>

            <div class="section">
                <h2>📍 Preset Locations</h2>
                <div class="presets-grid" id="presetsGrid"></div>
            </div>

            <div class="section">
                <h2>🔗 Paste from Google Maps</h2>
                <div class="custom-location">
                    <div class="input-field">
                        <label>Paste Google Maps URL, Plus Code, or Address</label>
                        <input type="text" id="smartInput" placeholder="e.g., XR2M+95 Philadelphia or https://maps.google.com/..." style="width: 100%; padding: 12px; border: 2px solid #ddd; border-radius: 8px; font-size: 1em;">
                    </div>
                    <button class="btn btn-primary" onclick="parseAndSetLocation()" style="margin-top: 10px;">📍 Set Location from Paste</button>
                    <p style="margin-top: 10px; font-size: 0.9em; color: #666;">
                        💡 Supports: Google Maps URLs, Plus Codes (XR2M+95), or coordinates (39.9509, -75.1671)
                    </p>
                </div>
            </div>

            <div class="section">
                <h2>🎯 Custom Coordinates</h2>
                <div class="custom-location">
                    <div class="input-group">
                        <div class="input-field">
                            <label>Latitude (-90 to 90)</label>
                            <input type="number" id="latitude" value="40.7128" step="0.0001" min="-90" max="90">
                        </div>
                        <div class="input-field">
                            <label>Longitude (-180 to 180)</label>
                            <input type="number" id="longitude" value="-74.0060" step="0.0001" min="-180" max="180">
                        </div>
                    </div>
                    <button class="btn btn-primary" onclick="setCustomLocation()">Set Custom Location</button>
                </div>
            </div>

            <div class="controls">
                <button class="btn btn-warning" onclick="resetLocation()">🔄 Reset to Real GPS</button>
                <button class="btn btn-info" onclick="refreshDevice()">🔌 Refresh Device</button>
            </div>

            <div class="section">
                <h2>📋 Status Log</h2>
                <div class="log" id="logContainer"></div>
            </div>
        </div>
    </div>

    <script>
        const API_BASE = '';

        // Initialize
        document.addEventListener('DOMContentLoaded', () => {
            loadPresets();
            refreshDevice();
        });

        // Load preset buttons
        async function loadPresets() {
            try {
                const response = await fetch(`${API_BASE}/api/presets`);
                const presets = await response.json();

                const grid = document.getElementById('presetsGrid');
                grid.innerHTML = '';

                for (const [name, coords] of Object.entries(presets)) {
                    const btn = document.createElement('button');
                    btn.className = 'preset-btn';
                    btn.textContent = name;
                    btn.onclick = () => setPresetLocation(name);
                    grid.appendChild(btn);
                }
            } catch (error) {
                log('Failed to load presets', 'error');
            }
        }

        // Load available devices
        async function loadDevices() {
            try {
                const response = await fetch(`${API_BASE}/api/devices`);
                const data = await response.json();

                if (data.success && data.devices && data.devices.length > 0) {
                    const selector = document.getElementById('deviceSelector');
                    const select = document.getElementById('deviceSelect');

                    select.innerHTML = '';

                    data.devices.forEach(device => {
                        const option = document.createElement('option');
                        option.value = device.udid;
                        option.textContent = `${device.name} (${device.model}) - ${device.connection}`;
                        select.appendChild(option);
                    });

                    // Show selector if multiple devices
                    if (data.devices.length > 1) {
                        selector.style.display = 'block';
                        log(`Found ${data.devices.length} devices. Select the one you want to use.`, 'info');

                        // Add change event
                        select.onchange = async () => {
                            const udid = select.value;
                            if (udid) {
                                await selectDevice(udid);
                            }
                        };
                    } else {
                        selector.style.display = 'none';
                        // Auto-select the only device
                        await selectDevice(data.devices[0].udid);
                    }
                } else {
                    log('No devices found', 'error');
                }
            } catch (error) {
                log(`Error loading devices: ${error.message}`, 'error');
            }
        }

        // Select a specific device
        async function selectDevice(udid) {
            log(`Selecting device: ${udid.substring(0, 8)}...`, 'info');

            try {
                const response = await fetch(`${API_BASE}/api/device/select?udid=${encodeURIComponent(udid)}`, {
                    method: 'POST'
                });

                const data = await response.json();

                if (data.success) {
                    const deviceInfo = document.getElementById('deviceInfo');
                    const device = data.device;

                    deviceInfo.className = 'device-info connected';
                    deviceInfo.innerHTML = `
                        ✅ Connected: ${device.name}<br>
                        📱 Model: ${device.model}<br>
                        📍 iOS: ${device.ios_version}<br>
                        🔗 UDID: ${device.udid.substring(0, 16)}...
                    `;
                    log(`✅ Selected ${device.name}`, 'success');
                } else {
                    throw new Error('Failed to select device');
                }
            } catch (error) {
                log(`❌ Error selecting device: ${error.message}`, 'error');
            }
        }

        // Check device connection
        async function refreshDevice() {
            log('🔌 Checking device connection...', 'info');

            try {
                await loadDevices();

                const response = await fetch(`${API_BASE}/api/device`);
                const data = await response.json();

                const deviceInfo = document.getElementById('deviceInfo');

                if (data.connected) {
                    deviceInfo.className = 'device-info connected';
                    deviceInfo.innerHTML = `
                        ✅ Connected: ${data.name}<br>
                        📱 Model: ${data.model}<br>
                        📍 iOS: ${data.ios_version}
                    `;
                    log(`✅ Connected to ${data.name}`, 'success');
                } else {
                    deviceInfo.className = 'device-info error';
                    deviceInfo.textContent = '❌ iPhone not connected. Please connect via USB.';
                    log('❌ Device not connected', 'error');
                }
            } catch (error) {
                const deviceInfo = document.getElementById('deviceInfo');
                deviceInfo.className = 'device-info error';
                deviceInfo.textContent = '❌ Error checking device';
                log(`❌ Error: ${error.message}`, 'error');
            }
        }

        // Set preset location
        async function setPresetLocation(name) {
            log(`📍 Setting location to ${name}...`, 'info');

            try {
                const response = await fetch(`${API_BASE}/api/location/preset/${encodeURIComponent(name)}`, {
                    method: 'POST'
                });

                const data = await response.json();

                if (response.ok) {
                    log(`✅ ${data.message}`, 'success');
                    alert(`Location set to ${name}!\\n\\nOpen Maps to verify.`);
                } else {
                    throw new Error(data.detail || 'Unknown error');
                }
            } catch (error) {
                log(`❌ Error: ${error.message}`, 'error');

                if (error.message.includes('Developer Mode')) {
                    alert('Developer Mode Required!\\n\\n1. Settings → Privacy & Security\\n2. Developer Mode → ON\\n3. Restart iPhone\\n4. Confirm after restart');
                } else {
                    alert(`Error: ${error.message}`);
                }
            }
        }

        // Parse and set location from smart input
        async function parseAndSetLocation() {
            const input = document.getElementById('smartInput').value.trim();

            if (!input) {
                alert('Please paste a Google Maps URL, Plus Code, or coordinates');
                return;
            }

            log(`🔍 Parsing location from: ${input.substring(0, 50)}...`, 'info');

            try {
                // First, parse the input
                const parseResponse = await fetch(`${API_BASE}/api/location/parse?input_text=${encodeURIComponent(input)}`, {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' }
                });

                if (!parseResponse.ok) {
                    const error = await parseResponse.json();
                    const errorMsg = error.detail || error.message || 'Could not parse location';
                    throw new Error(errorMsg);
                }

                const parsed = await parseResponse.json();
                const { latitude, longitude, source } = parsed;

                log(`✅ Parsed from ${source}: (${latitude}, ${longitude})`, 'success');

                // Update the custom coordinate fields
                document.getElementById('latitude').value = latitude;
                document.getElementById('longitude').value = longitude;

                // Now set the location
                const setResponse = await fetch(`${API_BASE}/api/location/custom?latitude=${latitude}&longitude=${longitude}`, {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' }
                });

                if (!setResponse.ok) {
                    const error = await setResponse.json();
                    const errorMsg = error.detail || error.message || 'Failed to set location';
                    throw new Error(errorMsg);
                }

                const data = await setResponse.json();
                log(`✅ ${data.message}`, 'success');
                alert(`Location set from ${source}!\\n\\nLat: ${latitude}\\nLon: ${longitude}\\n\\nOpen Maps to verify.`);

            } catch (error) {
                const errorMsg = error.message || String(error);
                log(`❌ Error: ${errorMsg}`, 'error');

                if (errorMsg.includes('Developer Mode')) {
                    alert('Developer Mode Required!\\n\\n1. Settings → Privacy & Security\\n2. Developer Mode → ON\\n3. Restart iPhone\\n4. Confirm after restart');
                } else {
                    alert(`Error: ${errorMsg}`);
                }
            }
        }

        // Set custom location
        async function setCustomLocation() {
            const lat = parseFloat(document.getElementById('latitude').value);
            const lon = parseFloat(document.getElementById('longitude').value);

            if (isNaN(lat) || isNaN(lon)) {
                alert('Please enter valid numbers');
                return;
            }

            if (lat < -90 || lat > 90) {
                alert('Latitude must be between -90 and 90');
                return;
            }

            if (lon < -180 || lon > 180) {
                alert('Longitude must be between -180 and 180');
                return;
            }

            log(`📍 Setting custom location (${lat}, ${lon})...`, 'info');

            try {
                const response = await fetch(`${API_BASE}/api/location/custom`, {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({ latitude: lat, longitude: lon })
                });

                const data = await response.json();

                if (response.ok) {
                    log(`✅ ${data.message}`, 'success');
                    alert(`Location set!\\n\\nLat: ${lat}\\nLon: ${lon}\\n\\nOpen Maps to verify.`);
                } else {
                    throw new Error(data.detail || 'Unknown error');
                }
            } catch (error) {
                log(`❌ Error: ${error.message}`, 'error');

                if (error.message.includes('Developer Mode')) {
                    alert('Developer Mode Required!\\n\\n1. Settings → Privacy & Security\\n2. Developer Mode → ON\\n3. Restart iPhone\\n4. Confirm after restart');
                } else {
                    alert(`Error: ${error.message}`);
                }
            }
        }

        // Reset location
        async function resetLocation() {
            log('🔄 Resetting to real GPS...', 'info');

            try {
                const response = await fetch(`${API_BASE}/api/location/reset`, {
                    method: 'POST'
                });

                const data = await response.json();

                if (response.ok) {
                    log(`✅ ${data.message}`, 'success');
                    alert('Location reset!\\n\\nUsing real GPS now.');
                } else {
                    throw new Error(data.detail || 'Unknown error');
                }
            } catch (error) {
                log(`❌ Error: ${error.message}`, 'error');
                alert(`Error: ${error.message}`);
            }
        }

        // Log message
        function log(message, type = 'info') {
            const logContainer = document.getElementById('logContainer');
            const entry = document.createElement('div');
            entry.className = `log-entry log-${type}`;

            const timestamp = new Date().toLocaleTimeString();
            entry.textContent = `[${timestamp}] ${message}`;

            logContainer.appendChild(entry);
            logContainer.scrollTop = logContainer.scrollHeight;
        }
    </script>
</body>
</html>
    """


@app.get("/api/presets", dependencies=[Security(require_token)])
async def get_presets():
    """Get available location presets"""
    return LOCATIONS


@app.get("/api/devices", dependencies=[Security(require_token)])
async def list_available_devices():
    """List all connected devices"""
    try:
        devices = list_devices()
        device_list = []

        for device in devices:
            try:
                # Prefer USB connections (ConnectionType.USB)
                is_usb = not device.is_network
                lockdown = LockdownClient(device.serial, device.connection_type)

                device_list.append({
                    "udid": lockdown.udid,
                    "name": lockdown.display_name,
                    "model": lockdown.product_type,
                    "ios_version": lockdown.product_version,
                    "connection": "USB" if is_usb else "Network",
                    "is_usb": is_usb
                })
            except Exception as e:
                print(f"Error getting info for device: {e}")
                continue

        # Sort by USB first, then by name
        device_list.sort(key=lambda x: (not x["is_usb"], x["name"]))

        return {
            "success": True,
            "devices": device_list,
            "count": len(device_list)
        }
    except Exception as e:
        return {
            "success": False,
            "error": str(e),
            "devices": [],
            "count": 0
        }


@app.post("/api/device/select", dependencies=[Security(require_token)])
async def select_device(udid: str):
    """Select a specific device by UDID"""
    global lockdown_client, device_info, selected_udid

    try:
        devices = list_devices()
        target_device = None

        for device in devices:
            try:
                lockdown = LockdownClient(device.serial, device.connection_type)
                if lockdown.udid == udid:
                    target_device = lockdown
                    selected_udid = udid
                    break
            except:
                continue

        if not target_device:
            raise HTTPException(status_code=404, detail=f"Device with UDID {udid} not found")

        lockdown_client = target_device
        device_info = {
            "connected": True,
            "name": lockdown_client.display_name,
            "model": lockdown_client.product_type,
            "ios_version": lockdown_client.product_version,
            "udid": lockdown_client.udid
        }

        print(f"Selected device: {device_info['name']} ({device_info['udid']})")

        return {
            "success": True,
            "device": device_info
        }
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.get("/api/device", dependencies=[Security(require_token)])
async def get_device_info():
    """Get connected device information"""
    global lockdown_client, device_info, selected_udid

    try:
        # If no device selected, try to connect to first USB device
        if not lockdown_client:
            devices = list_devices()
            # Prefer USB connections
            usb_devices = [d for d in devices if not d.is_network]
            if usb_devices:
                device = usb_devices[0]
            elif devices:
                device = devices[0]
            else:
                raise Exception("No devices found")

            lockdown_client = LockdownClient(device.serial, device.connection_type)
            selected_udid = lockdown_client.udid

        device_info = {
            "connected": True,
            "name": lockdown_client.display_name,
            "model": lockdown_client.product_type,
            "ios_version": lockdown_client.product_version,
            "udid": lockdown_client.udid
        }
        return device_info
    except Exception as e:
        return {
            "connected": False,
            "error": str(e)
        }


@app.post("/api/location/preset/{preset_name}", dependencies=[Security(require_token)])
async def set_preset_location(preset_name: str):
    """Set location using a preset"""
    global lockdown_client

    if preset_name not in LOCATIONS:
        raise HTTPException(status_code=404, detail=f"Preset '{preset_name}' not found")

    if not lockdown_client:
        raise HTTPException(status_code=400, detail="iPhone not connected")

    coords = LOCATIONS[preset_name]
    lat, lon = coords["lat"], coords["lon"]

    try:
        with DvtSecureSocketProxyService(lockdown=lockdown_client) as dvt:
            location = LocationSimulation(dvt)
            location.set(lat, lon)

        return {
            "success": True,
            "message": f"Location set to {preset_name} ({lat}, {lon})",
            "latitude": lat,
            "longitude": lon
        }
    except Exception as e:
        error_msg = str(e)
        if "InvalidService" in error_msg:
            raise HTTPException(
                status_code=400,
                detail="Developer Mode not enabled. Please enable it in Settings → Privacy & Security → Developer Mode"
            )
        raise HTTPException(status_code=500, detail=str(e))


class CustomLocationRequest(BaseModel):
    latitude: float
    longitude: float

@app.post("/api/location/custom", dependencies=[Security(require_token)])
async def set_custom_location(latitude: float = None, longitude: float = None, request: CustomLocationRequest = None):
    """Set custom location"""
    global lockdown_client

    # Accept either query params or body
    if request and hasattr(request, 'latitude') and hasattr(request, 'longitude'):
        latitude = request.latitude
        longitude = request.longitude

    if latitude is None or longitude is None:
        print(f"ERROR: Missing coordinates - lat={latitude}, lon={longitude}, request={request}")
        raise HTTPException(status_code=400, detail="Latitude and longitude are required")

    if not lockdown_client:
        print("ERROR: No lockdown client - reconnecting...")
        try:
            lockdown_client = create_using_usbmux()
            print(f"Reconnected to {lockdown_client.display_name}")
        except Exception as e:
            print(f"ERROR: Could not reconnect: {e}")
            raise HTTPException(status_code=400, detail="iPhone not connected. Click 'Refresh Device' button.")

    if not (-90 <= latitude <= 90):
        raise HTTPException(status_code=400, detail="Latitude must be between -90 and 90")

    if not (-180 <= longitude <= 180):
        raise HTTPException(status_code=400, detail="Longitude must be between -180 and 180")

    try:
        print(f"Setting location to: {latitude}, {longitude}")
        with DvtSecureSocketProxyService(lockdown=lockdown_client) as dvt:
            location = LocationSimulation(dvt)
            location.set(latitude, longitude)

        print(f"SUCCESS: Location set to {latitude}, {longitude}")
        return {
            "success": True,
            "message": f"Location set to ({latitude}, {longitude})",
            "latitude": latitude,
            "longitude": longitude
        }
    except Exception as e:
        error_msg = str(e)
        print(f"ERROR: {error_msg}")
        if "InvalidService" in error_msg:
            raise HTTPException(
                status_code=400,
                detail="Developer Mode not enabled. Please enable it in Settings → Privacy & Security → Developer Mode"
            )
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/api/location/reset", dependencies=[Security(require_token)])
async def reset_location():
    """Reset to real GPS location"""
    global lockdown_client

    if not lockdown_client:
        raise HTTPException(status_code=400, detail="iPhone not connected")

    try:
        with DvtSecureSocketProxyService(lockdown=lockdown_client) as dvt:
            location = LocationSimulation(dvt)
            location.clear()

        return {
            "success": True,
            "message": "Location reset to real GPS"
        }
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


class ParseRequest(BaseModel):
    input_text: str

@app.post("/api/location/parse", dependencies=[Security(require_token)])
async def parse_location(input_text: str = None, request: ParseRequest = None):
    """Parse various location formats (URLs, Plus Codes, coordinates)"""

    if request and hasattr(request, 'input_text'):
        input_text = request.input_text

    if not input_text:
        raise HTTPException(status_code=400, detail="No input text provided")

    input_text = input_text.strip()

    # Try to parse as Google Maps URL
    # Example: https://www.google.com/maps/place/.../@39.9510317,-75.16744,20.43z/...
    # Or: https://www.google.com/maps/...?q=40.7128,-74.0060
    # Or contains !3d and !4d markers
    url_patterns = [
        r'@(-?\d+\.\d+),(-?\d+\.\d+)',  # @lat,lon format
        r'!3d(-?\d+\.\d+)!4d(-?\d+\.\d+)',  # !3d!4d format
        r'q=(-?\d+\.\d+),(-?\d+\.\d+)',  # q=lat,lon format
        r'/(-?\d+\.\d+),(-?\d+\.\d+)',  # /lat,lon format
    ]

    for pattern in url_patterns:
        match = re.search(pattern, input_text)
        if match:
            lat, lon = float(match.group(1)), float(match.group(2))
            if -90 <= lat <= 90 and -180 <= lon <= 180:
                return {
                    "success": True,
                    "latitude": lat,
                    "longitude": lon,
                    "source": "Google Maps URL"
                }

    # Try to parse as Plus Code
    # Example: XR2M+95 Philadelphia, Pennsylvania or just XR2M+95
    plus_code_match = re.search(r'([23456789CFGHJMPQRVWX]{4,8}\+[23456789CFGHJMPQRVWX]{2,3})', input_text.upper())
    if plus_code_match:
        plus_code = plus_code_match.group(1)
        try:
            # If it's a short code, we need a reference location
            # For now, try to decode as full code or with a default reference
            if olc.isShort(plus_code):
                # Try to find a location name in the input
                # Default to Philadelphia for this example, but in production you'd geocode
                # For short codes, we need the full code. Let's try common US reference point
                reference_lat, reference_lon = 39.95, -75.16  # Philadelphia area
                full_code = olc.recoverNearest(plus_code, reference_lat, reference_lon)
                coords = olc.decode(full_code)
            else:
                coords = olc.decode(plus_code)

            lat = coords.latitudeCenter
            lon = coords.longitudeCenter

            return {
                "success": True,
                "latitude": lat,
                "longitude": lon,
                "source": f"Plus Code ({plus_code})"
            }
        except Exception as e:
            pass  # Fall through to next parser

    # Try to parse as direct coordinates
    # Example: "40.7128, -74.0060" or "40.7128,-74.0060" or "40.7128 -74.0060"
    coord_match = re.search(r'(-?\d+\.\d+)[,\s]+(-?\d+\.\d+)', input_text)
    if coord_match:
        lat, lon = float(coord_match.group(1)), float(coord_match.group(2))
        if -90 <= lat <= 90 and -180 <= lon <= 180:
            return {
                "success": True,
                "latitude": lat,
                "longitude": lon,
                "source": "Coordinates"
            }

    raise HTTPException(
        status_code=400,
        detail="Could not parse location. Try: Google Maps URL, Plus Code, or coordinates (lat, lon)"
    )


if __name__ == "__main__":
    print("iPhone Location Spoofer Web GUI")
    print("=" * 50)
    print("Starting server (localhost only)...")
    print("Connect your iPhone via USB")
    print("Open in browser: http://localhost:8000")
    print(f"GUI Token: {_GUI_TOKEN}  (set X-GUI-Token header or GUI_TOKEN env var)")
    print("=" * 50)

    uvicorn.run(app, host="127.0.0.1", port=8000, log_level="info")
