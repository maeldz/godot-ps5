# System save data (`sceSaveData`): what was tried

Status: **not working for homebrew**. Games save with `user://` (see the README), which is persistent
but is not a system save: it does not show in the console's save data manager and does not sync to
the cloud. This page records what was tried, so the next attempt starts from here.

All results are from firmware 14.00, a game app installed as an exFAT image through ShadowMount+,
with `PS5.savedata_probe()` (`port/engine/platform/ps5/ps5_native.cpp`). The probe logs every step to
stderr and to `/data/GodotPS5/savedata-probe.log`.

## What the console answers

| Step | Result |
|---|---|
| `sceSysmoduleLoadModuleInternal(0x8000000F)` (libSceSaveData) | 0, sysmodule handle `0x204` |
| `sceSaveDataInitialize3(NULL)` | `0x809F000B` (internal error) |
| `sceSaveDataInitialize3(zeroed 64-byte block)` | 0 |
| `sceSaveDataMount2`, modes `0x22` / `0x06` / `0x26` / `0x02`, 96 / 1024 / 32768 blocks | `0x809F0001` (invalid parameter), every combination |
| `sceSaveDataMount3` imported directly | the process ends at once, with no signal (the crash handler prints nothing) |
| `sceKernelDlsym` on the sysmodule handle | `0x80020003` (ESRCH): it is not a kernel module handle |
| `sceKernelGetModuleList` | only `eboot.bin` and `libc.prx` are visible to the app |
| `sceKernelLoadStartModule("/system/common/lib/libSceSaveData*.sprx")` | `0x80020002` (an error, not a handle) |

PS5 games call `sceSaveDataInitialize3(NULL)` and get 0. Here it fails, so the save data service
refuses this process before any mount is attempted. The probe calls `sceSaveDataMount3` only once
that call succeeds.

## What did not change the result

- `param.json` `sdkVersion` / `requiredSystemSoftwareVersion` set to non-zero values.
- `param.json` `attribute2` bit 17 (`0x20000`).
- The SDK version the app reports (`MODULE_SDK=0x09000000 bash run.sh`; the default is `0x02000009`).

## Layouts

Taken from the open-source compatibility layers (AnyPS5 `core/libs/SceTypes.hpp`, KytyPS5
`src/libs/libSaveData.cpp`); they agree with each other.

- `SceSaveDataMount2` (0x40 bytes): `user_id`, pad, `dir_name*`, `blocks` (u64), `mount_mode` (u32), 32 reserved bytes, pad.
- `SceSaveDataMount3` (0x50 bytes): `user_id`, pad, `dir_name*`, `blocks` (u64), `system_blocks` (u64), `mount_mode` (u32), pad, `resource` (s32), 32 reserved bytes.
- `SceSaveDataMountResult` (0x40 bytes): `mount_point` (16 chars), `required_blocks` (u64), unused (u32), `mount_status` (u32), 28 reserved bytes, pad.
- NIDs: `sceSaveDataMount3` is `ZP4e7rlzOUk` and `sceSaveDataInitialize3` is `TywrFKCoLGY`. Both are exported by `libSceSaveData` and by `libSceSaveData_native`.
- Mount modes: 1 read-only, 2 read-write, 4 create, 32 create2. Directory names: letters, digits, `-`, `.`, `@`.

## Leads

- [Backport](https://github.com/danthespal/Backport) (`FINDINGS.md`, real games fake-signed onto
  older firmware, where saves work):
  - The service sets its per-app flags from the compiled SDK version the process reports and from
    `param.json` ATTRIBUTE2 bit 17, not from `sdkVersion`.
  - Above SDK 5 a create mount needs `system_blocks = -1`; below it, 0 is accepted.
  - The game they studied creates its save with `sceSaveDataMount3` mode `0x20`.
- [mkw-ps5-port](https://github.com/sennnen/mkw-ps5-port) (`mkwr/runtime/platform/ps5_savedata.c`)
  tries the same calls (Mount2, then Mount3 with a transaction resource). It is off by default and
  unverified on the console.
- The missing piece is probably the registration the system makes for an installed title (app.db,
  the save data service's view of the process), which a ShadowMount-mounted homebrew may not get.
  A kernel log would show why the service refuses the process. On this firmware the `klogsrv` and
  `ftpsrv` payloads exit right after they start, and `/dev/klog` is not readable through ProsperoMgr.
