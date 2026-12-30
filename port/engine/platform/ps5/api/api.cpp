// SPDX-License-Identifier: MIT
#include "api.h"

#include "ps5_singleton.h"
#include "../ps5_native.h"
#include "../pad_ps5.h"

#include "core/config/engine.h"

static PS5 *ps5_singleton = nullptr;

void PS5::_bind_methods() {
    ClassDB::bind_method(D_METHOD("get_user_name"), &PS5::get_user_name);
    ClassDB::bind_method(D_METHOD("get_user_id"), &PS5::get_user_id);
    ClassDB::bind_method(D_METHOD("notify", "message"), &PS5::notify);
    ClassDB::bind_method(D_METHOD("savedata_probe"), &PS5::savedata_probe);
    ClassDB::bind_method(D_METHOD("get_touchpad"), &PS5::get_touchpad);
    ClassDB::bind_integer_constant(get_class_static(), StringName(), "TRIGGER_L2", TRIGGER_L2);
    ClassDB::bind_integer_constant(get_class_static(), StringName(), "TRIGGER_R2", TRIGGER_R2);
    ClassDB::bind_method(D_METHOD("trigger_off", "trigger"), &PS5::trigger_off);
    ClassDB::bind_method(D_METHOD("trigger_feedback", "trigger", "position", "strength"), &PS5::trigger_feedback);
    ClassDB::bind_method(D_METHOD("trigger_weapon", "trigger", "start", "end", "strength"), &PS5::trigger_weapon);
    ClassDB::bind_method(D_METHOD("trigger_vibration", "trigger", "position", "amplitude", "frequency"), &PS5::trigger_vibration);
    ClassDB::bind_method(D_METHOD("trigger_slope", "trigger", "start", "end", "start_strength", "end_strength"), &PS5::trigger_slope);
    ClassDB::bind_method(D_METHOD("trigger_feedback_zones", "trigger", "strengths"), &PS5::trigger_feedback_zones);
    ClassDB::bind_method(D_METHOD("trigger_effect", "trigger", "mode", "params"), &PS5::trigger_effect);
}

String PS5::get_user_name() const { return ps5_native::user_name(); }
int PS5::get_user_id() const { return ps5_native::initial_user(); }
bool PS5::notify(const String &p_message) { return ps5_native::notify(p_message); }
String PS5::savedata_probe() {
    // Also: which trigger effect modes the console takes, on each trigger (logged by the pad).
    if (ps5_pad::Bridge *pad = ps5_pad::Bridge::active()) {
        const uint8_t params[6][10] = { {}, { 3, 6 }, { 3, 6, 8 }, { 3, 6, 40 }, { 0, 1, 2, 3, 4, 5, 6, 7, 8, 8 }, { 1, 8, 1, 8 } };
        for (int trigger = 0; trigger < 2; ++trigger)
            for (int mode = 0; mode < 6; ++mode)
                pad->set_trigger_effect(trigger, mode, params[mode], 10);
        pad->set_trigger_effect(0, 0, nullptr, 0);
        pad->set_trigger_effect(1, 2, params[2], 3);
    }
    return ps5_native::savedata_probe();
}

Array PS5::get_touchpad() const {
    Array out;
    const ps5_pad::Bridge *pad = ps5_pad::Bridge::active();
    if (!pad) return out;
    for (int t = 0; t < pad->touch_count; ++t) {
        Dictionary d;
        d["id"] = pad->touches[t].id;
        d["position"] = Vector2(pad->touches[t].x, pad->touches[t].y);
        out.push_back(d);
    }
    return out;
}

// ScePadTriggerEffectMode values.
enum { MODE_OFF, MODE_FEEDBACK, MODE_WEAPON, MODE_VIBRATION };

static bool set_trigger(int p_trigger, int p_mode, std::initializer_list<int> p_bytes) {
    ps5_pad::Bridge *pad = ps5_pad::Bridge::active();
    ERR_FAIL_COND_V_MSG(p_trigger != 0 && p_trigger != 1, false, "trigger is PS5.TRIGGER_L2 or PS5.TRIGGER_R2.");
    if (!pad) return false;
    uint8_t data[48] = {};
    int n = 0;
    for (const int b : p_bytes) data[n++] = uint8_t(CLAMP(b, 0, 255));
    return pad->set_trigger_effect(p_trigger, p_mode, data, n) == 0;
}

bool PS5::trigger_off(int p_trigger) { return set_trigger(p_trigger, MODE_OFF, {}); }
bool PS5::trigger_feedback(int p_trigger, int p_position, int p_strength) {
    return set_trigger(p_trigger, MODE_FEEDBACK, { CLAMP(p_position, 0, 9), CLAMP(p_strength, 0, 8) });
}
bool PS5::trigger_weapon(int p_trigger, int p_start, int p_end, int p_strength) {
    const int start = CLAMP(p_start, 2, 7);
    return set_trigger(p_trigger, MODE_WEAPON, { start, CLAMP(p_end, start + 1, 8), CLAMP(p_strength, 0, 8) });
}
bool PS5::trigger_vibration(int p_trigger, int p_position, int p_amplitude, int p_frequency) {
    return set_trigger(p_trigger, MODE_VIBRATION, { CLAMP(p_position, 0, 9), CLAMP(p_amplitude, 0, 8), CLAMP(p_frequency, 0, 255) });
}
// The console takes modes 0-3 only (off, feedback, weapon, vibration); multi-position feedback (4) and
// slope feedback (5) return 0x80920001 on both triggers. These two approximate with feedback mode.
bool PS5::trigger_slope(int p_trigger, int p_start, int p_end, int p_start_strength, int p_end_strength) {
    const int start = CLAMP(p_start, 0, 9);
    const int strength = CLAMP((p_start_strength + p_end_strength + 1) / 2, 1, 8);
    return set_trigger(p_trigger, MODE_FEEDBACK, { start, strength });
}
bool PS5::trigger_feedback_zones(int p_trigger, const PackedByteArray &p_strengths) {
    ERR_FAIL_COND_V_MSG(p_strengths.size() != 10, false, "trigger_feedback_zones takes 10 strengths.");
    int first = -1, sum = 0, n = 0;
    for (int i = 0; i < 10; ++i) {
        const int v = MIN(int(p_strengths[i]), 8);
        if (v > 0) {
            if (first < 0) first = i;
            sum += v;
            ++n;
        }
    }
    if (first < 0) return trigger_off(p_trigger);
    return set_trigger(p_trigger, MODE_FEEDBACK, { first, (sum + n / 2) / n });
}

int PS5::trigger_effect(int p_trigger, int p_mode, const PackedByteArray &p_params) {
    ERR_FAIL_COND_V_MSG(p_trigger != 0 && p_trigger != 1, -1, "trigger is PS5.TRIGGER_L2 or PS5.TRIGGER_R2.");
    ps5_pad::Bridge *pad = ps5_pad::Bridge::active();
    if (!pad) return -1;
    uint8_t data[48] = {};
    const int n = MIN(int(p_params.size()), 48);
    for (int i = 0; i < n; ++i) data[i] = p_params[i];
    return pad->set_trigger_effect(p_trigger, p_mode, data, n);
}

void register_ps5_api() {
    GDREGISTER_ABSTRACT_CLASS(PS5);
    ps5_singleton = memnew(PS5);
    Engine::get_singleton()->add_singleton(Engine::Singleton("PS5", ps5_singleton));
}

void unregister_ps5_api() {
    memdelete(ps5_singleton);
    ps5_singleton = nullptr;
}
