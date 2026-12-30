// SPDX-License-Identifier: MIT
#pragma once
// The "PS5" singleton: system services with no engine-wide API.
//   PS5.get_user_name()   the signed-in user's name
//   PS5.get_user_id()     their user id, -1 without one
//   PS5.notify("text")    a system toast
//   PS5.get_touchpad()    fingers on the DualSense touchpad: [{"id": int, "position": Vector2 0-1}]
//   PS5.trigger_*()       DualSense adaptive triggers (PS5.TRIGGER_L2 / TRIGGER_R2): positions 0-9
//                         along the travel, strengths and amplitudes 0-8
//   PS5.trigger_effect()  any trigger mode with its raw parameter bytes; returns the system's status
// The DualSense (vibration, light bar, motion) goes through Input and the system keyboard
// through LineEdit / DisplayServer.virtual_keyboard_show, as on other platforms.
#include "core/object/class_db.h"
#include "core/object/object.h"

class PS5 : public Object {
    GDCLASS(PS5, Object);

protected:
    static void _bind_methods();

public:
    String get_user_name() const;
    int get_user_id() const;
    bool notify(const String &p_message);
    String savedata_probe();

    Array get_touchpad() const;

    enum { TRIGGER_L2 = 0, TRIGGER_R2 = 1 };
    bool trigger_off(int p_trigger);
    // Resistance from `position` to the end of the travel.
    bool trigger_feedback(int p_trigger, int p_position, int p_strength);
    // A gun trigger: resistance between start (2-7) and end (start+1 - 8), then it gives way.
    bool trigger_weapon(int p_trigger, int p_start, int p_end, int p_strength);
    // The trigger vibrates from `position` on, `frequency` in Hz.
    bool trigger_vibration(int p_trigger, int p_position, int p_amplitude, int p_frequency);
    // Resistance from start to end. The console refuses the real slope mode: feedback from start, at the
    // mean strength.
    bool trigger_slope(int p_trigger, int p_start, int p_end, int p_start_strength, int p_end_strength);
    // One strength per position, 10 values. The console refuses this mode: feedback from the first
    // non-zero position, at the mean strength.
    bool trigger_feedback_zones(int p_trigger, const PackedByteArray &p_strengths);
    // Any ScePadTriggerEffect mode with its parameter bytes (up to 48), as the system takes them; returns
    // the system's status (0 on success, -1 without a pad).
    int trigger_effect(int p_trigger, int p_mode, const PackedByteArray &p_params);
};
