# Xbox Nano ("Neo") Controller — Verified HID Report Specification

Captured directly from live hardware (`VID: 0x045E`, `PID: 0x0B4E`, `REV: 0x0609`, USB HID via `HidUsb`).

## 1. Gamepad Collection (`Col01`)

- **Usage Page:** `0x0001` (Generic Desktop)
- **Usage:** `0x0005` (Game Pad)
- **Input Report Length:** `16` bytes (`ReportID = 0x01`)
- **Output Report Length:** `9` bytes (`ReportID = 0x03`)
- **Feature Report Length:** `0` bytes

### Input Report (`ReportID = 0x01`, 16 bytes)

| Field | Usage Page | Usage | Bits | Range | Xbox Mapping |
| :--- | :--- | :--- | :--- | :--- | :--- |
| Left Stick X | `0x0001` | `0x0030` (X) | 16 | `0..65535` | Left Stick X |
| Left Stick Y | `0x0001` | `0x0031` (Y) | 16 | `0..65535` | Left Stick Y |
| Right Stick X | `0x0001` | `0x0032` (Z) | 16 | `0..65535` | Right Stick X |
| Right Stick Y | `0x0001` | `0x0035` (Rz) | 16 | `0..65535` | Right Stick Y |
| Left Trigger | `0x0002` | `0x00C5` (Brake) | 10 | `0..1023` | LT |
| Right Trigger | `0x0002` | `0x00C4` (Accelerator) | 10 | `0..1023` | RT |
| D-Pad | `0x0001` | `0x0039` (Hat Switch) | 4 | `1..8` | 8-way D-Pad (0 = neutral) |
| Buttons 1–15 | `0x0009` | `0x0001..0x000F` | 15 | `0..1` | ABXY, LB/RB, View, Menu, Xbox, L3/R3 |
| Share / Action | `0x000C` | `0x00B2` (Record) | 1 | `0..1` | Share / Action Button |

### Output Report — Rumble (`ReportID = 0x03`, 9 bytes)

| Field | Usage Page | Usage | Bits | Count | Range |
| :--- | :--- | :--- | :--- | :--- | :--- |
| Motor Enable Mask | `0x000F` (PID) | `0x0097` | 4 | 1 | `0..1` (4 motors: LT, RT, Left Grip, Right Grip) |
| Motor Magnitudes | `0x000F` (PID) | `0x0070` | 8 | 4 | `0..100` |
| Duration | `0x000F` (PID) | `0x0050` | 8 | 1 | `0..255` |
| Start Delay | `0x000F` (PID) | `0x007C` | 8 | 1 | `0..255` |
| Loop Count | `0x000F` (PID) | `0x00A7` | 8 | 1 | `0..255` |

> **Compatibility Result:** Both the 16-byte Input Report (`0x01`) and 9-byte PID Rumble Output Report (`0x03`) match the **Xbox Series X|S BLE (`0x045E:0x0B13`)** HID report layout 1:1.

## 2. Vendor Configuration Collection (`Col04`)

- **Usage Page:** `0xFF45` (Vendor-Defined)
- **Usage:** `0x0063`
- **Input / Output Report:** `ReportID = 0x0C`, `64` bytes (`63` payload bytes + Report ID)
- Used by Microsoft's Xbox Accessories app for firmware updates and Action Button / profile configuration.
