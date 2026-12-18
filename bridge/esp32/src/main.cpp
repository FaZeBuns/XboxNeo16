#include <Arduino.h>
#include "protocol.h"

// Flipper Zero GPIO UART pins (adjust if your devboard routes UART differently)
static constexpr int kFlipperUartTxPin = 17;
static constexpr int kFlipperUartRxPin = 18;

static HardwareSerial FlipperSerial(1);
static xbox_neo_frame_t g_frame;

static void initNeutralFrame(xbox_neo_frame_t &f) {
    f.sync0 = XBOX_NEO_SYNC_0;
    f.sync1 = XBOX_NEO_SYNC_1;
    f.lx = 32768;
    f.ly = 32768;
    f.rx = 32768;
    f.ry = 32768;
    f.lt = 0;
    f.rt = 0;
    f.dpad = 0;
    f.buttons = 0;
    f.crc8 = xbox_neo_compute_crc8(&f);
}

static void sendFrameToFlipper(xbox_neo_frame_t &f) {
    f.sync0 = XBOX_NEO_SYNC_0;
    f.sync1 = XBOX_NEO_SYNC_1;
    f.crc8 = xbox_neo_compute_crc8(&f);
    FlipperSerial.write(reinterpret_cast<const uint8_t *>(&f), sizeof(f));
}

void setup() {
    Serial.begin(115200);
    FlipperSerial.begin(XBOX_NEO_UART_BAUD, SERIAL_8N1, kFlipperUartRxPin, kFlipperUartTxPin);
    initNeutralFrame(g_frame);

#if defined(XBOX_NEO_TRANSPORT_BLE)
    Serial.println("[XboxNeo16 Bridge] Mode: BLE Central (0x045E:0x0B4F) -> Flipper UART");
    // TODO: Initialize NimBLE / Bluepad32 Central scan for VID 0x045E PID 0x0B4F
#elif defined(XBOX_NEO_TRANSPORT_USB)
    Serial.println("[XboxNeo16 Bridge] Mode: USB-C Host (0x045E:0x0B4E) -> Flipper UART");
    // TODO: Initialize ESP32-S2 USB Host HID driver for VID 0x045E PID 0x0B4E
#endif
}

void loop() {
    // Heartbeat neutral frame at ~60 Hz until controller input callback populates g_frame
    static uint32_t lastMs = 0;
    uint32_t now = millis();
    if (now - lastMs >= 16) {
        lastMs = now;
        sendFrameToFlipper(g_frame);
    }
}
