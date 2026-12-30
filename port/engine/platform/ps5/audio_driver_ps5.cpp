// SPDX-License-Identifier: MIT
// Upstream Godot 4.7.2 PCM mixer -> PS5 homebrew AudioOut.
// Native audio output API has no DRM/media decode dependency.
// Requires libSceAudioOut.so import stub from public ps5-payload-sdk.
// Header signatures follow the tested PS5 SDK audio probe; no binary blobs.
#include "audio_driver_ps5.h"
#include "pad_ps5.h"
#include "core/os/os.h"
#include "core/string/print_string.h"
#include <cstdint>
#include <cstring>

// PS5 user-service AudioOut ABI: user_id, type, index, frames, sample_rate, format.
// See ps5_sdk_audio_open_default() in Rufidj/PS5_DEV_HOMEBREW.
extern "C" {
int sceAudioOutInit(void);
int sceAudioOutOpen(int user_id, int type, int index, unsigned int buffer_frames,
                    unsigned int sample_rate, unsigned int sample_format);
int sceAudioOutOutput(int handle, const void *interleaved_pcm);
int sceAudioOutClose(int handle);
// Imported through stubs/libSceAudioIn.c; bound once the module is loaded by id.
int sceAudioInOpen(int user_id, unsigned int type, unsigned int index, unsigned int frames,
                   unsigned int sample_rate, unsigned int format);
int sceAudioInInput(int handle, void *pcm);
int sceAudioInClose(int handle);
int sceSysmoduleLoadModuleInternal(unsigned int id);
int sceUserServiceGetInitialUser(int *user);
}

namespace {
constexpr int PORT_PAD_SPEAKER = 4;  // SCE_AUDIO_OUT_PORT_TYPE_PADSPK
constexpr int FORMAT_S16_MONO = 0;
constexpr const char *PAD_SPEAKER_BUS = "PadSpeaker";
constexpr int PORT_PAD_VIBRATION = 10; // the DualSense's vibration audio port (haptics)
constexpr int FORMAT_S16_STEREO_ = 1;
constexpr const char *HAPTICS_BUS = "Haptics";
constexpr uint64_t HAPTICS_HOLD_USEC = 300000; // stay in haptics mode this long after the last signal

// A bus muted on the TV whose output an AudioEffectCapture collects (created when the project has none).
Ref<AudioEffectCapture> capture_bus(const char *p_name, int &r_bus) {
    AudioServer *server = AudioServer::get_singleton();
    r_bus = server->get_bus_index(p_name);
    if (r_bus < 0) {
        server->add_bus();
        r_bus = server->get_bus_count() - 1;
        server->set_bus_name(r_bus, p_name);
    }
    // Effects run before the bus volume: a muted bus is still captured, and stays off the TV.
    server->set_bus_mute(r_bus, true);
    for (int i = 0; i < server->get_bus_effect_count(r_bus); ++i) {
        Ref<AudioEffectCapture> c = server->get_bus_effect(r_bus, i);
        if (c.is_valid()) return c;
    }
    Ref<AudioEffectCapture> c;
    c.instantiate();
    c->set_buffer_length(0.1f);
    server->add_bus_effect(r_bus, c);
    return c;
}
}

Error AudioDriverPS5::init() {
    if (handle >= 0) {
        return OK;
    }
    constexpr int USER_MAIN = 0xff;
    constexpr int PORT_MAIN = 0;
    constexpr int PORT_INDEX = 0;
    constexpr int FORMAT_S16_STEREO = 1;

    const int init_result = sceAudioOutInit();
    print_line(vformat("GODOT_PS5_M11C_AUDIOOUT_INIT rc=%d", init_result));
    if (init_result < 0) {
        return ERR_CANT_OPEN;
    }
    handle = sceAudioOutOpen(USER_MAIN, PORT_MAIN, PORT_INDEX, BLOCK_FRAMES,
                             MIX_RATE, FORMAT_S16_STEREO);
    print_line(vformat("GODOT_PS5_M11C_AUDIOOUT_OPEN handle=%d", handle));
    if (handle < 0) {
        handle = -1;
        return ERR_CANT_OPEN;
    }
    godot_samples.resize(BLOCK_FRAMES * CHANNELS);
    output_samples.resize(BLOCK_FRAMES * CHANNELS);
    delivered = 0;
    failures = 0;
    exiting.clear();
    running.clear();
    // Godot 4.7.2 Thread::start returns Thread::ID (nonzero on success),
    // NOT Godot Error/OK (zero). v0.1.5 misclassified a working worker
    // as ERR_CANT_CREATE and closed AudioOut under the still-running thread.
    thread.start(&AudioDriverPS5::thread_main, this);
    if (!thread.is_started()) {
        print_line("GODOT_PS5_M11D_AUDIOOUT_THREAD_START_FAIL");
        sceAudioOutClose(handle);
        handle = -1;
        return ERR_CANT_CREATE;
    }
    print_line("GODOT_PS5_M11D_AUDIOOUT_THREAD_STARTED");
    print_line("GODOT_PS5_M11C_AUDIOOUT_READY rate=48000 channels=2 frames=256");
    return OK;
}

