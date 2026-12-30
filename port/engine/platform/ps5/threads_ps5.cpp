// SPDX-License-Identifier: MIT
// Thread stacks and a crash report for the PS5.
//
// Every thread the engine starts goes through pthread_create (std::thread, WorkerThreadPool, audio). The
// link wraps it (--wrap=pthread_create, see scripts/stage_native_link.py) so a thread started without
// attributes gets a desktop-sized stack: the console's default is small, and Jolt's physics jobs ran out of it.
//
// The crash handler prints the signal, the faulting address and a frame-pointer backtrace to stderr (the
// title's gles3-stderr.log). Addresses are given with "anchor", the run-time address of
// godot_ps5_run_pack, so they can be mapped back to the linked ELF:
//   elf_address = address - anchor + <address of godot_ps5_run_pack in the ELF>
#include <pthread.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <ucontext.h>
#include <unistd.h>

extern "C" int __real_pthread_create(pthread_t *, const pthread_attr_t *, void *(*)(void *), void *);
extern "C" int godot_ps5_run_pack(const char *);

static const size_t PS5_THREAD_STACK = 4u << 20;

extern "C" int __wrap_pthread_create(pthread_t *thread, const pthread_attr_t *attr, void *(*start)(void *), void *arg) {
	static bool logged = false;
	if (attr != nullptr) {
		return __real_pthread_create(thread, attr, start, arg);
	}
	pthread_attr_t big;
	if (pthread_attr_init(&big) != 0) {
		return __real_pthread_create(thread, nullptr, start, arg);
	}
	if (!logged) {
		size_t def = 0;
		pthread_attr_getstacksize(&big, &def);
		fprintf(stderr, "[GodotPS5 THREAD] default stack %zu bytes, engine threads get %zu\n", def, PS5_THREAD_STACK);
		fflush(stderr);
		logged = true;
	}
	int err = pthread_attr_setstacksize(&big, PS5_THREAD_STACK);
	if (err == 0) {
		err = __real_pthread_create(thread, &big, start, arg);
	}
	pthread_attr_destroy(&big);
	if (err != 0) { // the console refused the bigger stack: keep the old behaviour
		err = __real_pthread_create(thread, nullptr, start, arg);
	}
	return err;
}

static void put(const char *s) {
	(void)!write(2, s, strlen(s));
}

static void put_hex(const char *label, uintptr_t v) {
	char buf[64];
	snprintf(buf, sizeof(buf), "%s0x%lx", label, (unsigned long)v);
	put(buf);
}

static void ps5_crash(int sig, siginfo_t *info, void *context) {
	ucontext_t *uc = static_cast<ucontext_t *>(context);
	char head[96];
	snprintf(head, sizeof(head), "\n[GodotPS5 CRASH] signal %d code %d", sig, info ? info->si_code : 0);
	put(head);
	put_hex(" addr ", info ? (uintptr_t)info->si_addr : 0);
	put_hex(" rip ", (uintptr_t)uc->uc_mcontext.mc_rip);
	put_hex(" rsp ", (uintptr_t)uc->uc_mcontext.mc_rsp);
	put_hex(" thread ", (uintptr_t)pthread_self());
	put_hex(" anchor ", (uintptr_t)&godot_ps5_run_pack);
	put("\n[GodotPS5 CRASH] backtrace:");
	put_hex(" ", (uintptr_t)uc->uc_mcontext.mc_rip);
	// the engine is built with frame pointers: [rbp] = caller's rbp, [rbp + 8] = return address
	uintptr_t *fp = reinterpret_cast<uintptr_t *>(uc->uc_mcontext.mc_rbp);
	for (int i = 0; i < 40 && fp != nullptr && (reinterpret_cast<uintptr_t>(fp) & 7) == 0; i++) {
		uintptr_t ret = fp[1];
		if (ret == 0) {
			break;
		}
		put_hex(" ", ret);
		uintptr_t *next = reinterpret_cast<uintptr_t *>(fp[0]);
		if (next <= fp || reinterpret_cast<uintptr_t>(next) - reinterpret_cast<uintptr_t>(fp) > (64u << 20)) {
			break;
		}
		fp = next;
	}
	put("\n");
	// let the system end the process as it would have
	signal(sig, SIG_DFL);
	raise(sig);
}

extern "C" void godot_ps5_install_crash_handler() {
	// an alternate stack, so a stack overflow on the main thread can still be reported
	static char alt[64 * 1024];
	stack_t ss = {};
	ss.ss_sp = alt;
	ss.ss_size = sizeof(alt);
	sigaltstack(&ss, nullptr);
	struct sigaction sa = {};
	sa.sa_sigaction = ps5_crash;
	sa.sa_flags = SA_SIGINFO | SA_ONSTACK;
	sigemptyset(&sa.sa_mask);
	const int signals[] = { SIGSEGV, SIGBUS, SIGILL, SIGFPE, SIGABRT };
	for (int s : signals) {
		sigaction(s, &sa, nullptr);
	}
}
