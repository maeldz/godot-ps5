// SPDX-License-Identifier: MIT
#include "ps5_native.h"

#include <pthread.h>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cstddef>
#include <cstdarg>
#include <ctime>
#include <string>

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
// sceSystemService, laid out as on PS4 (OpenOrbis SystemService.h): the status is an event count and
// five flags in a 136-byte block; an event is its type followed by an 8 KiB parameter.
int sceSystemServiceGetStatus(void *status);
int sceSystemServiceReceiveEvent(void *event);
int sceSysmoduleLoadModule(uint16_t id);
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

SystemStatus system_status() {
    alignas(8) uint8_t raw[256] = {}; // larger than the 136-byte block, in case the PS5's grew
    SystemStatus st;
    if (sceSystemServiceGetStatus(raw) != 0) return st;
    int32_t events = 0;
    std::memcpy(&events, raw, sizeof(events));
    st.ok = true;
    st.pending_events = events;
    st.ui_overlaid = raw[4] != 0;
    st.background = raw[5] != 0;
    return st;
}

int32_t next_system_event() {
    alignas(8) static uint8_t raw[8192 + 256]; // main thread only
    std::memset(raw, 0, sizeof(raw));
    if (sceSystemServiceReceiveEvent(raw) != 0) return 0;
    int32_t type = 0;
    std::memcpy(&type, raw, sizeof(type));
    return type;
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

// A title gets only its standard modules at start-up: libSceImeDialog is loaded by id before the
// first call, or its imports stay at address 0 (as found by ProsperoWeb and the Stremio PS5 port).
static bool load_ime_module() {
    static int rc = 1;
    if (rc == 1) {
        rc = sceSysmoduleLoadModule(0x0096);
        std::fprintf(stderr, "[GodotPS5] IME_MODULE status=0x%08x\n", unsigned(rc));
        std::fflush(stderr);
    }
    return rc == 0;
}

bool Ime::open(const String &p_text, Type p_type, int p_max_length, const String &p_title) {
    if (open_) close();
    if (!load_ime_module()) {
        usable_ = false;
        return false;
    }
    const int stale = sceImeDialogGetStatus();
    if (stale != 0) sceImeDialogTerm(); // one dialog at a time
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
    std::fprintf(stderr, "[GodotPS5] IME_INIT user=0x%08x type=%d max=%d\n", unsigned(user), int(p_type), max_length);
    std::fflush(stderr);
    const int rc = sceImeDialogInit(&param, nullptr);
    std::fprintf(stderr, "[GodotPS5] IME_OPEN status=0x%08x\n", unsigned(rc));
    std::fflush(stderr);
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
    std::fflush(stderr);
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

// ---------------------------------------------------------------------------------------------
// Experimental: does the system save data (libSceSaveData) work for a homebrew title? Loads the
// library at run time, mounts a save of this title with the PS4 layout of the API, writes a file
// and reads it back. Every step is logged, flushed before each call.
extern "C" {
int sceKernelLoadStartModule(const char *path, size_t argc, const void *argv, uint32_t flags, void *opt, int *res);
int sceKernelDlsym(int handle, const char *symbol, void **address);
int sceKernelGetModuleList(int *handles, size_t count, size_t *actual);
int sceKernelGetModuleInfo(int handle, void *info);
int sceSysmoduleLoadModuleInternal(uint32_t id);
int sceSysmoduleGetModuleHandleInternal(uint32_t id, int *handle);
}

namespace {
struct SaveDirName { char data[32]; };
struct SaveMountPoint { char data[16]; };
struct SaveMount2 {          // SceSaveDataMount2
    int32_t user_id;
    int32_t pad0;
    const SaveDirName *dir_name;
    uint64_t blocks;         // 32 KiB blocks, at least 96
    uint32_t mount_mode;
    uint8_t reserved[32];
    int32_t pad1;
};
struct SaveMountResult {     // SceSaveDataMountResult
    SaveMountPoint mount_point;
    uint64_t required_blocks;
    uint32_t unused;
    uint32_t mount_status;
    uint8_t reserved[28];
    int32_t pad0;
};
struct SaveMount3 {          // SceSaveDataMount3 (PS5)
    int32_t user_id;
    int32_t pad0;
    const SaveDirName *dir_name;
    uint64_t blocks;
    uint64_t system_blocks;
    uint32_t mount_mode;
    int32_t pad1;
    int32_t resource;
    uint8_t reserved[32];
};
static_assert(sizeof(SaveMount2) == 0x40, "SceSaveDataMount2 ABI");
static_assert(sizeof(SaveMount3) == 0x50, "SceSaveDataMount3 ABI");
static_assert(sizeof(SaveMountResult) == 0x40, "SceSaveDataMountResult ABI");

struct ProbeLog {
    String text;
    void line(const char *fmt, ...) {
        char buf[512];
        va_list ap;
        va_start(ap, fmt);
        std::vsnprintf(buf, sizeof(buf), fmt, ap);
        va_end(ap);
        std::fprintf(stderr, "[GodotPS5 SAVEPROBE] %s\n", buf);
        std::fflush(stderr);
        text += String::utf8(buf) + "\n";
        FILE *f = std::fopen("/data/GodotPS5/savedata-probe.log", "a");
        if (f) {
            std::fprintf(f, "%s\n", buf);
            std::fclose(f);
        }
    }
};
} // namespace

// Imported through stubs/libSceSaveData.c; bound once the module is loaded by id.
extern "C" {
int sceSaveDataInitialize3(const void *);
int sceSaveDataMount2(const SaveMount2 *, SaveMountResult *);
int sceSaveDataMount3(const SaveMount3 *, SaveMountResult *);
int sceSaveDataUmount(const SaveMountPoint *);
}

namespace {
struct ModuleInfo {   // SceKernelModuleInfo, 352 bytes
    uint64_t size;
    char name[256];
    uint8_t rest[88];
};
static_assert(sizeof(ModuleInfo) == 352, "SceKernelModuleInfo ABI");

// Loads a system module by its internal id and returns its handle (by id, or by name in the list of
// loaded modules), or -1.
int load_internal_module(ProbeLog &log, uint32_t id, const char *name) {
    const int rc = sceSysmoduleLoadModuleInternal(id);
    int handle = -1;
    const int hrc = sceSysmoduleGetModuleHandleInternal(id, &handle);
    log.line("module %s id=0x%08x load=0x%08x handle_rc=0x%08x handle=0x%08x", name, id, unsigned(rc), unsigned(hrc), unsigned(handle));
    if (hrc == 0 && handle > 0) return handle;
    int handles[256];
    size_t count = 0;
    if (sceKernelGetModuleList(handles, 256, &count) != 0) return -1;
    for (size_t i = 0; i < count; ++i) {
        ModuleInfo info{};
        info.size = sizeof(info);
        if (sceKernelGetModuleInfo(handles[i], &info) != 0) continue;
        if (std::strstr(info.name, name)) {
            log.line("  found %s handle=0x%08x", info.name, unsigned(handles[i]));
            return handles[i];
        }
    }
    return -1;
}

[[maybe_unused]] void list_modules(ProbeLog &log) {
    int handles[256];
    size_t count = 0;
    const int rc = sceKernelGetModuleList(handles, 256, &count);
    String names;
    for (size_t i = 0; i < count; ++i) {
        ModuleInfo info{};
        info.size = sizeof(info);
        if (sceKernelGetModuleInfo(handles[i], &info) == 0) names += String::utf8(info.name) + " ";
    }
    log.line("modules rc=0x%08x count=%d: %s", unsigned(rc), int(count), names.utf8().get_data());
}
} // namespace

namespace ps5_native {

String savedata_probe() {
    ProbeLog log;
    const int user = initial_user();
    log.line("---- probe user=%d", user);
    const int module = load_internal_module(log, 0x8000000Fu, "libSceSaveData");
    if (module < 0 || user < 0) return log.text;
    const char *names[] = { "sceSaveDataInitialize", "sceSaveDataInitialize2", "sceSaveDataInitialize3",
                            "sceSaveDataMount", "sceSaveDataMount2", "sceSaveDataMount3", "sceSaveDataMount5",
                            "sceSaveDataUmount", "sceSaveDataUmount2" };
    // The sysmodule handle is not a kernel module handle: look the symbols up in every loaded
    // module whose name holds libSceSaveData.
    int save_handles[8];
    int save_count = 0;
    list_modules(log);
    for (const char *path : { "/system/common/lib/libSceSaveData.native.sprx", "/system/common/lib/libSceSaveData.sprx" }) {
        int res = 0;
        const int h = sceKernelLoadStartModule(path, 0, nullptr, 0, nullptr, &res);
        log.line("  load %s handle=0x%08x res=0x%08x", path, unsigned(h), unsigned(res));
        if (h > 0 && save_count < 8) save_handles[save_count++] = h;
    }
    {
        int handles[256];
        size_t count = 0;
        if (sceKernelGetModuleList(handles, 256, &count) == 0) {
            for (size_t i = 0; i < count && save_count < 8; ++i) {
                ModuleInfo info{};
                info.size = sizeof(info);
                if (sceKernelGetModuleInfo(handles[i], &info) == 0 && std::strstr(info.name, "SaveData")) {
                    log.line("  loaded %s handle=0x%08x", info.name, unsigned(handles[i]));
                    save_handles[save_count++] = handles[i];
                }
            }
        }
    }
    void *mount3_addr = nullptr;
    for (const char *n : names) {
        for (int h = 0; h < save_count; ++h) {
            void *addr = nullptr;
            const int drc = sceKernelDlsym(save_handles[h], n, &addr);
            log.line("  dlsym 0x%08x %s rc=0x%08x addr=%p", unsigned(save_handles[h]), n, unsigned(drc), addr);
            if (drc == 0 && addr && !mount3_addr && std::strcmp(n, "sceSaveDataMount3") == 0) mount3_addr = addr;
        }
    }
    uint8_t init_params[64] = {};
    const int init_null = sceSaveDataInitialize3(nullptr);
    log.line("  initialize3(null) rc=0x%08x", unsigned(init_null));
    log.line("  initialize3(zeroed) rc=0x%08x", unsigned(sceSaveDataInitialize3(init_params)));
    SaveDirName dir{};
    std::strncpy(dir.data, "GODOTPS5PROBE", sizeof(dir.data) - 1);
    // Mount modes: 0x22 rw|create2, 0x06 rw|create, 0x26 rw|create|create2, 0x02 rw (existing).
    const uint32_t modes[] = { 0x22u, 0x06u, 0x26u, 0x02u };
    const uint64_t blocks[] = { 96, 1024, 32768 };
    SaveMountResult r{};
    int rc = -1;
    for (const uint32_t mode : modes) {
        for (const uint64_t b : blocks) {
            SaveMount2 m{};
            m.user_id = user;
            m.dir_name = &dir;
            m.blocks = b;
            m.mount_mode = mode;
            r = SaveMountResult{};
            rc = sceSaveDataMount2(&m, &r);
            log.line("  mount2 mode=0x%02x blocks=%llu rc=0x%08x point=%.16s status=%u required=%llu", mode,
                     (unsigned long long)b, unsigned(rc), r.mount_point.data, r.mount_status,
                     (unsigned long long)r.required_blocks);
            if (rc == 0) break;
        }
        if (rc == 0) break;
    }
    if (rc != 0) {
        // The PS5 layout: Mount2 routes through Mount3, which takes system blocks and a resource id.
        using Mount3Fn = int (*)(const SaveMount3 *, SaveMountResult *);
        // Imported directly the call ends the process with no signal while the save service refuses
        // this process (initialize3(NULL) fails), so it is made only once that succeeds.
        const Mount3Fn mount3 = mount3_addr ? reinterpret_cast<Mount3Fn>(mount3_addr)
                                            : (init_null == 0 ? &sceSaveDataMount3 : nullptr);
        log.line("  mount3 at %p", mount3_addr);
        const uint64_t system_blocks[] = { ~0ull, 0 };   // -1: the default, required above SDK 5
        const uint32_t modes3[] = { 0x20u, 0x22u, 0x26u, 0x02u };
        for (int i = 0; mount3 && i < 4 && rc != 0; ++i) {
            for (const uint64_t b : blocks) {
                for (const uint64_t sb : system_blocks) {
                    SaveMount3 m{};
                    m.user_id = user;
                    m.dir_name = &dir;
                    m.blocks = b;
                    m.system_blocks = sb;
                    m.mount_mode = modes3[i];
                    r = SaveMountResult{};
                    log.line("  mount3 call mode=0x%02x blocks=%llu sys=%llu", modes3[i], (unsigned long long)b, (unsigned long long)sb);
                    rc = mount3(&m, &r);
                    log.line("  mount3 mode=0x%02x blocks=%llu sys=%llu rc=0x%08x point=%.16s status=%u required=%llu",
                             modes3[i], (unsigned long long)b, (unsigned long long)sb, unsigned(rc), r.mount_point.data,
                             r.mount_status, (unsigned long long)r.required_blocks);
                    if (rc == 0) break;
                }
                if (rc == 0) break;
            }
        }
    }
    if (rc != 0) return log.text;
    const std::string file = std::string(r.mount_point.data) + "/probe.txt";
    char prev[128] = {};
    if (FILE *f = std::fopen(file.c_str(), "r")) {
        std::fgets(prev, sizeof(prev), f);
        std::fclose(f);
    }
    log.line("  previous run: %s", prev[0] ? prev : "(no file)");
    if (FILE *f = std::fopen(file.c_str(), "w")) {
        std::fprintf(f, "written at %lld", (long long)std::time(nullptr));
        std::fclose(f);
    }
    char now[128] = {};
    if (FILE *f = std::fopen(file.c_str(), "r")) {
        std::fgets(now, sizeof(now), f);
        std::fclose(f);
    }
    log.line("  write+read: %s", now[0] ? now : "FAILED");
    log.line("  umount rc=0x%08x", unsigned(sceSaveDataUmount(&r.mount_point)));
    return log.text;
}

} // namespace ps5_native