void AudioDriverPS5::start() {
    if (handle >= 0) {
        running.set();
        print_line("GODOT_PS5_M11C_AUDIOOUT_START");
    }
}

void AudioDriverPS5::thread_main(void *userdata) {
    auto *driver = static_cast<AudioDriverPS5 *>(userdata);
    // Output() is a blocking ~5.3 ms PS5 kernel operation. Never call it
    // while holding Godot's mixer mutex: otherwise scene updates can hang.
    while (!driver->exiting.is_set()) {
        driver->lock();
        if (driver->running.is_set()) {
            driver->audio_server_process(BLOCK_FRAMES, driver->godot_samples.ptrw());
            for (int i = 0; i < BLOCK_FRAMES * CHANNELS; i++) {
                // Godot mixer uses signed 32-bit fixed-point; S16=top 16 bits.
                const int32_t sample = driver->godot_samples[i] >> 16;
                driver->output_samples.write[i] = static_cast<int16_t>(sample);
            }
        } else {
            std::memset(driver->output_samples.ptrw(), 0,
                        BLOCK_FRAMES * CHANNELS * sizeof(int16_t));
        }
        driver->unlock();

        const int rc = sceAudioOutOutput(driver->handle, driver->output_samples.ptr());
        if (rc < 0) {
            driver->failures++;
            if (driver->failures <= 6 || driver->failures % 512 == 0) {
                print_line(vformat("GODOT_PS5_M11D_AUDIOOUT_OUTPUT_ERROR rc=%d failures=%d",
                                   rc, static_cast<int64_t>(driver->failures)));
            }
            // Prevent fast loop if output did not block. Do not fake success.
            OS::get_singleton()->delay_usec(2000);
            if (driver->failures >= 256) {
                print_line("GODOT_PS5_M11C_AUDIOOUT_FATAL_STOP");
                driver->exiting.set();
            }
        } else {
            driver->delivered++;
            if (driver->delivered == 1 || driver->delivered % 2048 == 0) {
                print_line(vformat("GODOT_PS5_M11D_AUDIOOUT_OUTPUT_OK blocks=%d",
                                   static_cast<int64_t>(driver->delivered)));
            }
        }
    }
}

void AudioDriverPS5::setup_pad_speaker(int p_user) {
    if (speaker_thread.is_started() || p_user < 0) return;
    int bus = -1;
    speaker_capture = capture_bus(PAD_SPEAKER_BUS, bus);
    speaker_handle = sceAudioOutOpen(p_user, PORT_PAD_SPEAKER, 0, BLOCK_FRAMES, MIX_RATE, FORMAT_S16_MONO);
    print_line(vformat("GODOT_PS5_PAD_SPEAKER_OPEN user=0x%x handle=%d bus=%d", p_user, speaker_handle, bus));
    if (speaker_handle < 0) {
        speaker_handle = -1;
        return;
    }
    speaker_thread.start(&AudioDriverPS5::speaker_main, this);
}

void AudioDriverPS5::speaker_main(void *userdata) {
    auto *driver = static_cast<AudioDriverPS5 *>(userdata);
    int16_t mono[BLOCK_FRAMES];
    while (!driver->exiting.is_set()) {
        const Ref<AudioEffectCapture> &capture = driver->speaker_capture;
        if (capture.is_valid() && capture->get_frames_available() >= BLOCK_FRAMES) {
            const PackedVector2Array frames = capture->get_buffer(BLOCK_FRAMES);
            for (int i = 0; i < BLOCK_FRAMES; ++i) {
                const float v = CLAMP((frames[i].x + frames[i].y) * 0.5f, -1.0f, 1.0f);
                mono[i] = int16_t(v * 32767.0f);
            }
        } else {
            std::memset(mono, 0, sizeof(mono));
        }
        // Blocks for one block of audio: the pad paces this thread.
        if (sceAudioOutOutput(driver->speaker_handle, mono) < 0) OS::get_singleton()->delay_usec(5000);
    }
}

void AudioDriverPS5::setup_pad_haptics(int p_user) {
    if (haptics_thread.is_started() || p_user < 0) return;
    int bus = -1;
    haptics_capture = capture_bus(HAPTICS_BUS, bus);
    haptics_handle = sceAudioOutOpen(p_user, PORT_PAD_VIBRATION, 0, BLOCK_FRAMES, MIX_RATE, FORMAT_S16_STEREO_);
    print_line(vformat("GODOT_PS5_PAD_HAPTICS_OPEN user=0x%x handle=%d bus=%d", p_user, haptics_handle, bus));
    if (haptics_handle < 0) {
        haptics_handle = -1;
        return;
    }
    haptics_thread.start(&AudioDriverPS5::haptics_main, this);
}

