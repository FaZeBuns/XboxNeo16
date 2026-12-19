<p align="center">
  <img src="assets/banner.png" alt="XboxNeo16 Banner" width="100%" />
</p>

<p align="center">
  <img src="assets/icon.png" alt="XboxNeo16 Icon" width="96" />
</p>

<h1 align="center">XboxNeo16</h1>

<p align="center">
  <strong>Free, open-source Xbox Nano ("Neo") Controller compatibility layer for jailbroken iOS 13â€“17+ (Rootless &amp; Rootful)</strong><br/>
  + Flipper Zero &amp; ESP32 hardware bridge for non-jailbroken devices
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-107C10.svg" alt="MIT License" /></a>
  <a href="https://github.com/FaZeBuns/xboxneo16/releases"><img src="https://img.shields.io/github/v/release/FaZeBuns/xboxneo16?color=107C10" alt="Latest Release" /></a>
  <a href="https://github.com/FaZeBuns/xboxneo16/actions/workflows/build.yml"><img src="https://github.com/FaZeBuns/xboxneo16/actions/workflows/build.yml/badge.svg" alt="Build Status" /></a>
</p>

---

## Why XboxNeo16?

The **Xbox Nano Controller** (project codename **"Neo"**) uses Microsoft's unified Xbox HID report layout (`VID: 0x045E`, `PID: 0x0B4F` BLE / `0x0B4E` USB-C), which is **1:1 identical** to the Xbox Series X|S BLE (`0x0B13`) input and rumble format ([verified hardware HID spec](docs/hid-spec.md)).

Because older iOS versions predate the `0x0B4F` / `0x0B4E` Product IDs, iOS pairs the controller over Bluetooth LE but never binds it to `GCXboxGamepad`. **XboxNeo16** aliases `0x0B4F` / `0x0B4E` at kernel `IOHIDUserDevice` creation (`BTLEServer`) and inside `GameController`, unlocking **native system-wide support** across every game, emulator, and Xbox Remote Play without updating iOS!

## Features

- **Broad iOS Compatibility (iOS 13â€“17+):**
  - **Rootless (`iphoneos-arm64`):** Dopamine, palera1n rootless, Sileo, Zebra.
  - **Rootful (`iphoneos-arm`):** Cydia, unc0ver, Taurine, checkra1n, palera1n rootful.
- **Custom iOS Settings Panel (`XboxNeo16`):**
  - Live connected controller status card (updates automatically when you connect/disconnect).
  - Master enable toggle + USB-C (`0x0B4E`) toggle.
  - **Target iOS Profile Picker:**
    - `0x0B13` â€” Xbox Series X|S BLE (recommended for iOS 14.5+)
    - `0x0B20` â€” Xbox One S BLE (for iOS 14.0â€“14.4)
    - `0x02FD` â€” Legacy Xbox One S (for iOS 13.x)
  - One-tap shortcuts to **Bluetooth Settings** and **Game Controller Settings**.
- **arm64e PAC-Safe:** Uses pure CoreFoundation runtime-allocated keys (`CFStringCreateWithCString`) so `BTLEServer` never hits pointer authentication faults on A12+ devices.
- **Full 18 Inputs + 4-Motor Rumble:** Dual sticks, analog triggers, D-pad, ABXY, bumpers, View/Menu/Xbox, Share/Action button, and PID rumble.
- **Flipper Zero + ESP32 Hardware Bridge Plan:** See [docs/flipper-esp32-bridge.md](docs/flipper-esp32-bridge.md) for bridging to **non-jailbroken** iPhones.

---

## Installation

### Option 1 â€” Download `.deb` from Releases (Recommended)
1. Go to [**Releases**](https://github.com/FaZeBuns/xboxneo16/releases) and download:
   - **`com.fazebuns.xboxneo16_*_iphoneos-arm64.deb`** for **Rootless** jailbreaks (Dopamine / iOS 15â€“17+).
   - **`com.fazebuns.xboxneo16_*_iphoneos-arm.deb`** for **Rootful** jailbreaks (Cydia / unc0ver / checkra1n / iOS 13â€“16).
2. Open the `.deb` in **Sileo**, **Cydia**, **Zebra**, or **Filza**, or install over SSH:
   ```bash
   # Rootless
   /var/jb/usr/bin/dpkg -i com.fazebuns.xboxneo16_1.0.0_iphoneos-arm64.deb
   killall -9 BTLEServer gamecontrollerd

   # Rootful
   dpkg -i com.fazebuns.xboxneo16_1.0.0_iphoneos-arm.deb
   killall -9 BTLEServer gamecontrollerd
   ```
3. Pair your **Xbox Nano Controller** in **Settings â†’ Bluetooth** (or via **Settings â†’ XboxNeo16 â†’ Open Bluetooth Settings**).

### Option 2 â€” Add Cydia / Sileo / Zebra Repo
Add this repo URL once GitHub Pages is enabled for `docs/`:
```text
https://fazebuns.github.io/xboxneo16/
```

---

## Building From Source

Anyone can customize and build both `.deb` packages locally using [Theos](https://theos.dev) (on macOS, Linux, or directly on a jailbroken iPhone):

```bash
git clone https://github.com/FaZeBuns/xboxneo16.git
cd XboxNeo16

# Build Rootless (.deb for iphoneos-arm64)
make clean package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless

# Build Rootful (.deb for iphoneos-arm / Cydia)
make clean package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=
```

GitHub Actions ([.github/workflows/build.yml](.github/workflows/build.yml)) also builds both Rootless and Rootful `.deb` artifacts automatically on every push.

---

## Hardware IDs & Verified HID Spec

| Transport | Vendor ID | Product ID | Default Mapped PID |
| :--- | :--- | :--- | :--- |
| Bluetooth LE | `0x045E` | `0x0B4F` (`2895`) | `0x0B13` (`2835`) |
| USB-C Wired | `0x045E` | `0x0B4E` (`2894`) | `0x0B13` (`2835`) |

Full hardware-verified HID report documentation: **[docs/hid-spec.md](docs/hid-spec.md)**

## Repository Layout

```text
XboxNeo16/
â”œâ”€â”€ Tweak.x                         # PAC-safe BTLEServer + GameController hooks
â”œâ”€â”€ Makefile / control / *.plist    # Multi-scheme (rootless & rootful) Theos config
â”œâ”€â”€ xboxneo16prefs/                 # Custom iOS Settings PreferenceBundle + icons
â”œâ”€â”€ assets/                         # Custom controller icon & README banner
â”œâ”€â”€ bridge/                         # Flipper Zero (.fap) + ESP32 UART bridge scaffold
â”œâ”€â”€ tools/                          # Windows HID/VID/PID verification script
â”œâ”€â”€ docs/                           # Verified HID spec, bridge guide & Cydia/Sileo repo
â””â”€â”€ .github/workflows/build.yml     # Automated Rootless + Rootful .deb CI builds
```

## License

Free and open source under the **[MIT License](LICENSE)**. Contributions are welcome â€” see [CONTRIBUTING.md](CONTRIBUTING.md).
