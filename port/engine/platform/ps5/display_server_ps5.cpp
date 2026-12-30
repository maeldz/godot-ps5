// SPDX-License-Identifier: MIT
// First native Godot DisplayServerPS5 registration/ABI validation stage.
// This is NOT an EGL-enabled Godot renderer. GLES3 is deliberately disabled.
#include "display_server_ps5.h"

#include "core/error/error_macros.h"
#include "core/os/memory.h"
#include "core/config/project_settings.h"
#include "core/input/input.h"
#include "core/input/input_event.h"
#include "core/os/main_loop.h"
#include "core/os/os.h"
#include "scene/main/scene_tree.h"
#include "scene/main/window.h"
#include "scene/gui/control.h"
#include "servers/rendering/dummy/rasterizer_dummy.h"
#include <cstdio>
#ifdef GODOT_PS5_NATIVE_GLES3
#include "drivers/gles3/rasterizer_gles3.h"
#include "graphics_hooks_ps5.h"
#include <platform_egl.h>
#include <cstdio>
static GodotPS5GraphicsHooks ps5_graphics = {};
bool DisplayServerPS5::context_ready = false;
extern "C" void godot_ps5_set_graphics_hooks(const GodotPS5GraphicsHooks *hooks) {
    ps5_graphics = hooks ? *hooks : GodotPS5GraphicsHooks{};
}
#endif

Vector<String> DisplayServerPS5::get_rendering_drivers_func() {
    Vector<String> drivers;
#ifdef GODOT_PS5_NATIVE_GLES3
    drivers.push_back("opengl3");
#else
    drivers.push_back("dummy");
#endif
    return drivers;
}

DisplayServer *DisplayServerPS5::create_func(
        const String &p_rendering_driver,
        DisplayServerEnums::WindowMode p_mode,
        DisplayServerEnums::VSyncMode p_vsync_mode,
        uint32_t p_flags,
        const Vector2i *p_position,
        const Vector2i &p_resolution,
        int p_screen,
        DisplayServerEnums::Context p_context,
        int64_t p_parent_window,
        Error &r_error) {
#ifdef GODOT_PS5_NATIVE_GLES3
    if (p_rendering_driver != "opengl3") {
        r_error = ERR_UNAVAILABLE;
        ERR_PRINT("PS5 GLES3: only opengl3 is supported by this display backend.");
        return nullptr;
    }
    if (!ps5_graphics.open || !ps5_graphics.swap ||
            !ps5_graphics.close || !ps5_graphics.get_gl_proc) {
        r_error = ERR_UNAVAILABLE;
        ERR_PRINT("[GodotPS5 GLES3] EGL_HOOKS_MISSING");
        return nullptr;
    }
    if (!ps5_graphics.open(1920, 1080)) {
        r_error = ERR_CANT_CREATE;
        ERR_PRINT("[GodotPS5 GLES3] EGL_OPEN_FAILED");
        return nullptr;
    }
    // Godot's GLES3 rasterizer uses GLAD. Loading the EGL proc resolver
    // from the live PS5 EGL implementation is required *before* Godot
    // constructs RasterizerGLES3. No competing GL context is created here.
    glad_eglGetProcAddress = reinterpret_cast<PFNEGLGETPROCADDRESSPROC>(
            ps5_graphics.get_gl_proc);
    context_ready = true;
    RasterizerGLES3::make_current(true); // Mesa PS5 AGC: OpenGL 4.6 Core
    std::fprintf(stderr, "[GodotPS5 GLES3] DISPLAY_SERVER_PS5_EGL_READY\n");
    r_error = OK;
    return memnew(DisplayServerPS5);
#else
    // Existing headless ABI gate: never pretend that GLES3 works.
    if (!p_rendering_driver.is_empty() && p_rendering_driver != "dummy") {
        r_error = ERR_UNAVAILABLE;
        ERR_PRINT("PS5 DisplayServer: EGL/GLES3 not wired; refusing non-dummy renderer.");
        return nullptr;
    }
    r_error = OK;
    RasterizerDummy::make_current();
    print_line("[GodotPS5] DISPLAY_SERVER_PS5_DUMMY_REGISTERED_NO_VIDEO");
    return memnew(DisplayServerPS5);
#endif
}

Vector<DisplayServerEnums::WindowID> DisplayServerPS5::get_window_list() const {
    Vector<DisplayServerEnums::WindowID> windows;
    windows.push_back(DisplayServerEnums::MAIN_WINDOW_ID);
    return windows;
}

bool DisplayServerPS5::has_feature(DisplayServerEnums::Feature p_feature) const {
    // Off once the system refused the dialog, so a game can use its own keyboard instead.
    return p_feature == DisplayServerEnums::FEATURE_VIRTUAL_KEYBOARD && ime.is_usable();
}