void AudioDriverPS5::haptics_main(void *userdata) {
    auto *driver = static_cast<AudioDriverPS5 *>(userdata);
    int16_t stereo[BLOCK_FRAMES * 2];
    while (!driver->exiting.is_set()) {
        const Ref<AudioEffectCapture> &capture = driver->haptics_capture;
        float peak = 0.0f;
        if (capture.is_valid() && capture->get_frames_available() >= BLOCK_FRAMES) {
            const PackedVector2Array frames = capture->get_buffer(BLOCK_FRAMES);
            for (int i = 0; i < BLOCK_FRAMES; ++i) {
                const float l = CLAMP(frames[i].x, -1.0f, 1.0f), r = CLAMP(frames[i].y, -1.0f, 1.0f);
                peak = MAX(peak, MAX(Math::abs(l), Math::abs(r)));
                stereo[i * 2] = int16_t(l * 32767.0f);
                stereo[i * 2 + 1] = int16_t(r * 32767.0f);
            }
        } else {
            std::memset(stereo, 0, sizeof(stereo));
        }
        if (peak > 0.001f) {
            ps5_pad::haptics_until_usec.store(OS::get_singleton()->get_ticks_usec() + HAPTICS_HOLD_USEC,
                                              std::memory_order_relaxed);
        }
        // Blocks for one block of audio: the pad paces this thread.
        if (sceAudioOutOutput(driver->haptics_handle, stereo) < 0) OS::get_singleton()->delay_usec(5000);
    }
}

Error AudioDriverPS5::input_start() {
    if (mic_handle >= 0) return OK;
    static int module = 1;
    if (module == 1) {
        module = sceSysmoduleLoadModuleInternal(0x80000002u); // libSceAudioIn
        print_line(vformat("GODOT_PS5_MIC_MODULE rc=0x%x", module));
    }
    if (module != 0) return ERR_UNAVAILABLE;
    int user = -1;
    sceUserServiceGetInitialUser(&user);
    // Type 0 is voice chat at 16 kHz; type 1 general input at 48 kHz.
    const struct { unsigned type, rate; } tries[] = { { 1, 48000 }, { 0, 16000 } };
    for (const auto &t : tries) {
        mic_handle = sceAudioInOpen(user, t.type, 0, BLOCK_FRAMES, t.rate, FORMAT_S16_MONO);
        print_line(vformat("GODOT_PS5_MIC_OPEN type=%d rate=%d handle=0x%x", t.type, t.rate, mic_handle));
        if (mic_handle >= 0) {
            mic_rate = int(t.rate);
            break;
        }
    }
    if (mic_handle < 0) {
        mic_handle = -1;
        return ERR_CANT_OPEN;
    }
    lock();
    input_buffer_init(BLOCK_FRAMES * 8);
    unlock();
    mic_running.set();
    mic_thread.start(&AudioDriverPS5::mic_main, this);
    return OK;
}

void AudioDriverPS5::mic_main(void *userdata) {
    auto *driver = static_cast<AudioDriverPS5 *>(userdata);
    int16_t pcm[BLOCK_FRAMES];
    while (driver->mic_running.is_set() && !driver->exiting.is_set()) {
        const int rc = sceAudioInInput(driver->mic_handle, pcm); // blocks for one block
        if (rc < 0) {
            OS::get_singleton()->delay_usec(5000);
            continue;
        }
        driver->lock();
        for (int i = 0; i < BLOCK_FRAMES; ++i) {
            const int32_t sample = int32_t(pcm[i]) << 16;
            driver->input_buffer_write(sample); // left
            driver->input_buffer_write(sample); // right
        }
        driver->unlock();
    }
}

Error AudioDriverPS5::input_stop() {
    mic_running.clear();
    if (mic_thread.is_started()) mic_thread.wait_to_finish();
    if (mic_handle >= 0) {
        sceAudioInClose(mic_handle);
        mic_handle = -1;
    }
    return OK;
}

void AudioDriverPS5::finish() {
    exiting.set();
    if (thread.is_started()) {
        thread.wait_to_finish();
    }
    if (speaker_thread.is_started()) speaker_thread.wait_to_finish();
    if (haptics_thread.is_started()) haptics_thread.wait_to_finish();
    input_stop();
    if (haptics_handle >= 0) {
        sceAudioOutClose(haptics_handle);
        haptics_handle = -1;
    }
    if (speaker_handle >= 0) {
        sceAudioOutClose(speaker_handle);
        speaker_handle = -1;
    }
    running.clear();
    if (handle >= 0) {
        const int rc = sceAudioOutClose(handle);
        print_line(vformat("GODOT_PS5_M11D_AUDIOOUT_CLOSE rc=%d blocks=%d errors=%d",
                           rc, static_cast<int64_t>(delivered),
                           static_cast<int64_t>(failures)));
        handle = -1;
    }
}
