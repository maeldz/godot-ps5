// SPDX-License-Identifier: MIT
#pragma once
// The "PS5" singleton: system services with no engine-wide API.
//   PS5.get_user_name()   the signed-in user's name
//   PS5.get_user_id()     their user id, -1 without one
//   PS5.notify("text")    a system toast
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
};
