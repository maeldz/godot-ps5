// SPDX-License-Identifier: MIT
// Native DualSense to original Godot 4 Input bridge (experimental).
#include "pad_ps5.h"
#include "core/input/input.h"
#include "core/os/os.h"
#include <cstdio>
#include <cstring>

extern "C" {
int sceUserServiceInitialize(const void *);
int sceUserServiceGetInitialUser(int *);
int sceUserServiceTerminate();
int scePadInit();
int scePadOpen(int user, int type, int index, const void *);
int scePadRead(int handle, ps5_pad::RawReport *, int);
int scePadClose(int handle);
int scePadSetVibrationMode(int handle, int mode);
int scePadSetVibration(int handle, const uint8_t *large_small);
int scePadSetLightBar(int handle, const uint8_t *rgb_reserved);
int scePadResetLightBar(int handle);
int scePadSetMotionSensorState(int handle, bool enable);
int scePadSetTriggerEffect(int handle, const void *param);
}

namespace {
// ScePadTriggerEffectCommand / ScePadTriggerEffectParam (the layout Steamworks' isteamdualsense.h
// mirrors): a 4-byte mode, 4 bytes of padding, 48 bytes of parameters; two commands, L2 then R2.
struct TriggerCommand {
    int32_t mode;
    uint8_t padding[4];
    uint8_t data[48];
};
struct TriggerParam {
    uint8_t trigger_mask; // 0x01 L2, 0x02 R2
    uint8_t padding[7];
    TriggerCommand command[2];
};
static_assert(sizeof(TriggerParam) == 120, "ScePadTriggerEffectParam ABI");
ps5_pad::Bridge *active_bridge = nullptr;
} // namespace

