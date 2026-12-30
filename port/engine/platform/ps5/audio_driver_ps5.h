// SPDX-License-Identifier: MIT
// M11c experimental native Godot -> PS5 libSceAudioOut bridge.
// Opt-in; never used by the working PPSA99847 v0.1.4 baseline.
#pragma once

#include "core/os/mutex.h"
#include "core/os/thread.h"
#include "core/templates/safe_refcount.h"
#include "core/templates/vector.h"
#include "servers/audio/audio_server.h"
#include "servers/audio/effects/audio_effect_capture.h"

class AudioDriverPS5 final : public AudioDriver {
    static constexpr int MIX_RATE = 48000;
    static constexpr int BLOCK_FRAMES = 256;
    static constexpr int CHANNELS = 2;
    static void thread_main(void *userdata);
    Thread thread;
    Mutex mutex;
    SafeFlag running;
    SafeFlag exiting;
    Vector<int32_t> godot_samples;
    Vector<int16_t> output_samples;
    int handle = -1;
    uint64_t delivered = 0;
    uint64_t failures = 0;

    // The DualSense speaker: what the "PadSpeaker" bus plays (muted on the TV) goes out of the pad.
    static void speaker_main(void *userdata);
    Thread speaker_thread;
    Ref<AudioEffectCapture> speaker_capture;
    int speaker_handle = -1;
    // The DualSense haptics: what the "Haptics" bus plays (muted on the TV) drives the two actuators,
    // left channel the left one, right channel the right one.
    static void haptics_main(void *userdata);
    Thread haptics_thread;
    Ref<AudioEffectCapture> haptics_capture;
    int haptics_handle = -1;
    // The microphone (the pad's, or a headset on it), for AudioStreamMicrophone.
    static void mic_main(void *userdata);
    Thread mic_thread;
    SafeFlag mic_running;
    int mic_handle = -1;
    int mic_rate = 16000;

public:
    const char *get_name() const override { return "PS5 AudioOut"; }
    Error init() override;
    void start() override;
    int get_mix_rate() const override { return MIX_RATE; }
    SpeakerMode get_speaker_mode() const override { return SPEAKER_MODE_STEREO; }
    float get_latency() override { return float(BLOCK_FRAMES * 2) / float(MIX_RATE); }
    void lock() override { mutex.lock(); }
    void unlock() override { mutex.unlock(); }
    void finish() override;
    // Called once the project's bus layout is loaded (OS_PS5::run).
    void setup_pad_speaker(int p_user);
    void setup_pad_haptics(int p_user);
    Error input_start() override;
    Error input_stop() override;
    int get_input_mix_rate() const override { return mic_rate; }
    ~AudioDriverPS5() override { finish(); }
};
