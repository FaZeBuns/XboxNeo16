<p align="center">
  <img src="assets/banner.png" alt="XboxNeo16 Banner" width="100%" />
</p>

<p align="center">
  <img src="assets/icon.png" alt="XboxNeo16 Icon" width="180" />
</p>

<h1 align="center">XboxNeo16</h1>

<p align="center">
  <strong>Free, open-source Xbox Nano ("Neo") Controller compatibility layer for jailbroken iOS 13–17+ (Rootless &amp; Rootful)</strong><br/>
  + Flipper Zero &amp; ESP32 hardware bridge for non-jailbroken devices
</p>

<p align="center">
  <a href="https://github.com/FaZeBuns/xboxneo16/releases/latest">
    <img src="https://img.shields.io/badge/Download_Latest_Release-16A34A?style=for-the-badge&logo=github&logoColor=white" alt="Download Latest Release" height="44" />
  </a>
  &nbsp;&nbsp;
  <a href="https://fazebuns.github.io/xboxneo16/">
    <img src="https://img.shields.io/badge/Install_on_Sileo_%2F_Cydia-008CEB?style=for-the-badge&logo=apple&logoColor=white" alt="Install on Sileo / Cydia" height="44" />
  </a>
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

## Screenshots & Live Demo

<p align="center">
  <table>
    <tr>
      <td align="center"><strong>Live Demo</strong></td>
      <td align="center"><strong>Settings Panel</strong></td>
      <td align="center"><strong>Live Controller Tester</strong></td>
      <td align="center"><strong>Button Remapper</strong></td>
    </tr>
    <tr>
      <td align="center"><img src="assets/screenshots/demo.gif" alt="XboxNeo16 Live Demo" width="210" /></td>
      <td align="center"><img src="assets/screenshots/settings.png" alt="XboxNeo16 Settings" width="210" /></td>
      <td align="center"><img src="assets/screenshots/live-tester.png" alt="Live Controller Tester" width="210" /></td>
      <td align="center"><img src="assets/screenshots/remapper.png" alt="Button Remapper" width="210" /></td>
    </tr>
  </table>
</p>

---

## Features

- **Broad iOS Compatibility (iOS 13–17+):**
  - **Rootless (`iphoneos-arm64`):** Dopamine, palera1n rootless, Sileo, Zebra.
  - **Rootful (`iphoneos-arm`):** Cydia, unc0ver, Taurine, checkra1n, palera1n rootful.
- **Custom iOS Settings Panel (`XboxNeo16`):**
  - Live connected controller status card with a full-width Red → Orange → Green gradient battery progress bar & Low-Battery Alert Banner toggle (`≤ 15%`).
  - **Built-In Live Controller Overlay Tester:** Test dual sticks, LT/RT analog power sliders, D-pad, and every button live directly on top of the Xbox Nano controller overlay at 60fps.
  - **System-Wide Button Remapper:** Remap A, B, X, Y, LB, RB, L3, and R3 live at the `BTLEServer` HID layer (includes a one-tap **Nintendo Layout** preset swapping `A ↔ B` & `X ↔ Y`).
  - **Custom Controller Rename:** Rename your Xbox Nano controller to any custom display name right from Settings.
  - Master enable toggle + USB-C (`0x0B4E`) toggle + one-tap **Open Bluetooth Settings** shortcut.
  - **Target iOS Profile Picker:**
    - `0x0B13` — Xbox Series X|S BLE (recommended for iOS 14.5+)
    - `0x0B20` — Xbox One S BLE (for iOS 14.0–14.4)
    - `0x02FD` — Legacy Xbox One S (for iOS 13.x)
- **arm64e PAC-Safe:** Uses pure CoreFoundation runtime-allocated keys (`CFStringCreateWithCString`) and `CFPreferences` so `BTLEServer` never hits pointer authentication faults on A12+ devices.
- **Full 18 Inputs + 4-Motor Rumble:** Dual sticks, analog triggers, D-pad, ABXY, bumpers, View/Menu/Xbox, Share/Action button, and PID rumble.
- **Flipper Zero + ESP32 Hardware Bridge Plan:** See [docs/flipper-esp32-bridge.md](docs/flipper-esp32-bridge.md) for bridging to **non-jailbroken** iPhones.

---

## Installation

### Option 1 — Download `.deb` from Releases (Recommended)
1. Go to [**Releases**](https://github.com/FaZeBuns/xboxneo16/releases) and download:
   - **`com.fazebuns.xboxneo16_*_iphoneos-arm64.deb`** for **Rootless** jailbreaks (Dopamine / iOS 15–17+).
   - **`com.fazebuns.xboxneo16_*_iphoneos-arm.deb`** for **Rootful** jailbreaks (Cydia / unc0ver / checkra1n / iOS 13–16).
2. Open the `.deb` in **Sileo**, **Cydia**, **Zebra**, or **Filza**, or install over SSH:
   ```bash
   # Rootless
   /var/jb/usr/bin/dpkg -i com.fazebuns.xboxneo16_1.5.0_iphoneos-arm64.deb
   killall -9 BTLEServer gamecontrollerd

   # Rootful
   dpkg -i com.fazebuns.xboxneo16_1.5.0_iphoneos-arm.deb
   killall -9 BTLEServer gamecontrollerd
   ```
3. Pair your **Xbox Nano Controller** in **Settings → Bluetooth** (or via **Settings → XboxNeo16 → Open Bluetooth Settings**).

### Option 2 — Add Cydia / Sileo / Zebra Repo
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
├── Tweak.x                         # PAC-safe BTLEServer + GameController hooks
├── Makefile / control / *.plist    # Multi-scheme (rootless & rootful) Theos config
├── xboxneo16prefs/                 # Custom iOS Settings PreferenceBundle + icons
├── assets/                         # Custom controller icon & README banner
├── bridge/                         # Flipper Zero (.fap) + ESP32 UART bridge scaffold
├── tools/                          # Windows HID/VID/PID verification script
├── docs/                           # Verified HID spec, bridge guide & Cydia/Sileo repo
└── .github/workflows/build.yml     # Automated Rootless + Rootful .deb CI builds
```

## License

Free and open source under the **[MIT License](LICENSE)**. Contributions are welcome — see [CONTRIBUTING.md](CONTRIBUTING.md).
