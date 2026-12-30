// SPDX-License-Identifier: MIT
#include "ps5_native.h"

#include <pthread.h>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cstddef>

extern "C" {
int sceUserServiceInitialize(const void *);
int sceUserServiceGetInitialUser(int *);
int sceUserServiceGetUserName(int user, char *name, size_t size);

// The plain system toast every PS5 payload uses.
struct Ps5NotifyRequest {
    char reserved[45];
    char message[3075];
};
int sceKernelSendNotificationRequest(int, Ps5NotifyRequest *, size_t, int);

// sceImeDialog, laid out as on PS4 (OpenOrbis ImeDialog.h).
struct Ps5ImeDialogParam {
    int32_t user_id;
    int32_t type;
    uint64_t supported_languages; // 0: all
    int32_t enter_label;
    int32_t input_method;
    void *filter;
    uint32_t option;
    uint32_t max_text_length;
    char16_t *input_text_buffer;
    float pos_x, pos_y;
    int32_t horizontal_alignment, vertical_alignment;
    const char16_t *placeholder;
    const char16_t *title;
    int8_t reserved[16];
};
struct Ps5ImeDialogResult {
    int32_t end_status; // 0 OK, 1 canceled, 2 aborted
    uint8_t reserved[12];
};
int sceImeDialogInit(const Ps5ImeDialogParam *, void *extended);
int sceImeDialogGetStatus();
int sceImeDialogGetResult(Ps5ImeDialogResult *);
int sceImeDialogTerm();
int sceImeDialogAbort();
}
static_assert(offsetof(Ps5ImeDialogParam, filter) == 24, "sceImeDialog param ABI");
static_assert(offsetof(Ps5ImeDialogParam, input_text_buffer) == 40, "sceImeDialog param ABI");
static_assert(offsetof(Ps5ImeDialogParam, title) == 72, "sceImeDialog param ABI");
static_assert(sizeof(Ps5ImeDialogParam) == 96, "sceImeDialog param ABI");

namespace ps5_native {

int initial_user() {
    static int user = -2;
    if (user == -2) {
        sceUserServiceInitialize(nullptr); // already initialized by the pad: harmless
        if (sceUserServiceGetInitialUser(&user) != 0) user = -1;
    }
    return user;
}

String user_name() {
    const int user = initial_user();
    if (user < 0) return String();
    char name[64] = {};
    if (sceUserServiceGetUserName(user, name, sizeof(name)) != 0) return String();
    return String::utf8(name);
}

static void *send_toast(void *p_request) {
    // The request can block for a while: never on the main thread.
    Ps5NotifyRequest *request = static_cast<Ps5NotifyRequest *>(p_request);
    const int rc = sceKernelSendNotificationRequest(0, request, sizeof(*request), 0);
    if (rc != 0) std::fprintf(stderr, "[GodotPS5] NOTIFY status=0x%08x\n", unsigned(rc));
    std::free(request);
    return nullptr;
}

bool notify(const String &p_message) {
    Ps5NotifyRequest *request = static_cast<Ps5NotifyRequest *>(std::calloc(1, sizeof(Ps5NotifyRequest)));
    if (!request) return false;
    const CharString utf8 = p_message.utf8();
    std::strncpy(request->message, utf8.get_data(), sizeof(request->message) - 1);
    pthread_t thread;
    pthread_attr_t attr;
    pthread_attr_init(&attr);
    pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED);
    const int rc = pthread_create(&thread, &attr, send_toast, request);
    pthread_attr_destroy(&attr);
    if (rc != 0) {
        std::free(request);
        return false;
    }
    return true;
}

static void copy_utf16(const String &p_text, char16_t *p_out, size_t p_capacity) {
    const Char16String utf16 = p_text.utf16();
    size_t n = 0;
    for (; n + 1 < p_capacity && n < size_t(utf16.length()); ++n) p_out[n] = utf16[n];
    p_out[n] = 0;
}

bool Ime::open(const String &p_text, Type p_type, int p_max_length, const String &p_title) {
    if (open_) close();
    const int user = initial_user();
    if (user < 0) return false;
    const int max_length = (p_max_length > 0 && p_max_length < 2048) ? p_max_length : 2048;
    copy_utf16(p_text, buffer_, size_t(max_length) + 1);
    copy_utf16(p_title, title_, sizeof(title_) / sizeof(title_[0]));

    Ps5ImeDialogParam param{};
    param.user_id = user;
    // 0 default, 2 URL, 3 mail, 4 number.
    param.type = p_type == NUMBER ? 4 : p_type == EMAIL ? 3 : p_type == URL ? 2 : 0;
    param.enter_label = 0;
    // 0x01 multiline, 0x04 password.
    param.option = p_type == MULTILINE ? 0x01u : p_type == PASSWORD ? 0x04u : 0u;
    param.max_text_length = uint32_t(max_length);
    param.input_text_buffer = buffer_;
    param.pos_x = 960.0f;
    param.pos_y = 540.0f;
    param.horizontal_alignment = 1; // centre
    param.vertical_alignment = 1;
    param.title = title_[0] ? title_ : nullptr;
    const int rc = sceImeDialogInit(&param, nullptr);
    std::fprintf(stderr, "[GodotPS5] IME_OPEN status=0x%08x type=%d max=%d\n", unsigned(rc), int(p_type), max_length);
    if (rc != 0) {
        usable_ = false; // the game falls back to its own keyboard
        return false;
    }
    open_ = true;
    return true;
}

Ime::Status Ime::poll() {
    if (!open_) return IDLE;
    const int status = sceImeDialogGetStatus();
    if (status == 1) return RUNNING; // running
    if (status != 2) {               // none: closed under us
        close();
        return CANCELED;
    }
    Ps5ImeDialogResult result{};
    const int rc = sceImeDialogGetResult(&result);
    const bool accepted = rc == 0 && result.end_status == 0;
    if (accepted) text_ = String::utf16(buffer_);
    std::fprintf(stderr, "[GodotPS5] IME_RESULT status=0x%08x end=%d\n", unsigned(rc), int(result.end_status));
    close();
    return accepted ? ACCEPTED : CANCELED;
}

void Ime::close() {
    if (!open_) return;
    if (sceImeDialogGetStatus() == 1) sceImeDialogAbort();
    sceImeDialogTerm();
    open_ = false;
}

} // namespace ps5_native
