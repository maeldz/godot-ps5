// SPDX-License-Identifier: MIT
#pragma once
#include <atomic>
#include <cstdint>
#include <cstddef>

// Independent PS5 controller protocol adapter. Pure mapping lives here so
// host CI can verify behavior without PS5 SDK headers or runtime imports.
namespace ps5_pad {
struct Sample {
    uint32_t buttons = 0;
    uint8_t lx = 128, ly = 128, rx = 128, ry = 128;
    uint8_t l2 = 0, r2 = 0;
    bool connected = false;
};
struct Mapping {
    uint32_t native_bit;
    int godot_button;
};
constexpr Mapping kButtons[] = {
    {0x00004000u, 0},  // Cross = Godot A
    {0x00002000u, 1},  // Circle = B
    {0x00008000u, 2},  // Square = X
    {0x00001000u, 3},  // Triangle = Y
    {0x00000008u, 6},  // Options = START
    {0x00000002u, 7},  // L3
    {0x00000004u, 8},  // R3
    {0x00000400u, 9},  // L1
    {0x00000800u, 10}, // R1
    {0x00000010u, 11}, // Up
    {0x00000040u, 12}, // Down
    {0x00000080u, 13}, // Left
    {0x00000020u, 14}, // Right
    {0x00100000u, 20}, // Touchpad click
};
inline float axis(uint8_t value, bool flip = false) {
    const float v = (static_cast<float>(value) - 127.5f) / 127.5f;
    const float out = flip ? -v : v;
    return (out > -0.12f && out < 0.12f) ? 0.0f :
        (out < -1.0f ? -1.0f : out > 1.0f ? 1.0f : out);
}
inline float trigger(uint8_t value) { return static_cast<float>(value) / 255.0f; }
struct RawReport {
    uint32_t buttons;
    uint8_t lx, ly, rx, ry, l2, r2;
    uint8_t pad0[2];
    float orientation[4];   // quaternion x, y, z, w
    float acceleration[3];  // in g
    float angular_velocity[3]; // rad/s
    // ScePadTouchData: number of fingers, then up to two touches (x, y, id).
    uint8_t touch_count;
    uint8_t touch_reserved[7];
    struct Touch {
        uint16_t x, y;
        uint8_t id;
        uint8_t reserved[3];
    } touches[2];
    int32_t connected;
    uint64_t timestamp_us;
    uint8_t extension[16];
    uint8_t connected_count;
    uint8_t tail[15];
};
static_assert(sizeof(RawReport) == 120, "scePadRead raw sample ABI changed");
static_assert(offsetof(RawReport, connected) == 0x4c, "PS5 pad status alignment mismatch");
static_assert(offsetof(RawReport, timestamp_us) == 0x50, "PS5 pad timestamp ABI mismatch");
static_assert(offsetof(RawReport, acceleration) == 0x1c, "PS5 pad motion ABI mismatch");
static_assert(offsetof(RawReport, angular_velocity) == 0x28, "PS5 pad motion ABI mismatch");
static_assert(offsetof(RawReport, touches) == 0x3c, "PS5 pad touch ABI mismatch");

// The DualSense touchpad reports 1920 x 1080 (x 0-1919, y 0-1079).
constexpr float kTouchpadWidth = 1920.0f;
constexpr float kTouchpadHeight = 1080.0f;
struct TouchPoint {
    int id = 0;
    float x = 0.0f, y = 0.0f; // 0-1 across the pad
};

class Features;

// Until when (OS ticks, usec) the "Haptics" bus carries a signal: the audio thread sets it, and the pad
// holds the DualSense in its haptics mode until then (Bridge::poll).
extern std::atomic<uint64_t> haptics_until_usec;

class Bridge {
    int handle = -1;
    int vibration_mode = -1; // as last set on the pad
    int initial_user = -1;
    int retry_ticks = 0;
    bool user_service_owned = false;
    bool connected = false;
    uint32_t last_buttons = 0;
    float last_axes[6] = {0};
    Features *features = nullptr;
    // Vibration requested through Input.start_joy_vibration().
    uint64_t vibration_timestamp = 0;
    uint64_t vibration_end_usec = 0;
    bool vibrating = false;
    bool motion_enabled = false;
    void apply_vibration(uint8_t large, uint8_t small);
    void update_vibration();
public:
    void initialize();
    void poll();
    void shutdown();
    // Called by Input through Features.
    void set_light(uint8_t r, uint8_t g, uint8_t b);
    void set_motion_enabled(bool enable);
    // Adaptive trigger effect: trigger 0 = L2, 1 = R2; mode and the 48 parameter bytes of
    // ScePadTriggerEffectCommand. Returns the scePadSetTriggerEffect status (-1 without a pad).
    int set_trigger_effect(int trigger, int mode, const uint8_t *data, int size);
    int user() const { return initial_user; }
    // Fingers on the touchpad in the last report (0 to 2).
    int touch_count = 0;
    TouchPoint touches[2];
    static Bridge *active();
};
} // namespace ps5_pad
