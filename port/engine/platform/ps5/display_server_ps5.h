// SPDX-License-Identifier: MIT
#pragma once
// Early Godot-native PS5 DisplayServer API implementation.
//
// This first compilation gate intentionally uses RasterizerDummy and
// advertises ONLY the "dummy" rendering driver. Native EGL/GLES3 is a
// separate experimental milestone, NOT a capability of this class yet.
#include "servers/display/display_server_headless.h"
#include "ps5_native.h"
#ifdef GODOT_PS5_NATIVE_GLES3
#include "graphics_hooks_ps5.h"
#endif

class DisplayServerPS5 final : public DisplayServerHeadless {
    GDSOFTCLASS(DisplayServerPS5, DisplayServerHeadless);

    static Vector<String> get_rendering_drivers_func();
    static DisplayServer *create_func(const String &p_rendering_driver,
        DisplayServerEnums::WindowMode p_mode,
        DisplayServerEnums::VSyncMode p_vsync_mode,
        uint32_t p_flags,
        const Vector2i *p_position,
        const Vector2i &p_resolution,
        int p_screen,
        DisplayServerEnums::Context p_context,
        int64_t p_parent_window,
        Error &r_error);

    ps5_native::Ime ime;
    bool ime_multiline = false;
    uint64_t ime_closed_msec = 0; // when the dialog last closed: see virtual_keyboard_show
    bool system_ui_overlaid = false;
    bool system_status_logged = false;
    void poll_system();
    void send_key(Key p_key, char32_t p_unicode, bool p_ctrl = false);
    void type_text(const String &p_text);

public:
    static void register_ps5_driver();
    String get_name() const override { return "ps5"; }
    bool has_feature(DisplayServerEnums::Feature p_feature) const override;
    void process_events() override;
    // The system keyboard. LineEdit and TextEdit call these when editing starts.
    void virtual_keyboard_show(const String &p_existing_text, const Rect2 &p_screen_rect = Rect2(), DisplayServerEnums::VirtualKeyboardType p_type = DisplayServerEnums::KEYBOARD_TYPE_DEFAULT, int p_max_length = -1, int p_cursor_start = -1, int p_cursor_end = -1) override;
    void virtual_keyboard_hide() override;
    int get_screen_count() const override { return 1; }
    int get_primary_screen() const override { return 0; }
    Point2i screen_get_position(int p_screen = DisplayServerEnums::SCREEN_OF_MAIN_WINDOW) const override { return Point2i(); }
    Size2i screen_get_size(int p_screen = DisplayServerEnums::SCREEN_OF_MAIN_WINDOW) const override { return Size2i(1920, 1080); }
    Rect2i screen_get_usable_rect(int p_screen = DisplayServerEnums::SCREEN_OF_MAIN_WINDOW) const override { return Rect2i(Point2i(), Size2i(1920, 1080)); }
    int screen_get_dpi(int p_screen = DisplayServerEnums::SCREEN_OF_MAIN_WINDOW) const override { return 96; }
    float screen_get_refresh_rate(int p_screen = DisplayServerEnums::SCREEN_OF_MAIN_WINDOW) const override { return SCREEN_REFRESH_RATE_FALLBACK; }

    Vector<DisplayServerEnums::WindowID> get_window_list() const override;
    int window_get_current_screen(DisplayServerEnums::WindowID p_window = DisplayServerEnums::MAIN_WINDOW_ID) const override { return 0; }
    Size2i window_get_size(DisplayServerEnums::WindowID p_window = DisplayServerEnums::MAIN_WINDOW_ID) const override { return Size2i(1920, 1080); }
    Size2i window_get_size_with_decorations(DisplayServerEnums::WindowID p_window = DisplayServerEnums::MAIN_WINDOW_ID) const override { return window_get_size(p_window); }
#ifdef GODOT_PS5_NATIVE_GLES3
    // A real EGL surface is opened by the PS5 graphics hooks in create_func.
    bool window_can_draw(DisplayServerEnums::WindowID p_window = DisplayServerEnums::MAIN_WINDOW_ID) const override {
        return p_window == DisplayServerEnums::MAIN_WINDOW_ID && context_ready;
    }
    bool can_any_window_draw() const override { return context_ready; }
    void swap_buffers() override;
    ~DisplayServerPS5() override;
    static bool context_ready;
#else
    // Non-graphical ABI smoke never advertises framebuffer support.
    bool window_can_draw(DisplayServerEnums::WindowID p_window = DisplayServerEnums::MAIN_WINDOW_ID) const override { return false; }
    bool can_any_window_draw() const override { return false; }
#endif

    DisplayServerPS5() = default;
};
