// SPDX-License-Identifier: MIT
#pragma once
// PS5 system services used by the platform: the signed-in user, system toasts and the
// system keyboard (sceImeDialog).
#include "core/string/ustring.h"

namespace ps5_native {

int initial_user();      // -1 when no user is signed in
String user_name();      // the initial user's name, empty when unknown
bool notify(const String &p_message); // a system toast; false when it could not be queued
String savedata_probe(); // experimental: tries the system save data, returns the log

// The system keyboard, one dialog at a time.
class Ime {
public:
    enum Type { TEXT, NUMBER, EMAIL, URL, PASSWORD, MULTILINE };
    enum Status { IDLE, RUNNING, ACCEPTED, CANCELED };

    // Opens the dialog over the game with p_text in it. False when the system refused.
    bool open(const String &p_text, Type p_type, int p_max_length, const String &p_title);
    // Call once a frame: RUNNING while it is up, then ACCEPTED (text()) or CANCELED once.
    Status poll();
    void close();
    bool is_open() const { return open_; }
    bool is_usable() const { return usable_; }
    String text() const { return text_; }

private:
    bool open_ = false;
    bool usable_ = true;
    char16_t buffer_[2049] = {};
    char16_t title_[128] = {};
    String text_;
};

} // namespace ps5_native
