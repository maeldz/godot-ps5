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
}

String PS5::get_user_name() const { return ps5_native::user_name(); }
int PS5::get_user_id() const { return ps5_native::initial_user(); }
bool PS5::notify(const String &p_message) { return ps5_native::notify(p_message); }
String PS5::savedata_probe() { return ps5_native::savedata_probe(); }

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
enum { MODE_OFF, MODE_FEEDBACK, MODE_WEAPON, MODE_VIBRATION, MODE_ZONES, MODE_SLOPE };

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
bool PS5::trigger_slope(int p_trigger, int p_start, int p_end, int p_start_strength, int p_end_strength) {
    const int start = CLAMP(p_start, 0, 8);
    return set_trigger(p_trigger, MODE_SLOPE, { start, CLAMP(p_end, start + 1, 9), CLAMP(p_start_strength, 1, 8), CLAMP(p_end_strength, 1, 8) });
}
bool PS5::trigger_feedback_zones(int p_trigger, const PackedByteArray &p_strengths) {
    ERR_FAIL_COND_V_MSG(p_strengths.size() != 10, false, "trigger_feedback_zones takes 10 strengths.");
    const uint8_t *s = p_strengths.ptr();
    return set_trigger(p_trigger, MODE_ZONES, { s[0], s[1], s[2], s[3], s[4], s[5], s[6], s[7], s[8], s[9] });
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