void DisplayServerPS5::virtual_keyboard_show(const String &p_existing_text, const Rect2 &p_screen_rect,
        DisplayServerEnums::VirtualKeyboardType p_type, int p_max_length, int p_cursor_start, int p_cursor_end) {
    if (ime.is_open()) return; // LineEdit asks again when its text changes
    // ...including when we type the dialog's result into it: don't open the dialog again for that.
    const uint64_t since_close = ime_closed_msec ? OS::get_singleton()->get_ticks_msec() - ime_closed_msec : 0;
    std::fprintf(stderr, "[GodotPS5] IME_SHOW since_close=%llu\n", (unsigned long long)since_close);
    if (ime_closed_msec && since_close < 1000) return;
    using T = ps5_native::Ime::Type;
    T type = T::TEXT;
    switch (p_type) {
        case DisplayServerEnums::KEYBOARD_TYPE_MULTILINE: type = T::MULTILINE; break;
        case DisplayServerEnums::KEYBOARD_TYPE_NUMBER:
        case DisplayServerEnums::KEYBOARD_TYPE_NUMBER_DECIMAL:
        case DisplayServerEnums::KEYBOARD_TYPE_PHONE: type = T::NUMBER; break;
        case DisplayServerEnums::KEYBOARD_TYPE_EMAIL_ADDRESS: type = T::EMAIL; break;
        case DisplayServerEnums::KEYBOARD_TYPE_PASSWORD: type = T::PASSWORD; break;
        case DisplayServerEnums::KEYBOARD_TYPE_URL: type = T::URL; break;
        default: break;
    }
    ime_multiline = type == T::MULTILINE;
    const String title = GLOBAL_GET("application/config/name");
    ime.open(p_existing_text, type, p_max_length, title);
}

void DisplayServerPS5::virtual_keyboard_hide() {
    ime.close();
}

void DisplayServerPS5::send_key(Key p_key, char32_t p_unicode, bool p_ctrl) {
    for (const bool pressed : { true, false }) {
        Ref<InputEventKey> k;
        k.instantiate();
        k->set_pressed(pressed);
        k->set_keycode(p_key);
        k->set_physical_keycode(p_key);
        k->set_unicode(pressed ? p_unicode : 0);
        k->set_ctrl_pressed(p_ctrl);
        Input::get_singleton()->parse_input_event(k);
    }
}

void DisplayServerPS5::type_text(const String &p_text) {
    // The dialog edits the whole text: replace the field's text with it, as typing would.
    send_key(Key::A, 0, true); // ui_text_select_all
    if (p_text.is_empty()) send_key(Key::BACKSPACE, 0);
    for (int i = 0; i < p_text.length(); ++i) {
        const char32_t c = p_text[i];
        if (c == '\n') send_key(Key::ENTER, 0);
        else if (c >= 32) send_key(Key::NONE, c);
    }
}

// The system UI over the game is a focus change, as a window losing focus on a desktop; the resume
// event (the app was suspended, then picked again from the home screen) is an application resume.
void DisplayServerPS5::poll_system() {
    MainLoop *loop = OS::get_singleton()->get_main_loop();
    const ps5_native::SystemStatus st = ps5_native::system_status();
    if (!st.ok) {
        if (!system_status_logged) std::fprintf(stderr, "[GodotPS5] SYSTEM_STATUS unavailable\n");
        system_status_logged = true;
        return;
    }
    if (st.ui_overlaid != system_ui_overlaid) {
        system_ui_overlaid = st.ui_overlaid;
        std::fprintf(stderr, "[GodotPS5] SYSTEM_UI %s\n", st.ui_overlaid ? "over the game" : "closed");
        if (loop) loop->notification(st.ui_overlaid ? MainLoop::NOTIFICATION_APPLICATION_FOCUS_OUT
                                                    : MainLoop::NOTIFICATION_APPLICATION_FOCUS_IN);
    }
    for (int i = 0; i < st.pending_events && i < 16; ++i) {
        const int32_t type = ps5_native::next_system_event();
        if (!type) break;
        std::fprintf(stderr, "[GodotPS5] SYSTEM_EVENT 0x%08x\n", unsigned(type));
        if (type == ps5_native::SYSTEM_EVENT_ON_RESUME && loop) loop->notification(MainLoop::NOTIFICATION_APPLICATION_RESUMED);
    }
}

void DisplayServerPS5::process_events() {
    poll_system();
    switch (ime.poll()) {
        case ps5_native::Ime::ACCEPTED:
            ime_closed_msec = OS::get_singleton()->get_ticks_msec();
            type_text(ime.text());
            // Done on a one-line field submits it, as Enter on a phone keyboard does.
            if (!ime_multiline) send_key(Key::ENTER, 0);
            break;
        case ps5_native::Ime::CANCELED: {
            ime_closed_msec = OS::get_singleton()->get_ticks_msec();
            // Leave the field unchanged and stop editing it. Not with a fake Escape: games bind Escape to
            // their own things (a pause menu).
            SceneTree *tree = SceneTree::get_singleton();
            Control *focus = tree && tree->get_root() ? tree->get_root()->gui_get_focus_owner() : nullptr;
            if (focus && focus->has_method("unedit")) focus->call("unedit");
            else send_key(Key::ESCAPE, 0);
            break;
        }
        default:
            break;
    }
    DisplayServerHeadless::process_events();
}

void DisplayServerPS5::register_ps5_driver() {
    DisplayServer::register_create_function("ps5", create_func, get_rendering_drivers_func);
}

#ifdef GODOT_PS5_NATIVE_GLES3
void DisplayServerPS5::swap_buffers() {
    if (!context_ready || !ps5_graphics.swap) {
        return;
    }
    if (!ps5_graphics.swap()) {
        ERR_PRINT("[GodotPS5 GLES3] EGL_SWAP_FAILED");
        context_ready = false;
    }
}
DisplayServerPS5::~DisplayServerPS5() {
    // Godot's Main::cleanup() releases its RenderingServer before the
    // DisplayServer. The GL context must remain alive until then.
    if (ps5_graphics.close) ps5_graphics.close();
    context_ready = false;
    std::fprintf(stderr, "[GodotPS5 GLES3] EGL_CONTEXT_CLOSED\n");
}
#endif
