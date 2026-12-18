#include <furi.h>
#include <furi_hal.h>
#include <gui/gui.h>
#include <input/input.h>
#include <string.h>
#include "../protocol.h"

typedef struct {
    FuriMutex* mutex;
    xbox_neo_frame_t last_frame;
    uint32_t valid_frames;
    uint32_t crc_errors;
    bool running;
} XboxNeoBridgeState;

static void render_callback(Canvas* canvas, void* ctx) {
    XboxNeoBridgeState* state = ctx;
    furi_mutex_acquire(state->mutex, FuriWaitForever);

    canvas_clear(canvas);
    canvas_set_font(canvas, FontPrimary);
    canvas_draw_str(canvas, 4, 12, "Xbox Neo Bridge");

    canvas_set_font(canvas, FontSecondary);
    char buf[48];
    snprintf(buf, sizeof(buf), "Frames: %lu  Err: %lu",
             (unsigned long)state->valid_frames,
             (unsigned long)state->crc_errors);
    canvas_draw_str(canvas, 4, 26, buf);

    snprintf(buf, sizeof(buf), "L:(%u,%u) R:(%u,%u)",
             state->last_frame.lx >> 8,
             state->last_frame.ly >> 8,
             state->last_frame.rx >> 8,
             state->last_frame.ry >> 8);
    canvas_draw_str(canvas, 4, 40, buf);

    snprintf(buf, sizeof(buf), "Btn: 0x%04X  Dpad: %u",
             state->last_frame.buttons,
             state->last_frame.dpad);
    canvas_draw_str(canvas, 4, 54, buf);

    furi_mutex_release(state->mutex);
}

static void input_callback(InputEvent* event, void* ctx) {
    XboxNeoBridgeState* state = ctx;
    if(event->type == InputTypeShort && event->key == InputKeyBack) {
        state->running = false;
    }
}

int32_t xbox_neo_bridge_app(void* p) {
    UNUSED(p);

    XboxNeoBridgeState state = {0};
    state.mutex = furi_mutex_alloc(FuriMutexTypeNormal);
    state.running = true;

    ViewPort* vp = view_port_alloc();
    view_port_draw_callback_set(vp, render_callback, &state);
    view_port_input_callback_set(vp, input_callback, &state);

    Gui* gui = furi_record_open(RECORD_GUI);
    gui_add_view_port(gui, vp, GuiLayerFullscreen);

    // TODO: Open FuriHalSerialIdUsart at XBOX_NEO_UART_BAUD, parse xbox_neo_frame_t,
    // verify xbox_neo_compute_crc8(), and forward state over Flipper BLE HID profile.
    while(state.running) {
        view_port_update(vp);
        furi_delay_ms(50);
    }

    gui_remove_view_port(gui, vp);
    furi_record_close(RECORD_GUI);
    view_port_free(vp);
    furi_mutex_free(state.mutex);
    return 0;
}
