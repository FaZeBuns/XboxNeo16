# Flipper Zero + ESP32 Hardware Bridge Plan

In addition to the iOS 16 rootless tweak (`Tweak.x`), **XboxNeo16** can also be paired with a **Flipper Zero + ESP32 dev board** acting as a standalone hardware Bluetooth/USB HID bridge.

> **Why build a hardware bridge?**
> - Works on **both jailbroken AND stock (non-jailbroken)** iOS 16 devices without touching iOS system frameworks.
> - Lets you use the Flipper Zero screen as a live status HUD (connected controller, battery, active mapping profile, Action Button macro).
> - Gives you a guaranteed fallback if iOS 16's Bluetooth stack has any BLE pairing quirk with the Xbox Nano (`0x045E:0x0B4F`).

---

## 1. Check Your ESP32 Dev Board Chipset First

The architecture depends on **which ESP32 chip** is on your Flipper Zero dev board:

| Dev Board Chip | Has Bluetooth? | Has USB Host (OTG)? | Best Bridge Path |
| :--- | :--- | :--- | :--- |
| **Official Flipper Wi-Fi Devboard (ESP32-S2)** | No | **Yes** | **Path B (Wired USB → UART → Flipper BLE HID)** |
| **ESP32-S3 Devboard** | **Yes (BLE 5.0)** | **Yes** | **Path A (Wireless BLE → UART → Flipper BLE HID)** or single-chip dual-role BLE |
| **ESP32-WROOM / ESP32-WROVER** | **Yes (BT Classic + BLE)** | No | **Path A (Wireless BLE via Bluepad32/NimBLE → UART → Flipper BLE HID)** |

---

## 2. Bridge Architectures

### Path A — Wireless Bridge (ESP32-WROOM / ESP32-S3 + Flipper Zero)

```text
[Xbox Nano Controller] --(BLE 0x045E:0x0B4F)--> [ESP32 (Bluepad32 / NimBLE Central)]
                                                          |
                                             (Flipper GPIO UART @ 115200-921600 baud)
                                                          v
                                                [Flipper Zero FAP App]
                                          (Status HUD + Custom BLE HID Profile)
                                                          |
                                             (BLE HID: Xbox 0x045E:0x0B13)
                                                          v
                                            [iPhone 12 (iOS 16.5 or any iOS)]
```

1. **ESP32 side (BLE Central):**
   - Runs **Bluepad32** or **NimBLE-Arduino** in Central mode.
   - Connects to the Xbox Nano Controller (`0x045E:0x0B4F`), subscribes to its HID Input Report characteristic, and parses the 18 inputs + Action Button.
   - Streams compact binary frames (e.g., 16-byte framed packets with header + CRC8) over Flipper GPIO UART (`TX`/`RX`, pins 13/14).
2. **Flipper Zero side (FAP + BLE HID Peripheral):**
   - Custom Flipper Application (`.fap`) reads the UART gamepad frames at 120+ Hz.
   - Uses Flipper's built-in **STM32WB55 BLE radio** to advertise a standard **BLE HID Gamepad** (or Xbox Series X|S BLE HID descriptor `0x045E:0x0B13`) to the iPhone 12.
   - Displays live connection state, stick/button debug monitor, and Action Button remapping on the Flipper screen.

> **Alternative (ESP32-only without Flipper BLE):** On an ESP32-S3 or ESP32-WROOM, you can also run **dual-role BLE** (NimBLE Central to Xbox Nano + BLE HID Peripheral to iPhone) directly on the ESP32, using the Flipper Zero purely for power, GPIO UART control, and the UI display.

---

### Path B — Wired USB-C Bridge (Official Flipper Wi-Fi Devboard — ESP32-S2)

Because the official Flipper Wi-Fi Devboard uses an **ESP32-S2** (which has **USB OTG** but **no Bluetooth**):

```text
[Xbox Nano Controller] --(USB-C 0x045E:0x0B4E)--> [ESP32-S2 (ESP-IDF USB Host HID)]
                                                          |
                                                (Flipper GPIO UART)
                                                          v
                                                [Flipper Zero FAP App]
                                          (STM32WB55 BLE HID Peripheral)
                                                          |
                                                (BLE HID -> iPhone 12)
```

1. Plug the Xbox Nano into the ESP32-S2's USB-C port (with an OTG adapter/cable if needed) and power the devboard via the Flipper Zero's 5V GPIO rail.
2. ESP32-S2 reads USB HID reports from `0x045E:0x0B4E` and forwards normalized gamepad packets over UART to the Flipper Zero.
3. Flipper Zero broadcasts the inputs over its **BLE radio** to the iPhone 12.

---

## 3. Proposed UART Frame Protocol (ESP32 ↔ Flipper Zero)

Keep the wire protocol tiny and deterministic for low latency (< 2 ms UART overhead at `460800` baud):

| Byte(s) | Field | Notes |
| :--- | :--- | :--- |
| `0..1` | `0xAA 0x55` | Sync header |
| `2..3` | `uint16_t lx` | Left stick X (`0..65535`) |
| `4..5` | `uint16_t ly` | Left stick Y (`0..65535`) |
| `6..7` | `uint16_t rx` | Right stick X (`0..65535`) |
| `8..9` | `uint16_t ry` | Right stick Y (`0..65535`) |
| `10..11` | `uint16_t lt` | Left trigger (`0..1023`) |
| `12..13` | `uint16_t rt` | Right trigger (`0..1023`) |
| `14` | `uint8_t dpad` | Hat switch (`0..8`) |
| `15..16` | `uint16_t buttons` | A, B, X, Y, LB, RB, View, Menu, Xbox, L3, R3, Action |
| `17` | `uint8_t crc8` | Simple XOR/CRC-8 checksum |

---

## 4. Implementation Roadmap

1. **Identify ESP32 chip** on your Flipper devboard (`ESP32-S2` vs `ESP32-S3` vs `ESP32-WROOM`).
2. **Verify Xbox Nano HID report format** (16-bit sticks, 10-bit triggers, button bitmask, Action Button bit).
3. **Add `bridge/esp32/` firmware** (PlatformIO / ESP-IDF) to connect to the Xbox Nano and emit the 18-byte UART frames.
4. **Add `bridge/flipper_app/` FAP** (`fbt` / `ufbt` build) to receive UART frames and expose a standard BLE HID Gamepad profile to iOS.
5. **Add GitHub Actions CI** to build both the ESP32 `.bin` and Flipper `.fap` alongside the iOS `.deb`.
