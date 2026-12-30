// SPDX-License-Identifier: MIT
#include "api.h"

#include "ps5_singleton.h"
#include "../ps5_native.h"

#include "core/config/engine.h"

static PS5 *ps5_singleton = nullptr;

void PS5::_bind_methods() {
    ClassDB::bind_method(D_METHOD("get_user_name"), &PS5::get_user_name);
    ClassDB::bind_method(D_METHOD("get_user_id"), &PS5::get_user_id);
    ClassDB::bind_method(D_METHOD("notify", "message"), &PS5::notify);
    ClassDB::bind_method(D_METHOD("savedata_probe"), &PS5::savedata_probe);
}

String PS5::get_user_name() const { return ps5_native::user_name(); }
int PS5::get_user_id() const { return ps5_native::initial_user(); }
bool PS5::notify(const String &p_message) { return ps5_native::notify(p_message); }
String PS5::savedata_probe() { return ps5_native::savedata_probe(); }

void register_ps5_api() {
    GDREGISTER_ABSTRACT_CLASS(PS5);
    ps5_singleton = memnew(PS5);
    Engine::get_singleton()->add_singleton(Engine::Singleton("PS5", ps5_singleton));
}

void unregister_ps5_api() {
    memdelete(ps5_singleton);
    ps5_singleton = nullptr;
}
