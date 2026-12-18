#pragma once

#include <stdint.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

#define XBOX_NEO_SYNC_0 0xAA
#define XBOX_NEO_SYNC_1 0x55
#define XBOX_NEO_UART_BAUD 460800

// Button bitmask definitions (uint16_t buttons)
#define XBOX_NEO_BTN_A      (1u << 0)
#define XBOX_NEO_BTN_B      (1u << 1)
#define XBOX_NEO_BTN_X      (1u << 2)
#define XBOX_NEO_BTN_Y      (1u << 3)
#define XBOX_NEO_BTN_LB     (1u << 4)
#define XBOX_NEO_BTN_RB     (1u << 5)
#define XBOX_NEO_BTN_VIEW   (1u << 6)
#define XBOX_NEO_BTN_MENU   (1u << 7)
#define XBOX_NEO_BTN_XBOX   (1u << 8)
#define XBOX_NEO_BTN_L3     (1u << 9)
#define XBOX_NEO_BTN_R3     (1u << 10)
#define XBOX_NEO_BTN_ACTION (1u << 11)

// 18-byte packed UART frame between ESP32 devboard and Flipper Zero
typedef struct __attribute__((packed)) {
    uint8_t  sync0;    // 0xAA
    uint8_t  sync1;    // 0x55
    uint16_t lx;       // 0..65535 (center 32768)
    uint16_t ly;       // 0..65535 (center 32768)
    uint16_t rx;       // 0..65535 (center 32768)
    uint16_t ry;       // 0..65535 (center 32768)
    uint16_t lt;       // 0..1023
    uint16_t rt;       // 0..1023
    uint8_t  dpad;     // 0=neutral, 1=N, 2=NE, 3=E, 4=SE, 5=S, 6=SW, 7=W, 8=NW
    uint16_t buttons;  // XBOX_NEO_BTN_* bitmask
    uint8_t  crc8;     // XOR checksum of bytes 2..16
} xbox_neo_frame_t;

static inline uint8_t xbox_neo_compute_crc8(const xbox_neo_frame_t *frame) {
    const uint8_t *raw = (const uint8_t *)frame;
    uint8_t crc = 0;
    for (size_t i = 2; i < sizeof(xbox_neo_frame_t) - 1; i++) {
        crc ^= raw[i];
    }
    return crc;
}

#ifdef __cplusplus
}
#endif