namespace ps5_pad {
// The classic two-motor rumble, and the haptics: the vibration audio port drives the two actuators.
constexpr int kVibrationModeAdvanced = 1;
constexpr int kVibrationModeCompatible = 2;
std::atomic<uint64_t> haptics_until_usec{0};
constexpr float kGravity = 9.80665f;

// What Input may ask of the DualSense: rumble, light bar, motion sensors.
class Features final : public Input::JoypadFeatures {
    Bridge &bridge;
public:
    explicit Features(Bridge &b) : bridge(b) {}
    bool has_joy_vibration() const override { return true; }
    bool has_joy_light() const override { return true; }
    void set_joy_light(const Color &c) override { bridge.set_light(c.get_r8(), c.get_g8(), c.get_b8()); }
    bool has_joy_motion_sensors() const override { return true; }
    void set_joy_motion_sensors_enabled(bool enable) override { bridge.set_motion_enabled(enable); }
};

void Bridge::apply_vibration(uint8_t large, uint8_t small) {
    if (handle < 0) return;
    const uint8_t motors[2] = {large, small};
    scePadSetVibration(handle, motors);
    vibrating = large || small;
}

void Bridge::update_vibration() {
    Input *const input = Input::get_singleton();
    const uint64_t timestamp = input->get_joy_vibration_timestamp(0);
    const uint64_t now = OS::get_singleton()->get_ticks_usec();
    if (timestamp != vibration_timestamp) {
        vibration_timestamp = timestamp;
        // x is the weak (high frequency) motor, y the strong (low frequency) one.
        const Vector2 strength = input->get_joy_vibration_strength(0);
        const float duration = input->get_joy_vibration_duration(0);
        apply_vibration(uint8_t(CLAMP(strength.y, 0.0f, 1.0f) * 255.0f),
                        uint8_t(CLAMP(strength.x, 0.0f, 1.0f) * 255.0f));
        vibration_end_usec = duration > 0.0f ? now + uint64_t(duration * 1000000.0f) : 0;
    } else if (vibrating && vibration_end_usec && now >= vibration_end_usec) {
        apply_vibration(0, 0);
    }
}

void Bridge::set_light(uint8_t r, uint8_t g, uint8_t b) {
    if (handle < 0) return;
    const uint8_t color[4] = {r, g, b, 0};
    const int rc = scePadSetLightBar(handle, color);
    if (rc != 0) std::fprintf(stderr, "[GodotPS5 PAD] LIGHT_BAR status=0x%08x\n", unsigned(rc));
}

void Bridge::set_motion_enabled(bool enable) {
    motion_enabled = enable;
    if (handle >= 0) scePadSetMotionSensorState(handle, enable);
}

Bridge *Bridge::active() { return active_bridge; }

int Bridge::set_trigger_effect(int trigger, int mode, const uint8_t *data, int size) {
    if (handle < 0 || trigger < 0 || trigger > 1) return -1;
    TriggerParam param{};
    param.trigger_mask = uint8_t(1u << trigger);
    param.command[trigger].mode = mode;
    if (data && size > 0) std::memcpy(param.command[trigger].data, data, size < 48 ? size_t(size) : 48u);
    const int rc = scePadSetTriggerEffect(handle, &param);
    std::fprintf(stderr, "[GodotPS5 PAD] TRIGGER_EFFECT trigger=%d mode=%d status=0x%08x\n", trigger, mode, unsigned(rc));
    std::fflush(stderr);
    return rc;
}

void Bridge::initialize() {
    active_bridge = this;
    // Godot constructs its Input singleton before calling initialize_joypads.
    if (!Input::get_singleton()) return;
    const int user_init = sceUserServiceInitialize(nullptr);
    user_service_owned = user_init == 0;
    if (user_init != 0 && static_cast<uint32_t>(user_init) != 0x80960003u)
        std::fprintf(stderr, "[GodotPS5 PAD] USER_INIT status=0x%08x\n", unsigned(user_init));
    int rc = sceUserServiceGetInitialUser(&initial_user);
    if (rc != 0) {
        std::fprintf(stderr, "[GodotPS5 PAD] NO_USER status=0x%08x\n", unsigned(rc));
        initial_user = -1;
        return;
    }
    const int pad_init = scePadInit();
    std::fprintf(stderr, "[GodotPS5 PAD] SDK_INIT status=0x%08x user=%d\n",
                 unsigned(pad_init), initial_user);
    std::fflush(stderr);
    retry_ticks = 0;
}

void Bridge::poll() {
    Input *const input = Input::get_singleton();
    if (!input) return;
    if (handle < 0) {
        if (initial_user < 0) return;
        if (retry_ticks-- > 0) return;
        retry_ticks = 120; // Retry once in roughly two seconds at 60 fps.
        handle = scePadOpen(initial_user, 0, 0, nullptr);
        if (handle < 0) return;
        const int mode = scePadSetVibrationMode(handle, kVibrationModeCompatible);
        vibration_mode = kVibrationModeCompatible;
        std::fprintf(stderr, "[GodotPS5 PAD] PAD_OPEN handle=%d vibration_mode=0x%x\n", handle, unsigned(mode));
        if (motion_enabled) scePadSetMotionSensorState(handle, true);
        vibration_timestamp = 0;
        vibrating = false;
        std::fflush(stderr);
        connected = false;
        last_buttons = 0;
        std::memset(last_axes, 0, sizeof(last_axes));
    }

    {
        // Haptics while the "Haptics" bus plays, the motors (Input.start_joy_vibration) otherwise.
        const int want = OS::get_singleton()->get_ticks_usec() < haptics_until_usec.load(std::memory_order_relaxed)
                ? kVibrationModeAdvanced : kVibrationModeCompatible;
        if (want != vibration_mode) {
            const int rc = scePadSetVibrationMode(handle, want);
            std::fprintf(stderr, "[GodotPS5 PAD] VIBRATION_MODE %s rc=0x%x\n",
                         want == kVibrationModeAdvanced ? "haptics" : "motors", unsigned(rc));
            vibration_mode = want;
        }
    }

    RawReport samples[32]{};
    const int count = scePadRead(handle, samples, 32);
    if (count < 0) {
        if (connected) {
            input->joy_connection_changed(0, false, "DualSense");
            connected = false;
        }
        scePadClose(handle);
        handle = -1;
        retry_ticks = 120;
        std::fprintf(stderr, "[GodotPS5 PAD] PAD_READ_FAILED status=0x%08x\n", unsigned(count));
        return;
    }
    if (count > 32) return;
    for (int i = 0; i < count; ++i) {
        const RawReport &raw = samples[i];
        if (raw.connected == 0 || (raw.buttons & 0x80000000u)) {
            if (connected) {
                input->joy_connection_changed(0, false, "DualSense");
                connected = false;
                last_buttons = 0;
                std::fprintf(stderr, "[GodotPS5 PAD] DISCONNECTED_OR_INTERCEPTED\n");
            }
            continue;
        }
        if (!connected) {
            Dictionary info;
            info["mapping_handled"] = true;
            input->joy_connection_changed(0, true, "DualSense PS5", "ps5-dualsense", info);
            if (!features) features = new Features(*this);
            input->set_joy_motion_sensors_rate(0, 60.0f);
            input->set_joy_features(0, features);
            connected = true;
            last_buttons = 0;
            std::memset(last_axes, 0, sizeof(last_axes));
            std::fprintf(stderr, "[GodotPS5 PAD] CONNECTED dev=0\n");
        }
        for (const Mapping &map : kButtons) {
            const uint32_t changed = last_buttons ^ raw.buttons;
            if (changed & map.native_bit) {
                const bool down = (raw.buttons & map.native_bit) != 0;
                input->joy_button(0, static_cast<JoyButton>(map.godot_button), down);
                if (map.godot_button == 0) {
                    std::fprintf(stderr, "[GodotPS5 PAD] CROSS_%s\n", down ? "DOWN" : "UP");
                    std::fflush(stderr);
                }
            }
        }
        last_buttons = raw.buttons;
        const float axes[6] = {
            axis(raw.lx), axis(raw.ly), axis(raw.rx), axis(raw.ry),
            trigger(raw.l2), trigger(raw.r2)
        };
        for (int a = 0; a < 6; ++a) {
            if (axes[a] != last_axes[a]) {
                last_axes[a] = axes[a];
                input->joy_axis(0, static_cast<JoyAxis>(a), axes[a]);
            }
        }
        if (i == count - 1) {
            const int fingers = raw.touch_count > 2 ? 2 : raw.touch_count;
            if (fingers != touch_count)
                std::fprintf(stderr, "[GodotPS5 PAD] TOUCH fingers=%d x=%u y=%u\n", fingers,
                             unsigned(raw.touches[0].x), unsigned(raw.touches[0].y));
            touch_count = fingers;
            for (int t = 0; t < touch_count; ++t) {
                touches[t].id = raw.touches[t].id;
                touches[t].x = CLAMP(raw.touches[t].x / (kTouchpadWidth - 1.0f), 0.0f, 1.0f);
                touches[t].y = CLAMP(raw.touches[t].y / (kTouchpadHeight - 1.0f), 0.0f, 1.0f);
            }
        }
        if (motion_enabled && i == count - 1) {
            // Same convention as Godot's SDL driver: accelerometer in m/s^2 with gravity
            // reported as a positive reaction, gyroscope in rad/s.
            input->joy_motion_sensors(0,
                Vector3(-raw.acceleration[0], -raw.acceleration[1], -raw.acceleration[2]) * kGravity,
                Vector3(raw.angular_velocity[0], raw.angular_velocity[1], raw.angular_velocity[2]));
        }
    }
    if (connected) update_vibration();
}

void Bridge::shutdown() {
    if (connected && Input::get_singleton()) {
        Input::get_singleton()->joy_connection_changed(0, false, "DualSense");
    }
    connected = false;
    if (handle >= 0) {
        apply_vibration(0, 0);
        set_trigger_effect(0, 0, nullptr, 0);
        set_trigger_effect(1, 0, nullptr, 0);
        scePadResetLightBar(handle);
        scePadClose(handle);
        handle = -1;
    }
    if (user_service_owned) sceUserServiceTerminate();
    user_service_owned = false;
    delete features;
    features = nullptr;
}
} // namespace ps5_pad
