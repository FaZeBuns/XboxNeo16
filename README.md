# XboxNeo16

Open-source iOS 16 rootless compatibility package for the **Xbox Nano Controller** (project codename **"Neo"**) on iOS 16 devices.

## Overview

The Xbox Nano Controller uses Microsoft's unified Xbox Bluetooth LE / USB HID layout (`VID: 0x045E`, `PID: 0x0B4F` over BLE, `PID: 0x0B4E` over USB-C), which closely matches the standard Xbox Series X|S BLE controller (`PID: 0x0B13`).

Because iOS 16's `GameController` framework predates the Xbox Nano Controller's Product IDs, `XboxNeo16` maps `0x045E:0x0B4F` and `0x045E:0x0B4E` to `0x045E:0x0B13` at runtime so iOS 16 can load its built-in Xbox Wireless Controller profile (`GCXboxGamepad`).

## Target Environment

- **OS:** iOS 16.x (tested for iOS 16.5 on `arm64e`)
- **Package Scheme:** Rootless (`iphoneos-arm64`)
- **Build System:** [Theos](https://theos.dev)

## Hardware IDs

| Mode | Vendor ID | Product ID | Mapped To |
| :--- | :--- | :--- | :--- |
| Bluetooth LE | `0x045E` | `0x0B4F` (`2895`) | `0x0B13` (`2835`) |
| USB-C Wired | `0x045E` | `0x0B4E` (`2894`) | `0x0B13` (`2835`) |

## Building

### Locally with Theos

```bash
THEOS_PACKAGE_SCHEME=rootless make clean package FINALPACKAGE=1
```

### GitHub Actions

Push to `main` or trigger the **Build Rootless Package** workflow manually from the **Actions** tab to produce a downloadable `.deb` artifact.

## Approaches

1. **iOS 16 Rootless Tweak (`Tweak.x`)** — Runtime PID aliasing (`0x045E:0x0B4F` / `0x0B4E` → `0x0B13`) inside `gamecontrollerd` and `GameControllerFoundation` for jailbroken iOS 16 devices (Dopamine / ElleKit).
2. **Flipper Zero + ESP32 Hardware Bridge ([docs/flipper-esp32-bridge.md](docs/flipper-esp32-bridge.md))** — Hardware BLE/USB HID bridge plan for connecting the Xbox Nano through an ESP32 dev board + Flipper Zero (works on both jailbroken and stock iOS).

## Status

- [x] Project scaffold, MIT license, and rootless CI build workflow
- [x] Runtime `GCHIDServiceInfo` and `IOHIDServiceClientCopyProperty` PID aliasing
- [x] Flipper Zero + ESP32 bridge architecture & UART protocol plan
- [ ] Live HID report descriptor verification against `0x0B13`
- [ ] On-device iOS 16.5 verification and optional Action Button mapping
- [ ] ESP32 firmware + Flipper Zero `.fap` implementation

## Repository Layout

```text
XboxNeo16/
├── Tweak.x                         # iOS 16 rootless runtime PID alias hooks
├── Makefile / control / *.plist    # Theos rootless package build config
├── bridge/
│   ├── protocol.h                  # Shared 18-byte UART frame + CRC-8 protocol
│   ├── esp32/                      # PlatformIO scaffold (ESP32-S3 / WROOM / S2)
│   └── flipper_app/                # Flipper Zero .fap app scaffold
├── tools/
│   └── dump_xbox_nano_hid.ps1      # Windows VID/PID & HID inspection helper
├── docs/
│   └── flipper-esp32-bridge.md     # Flipper Zero + ESP32 bridge architecture
└── .github/workflows/build.yml     # Automated rootless .deb CI build
```

## License

Released under the [MIT License](LICENSE). See [CONTRIBUTING.md](CONTRIBUTING.md) to get involved.
