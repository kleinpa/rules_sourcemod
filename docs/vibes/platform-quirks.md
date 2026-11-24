# Platforms and Toolchains

## Cross-compiling every branch and `windows_x86_64` from Linux

### Goal

One command on a Linux laptop or a single `ubuntu-latest` CI runner should build
**Linux x86, Linux x64, Windows x86, and Windows x64** `.so` / `.dll` release
packages across every supported engine branch—no Windows VM and no SteamRT
Docker containers.

Today `clang-cl` + `lld-link` + `xwin` covers engine-independent extensions,
`//sourcemod:curl`, `//sourcemod:detours`, and `sourcemod_ep1` on
`windows_x86_32`. Closing the remaining gap takes three pieces:

### 1. Deduplicate LLVM and add `windows_x86_64`

- **Single `@llvm` repository.** `@llvm_linux` (`linux/toolchain.bzl`) and
  `@llvm_toolchain_windows_x86_32` (`windows/toolchain.bzl`) share the pinned
  release in `private/llvm.bzl` and the download cache, but still unpack the
  archive into two external directories. Extracting LLVM once into a shared
  repository and instantiating both `linux_clang_toolchains` and
  `windows_clang_cl_toolchain` against it halves disk usage and cold-extract
  time.
- **`xwin` x86_64 sysroot.** Pass `--arch x86,x86_64` in one `xwin splat` call
  (or parameterize `xwin_sysroot` with `arch = "x86_64"`) so `VC/Tools/MSVC/lib/x64`
  and `WindowsKits/Lib/{ucrt,um}/x64` are populated alongside `x86`.
- **`cc-toolchain-x86_64-windows`.** Add a second `windows_clang_cl_toolchain`
  instance targeting `--target=x86_64-pc-windows-msvc` with `/MACHINE:X64`,
  `/DWIN64`, `/D_WIN64`, `lib/x64` search paths, and
  `target_compatible_with = ["@platforms//os:windows", "@platforms//cpu:x86_64"]`.
  64-bit Windows uses a single calling convention (no `__thiscall` vtable
  thunks), so `metamod-clang-thiscall-thunk.patch` is only needed on 32-bit.
  Expose `@llvm_toolchain_windows//:all` so one `--extra_toolchains` flag covers
  both 32-bit and 64-bit Windows transitions in `sourcemod_addon`.

### 2. Orange Box HL2SDK fixes under `clang-cl`

Compiling `@hl2sdk_tf2` (representative of `css`, `tf2`, `hl2dm`, `dods`,
`l4d2`, and `sdk2013`) under `clang-cl` surfaces only **three** failure modes:

| File(s)                                                                      | `clang-cl` error                                                                                                                                                                                                                                         | Fix                                                                                                                                                               |
| ---------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `public/tier1/bitbuf.h:391`<br>(`bitbuf.cpp`, `convar.cpp`, `newbitbuf.cpp`) | `conflicting types for 'WriteUBitLong'`: out-of-line definition appends `RESTRICT` (`__restrict` on `this`), which the in-class declaration omits (`cl.exe` ignores the mismatch)                                                                        | Pass `-DRESTRICT=` (or `/DRESTRICT=`) in `hl2sdk.BUILD.bazel` when compiling with `clang-cl` — **zero patches**                                                   |
| `public/mathlib/ssemath.h:1864-1896`                                         | `member reference base type 'fltx4' (aka '__m128') is not a structure or union`: `SubFloat` / `SubInt` access MSVC's `.m128_f32[i]` / `.m128_i32[i]` union fields under `#ifdef _WIN32` (`clang-cl`'s `<xmmintrin.h>` defines `__m128` as a vector type) | Same 4-function `reinterpret_cast` patch already carried for `ep1` (`patches/hl2sdk-ep1-ssemath-clang.patch`), or force-include a tiny wrapper before `ssemath.h` |
| `mathlib/3dnow.cpp:36`<br>`mathlib/sse.cpp:1013`<br>_(32-bit Windows only)_  | Legacy 3DNow! `0f 0fh` inline `_asm` parsed as an invalid C++17 hex float literal, plus a non-ASM statement in a `__declspec(naked)` function (`_WIN64` already `#ifdef`s both out)                                                                      | Either import HL2SDK's prebuilt `mathlib.lib` on Windows (matching non-`pvkii` upstream branches) or exclude `3dnow.cpp` and patch `sse.cpp`                      |

Note the trade-off on `mathlib`: extensions that include `ssemath.h` directly in
their own translation units still benefit from fixing `SubFloat` / `SubInt`,
while importing prebuilt `lib/public/{x86,x64}/mathlib.lib` on Windows avoids
patching `3dnow.cpp` and `sse.cpp` across six branches.

## 32-bit Linux test execution

- **`linux_x86_32` is built in CI (`//sourcemod/... //spcomp/...`) and exercised
  via `platform_transition_pkg` in `sourcemod_addon_builds_test`,** but
  `glibc_floor_test` and `symbol_closure_test` only run on `linux_x86_64`.
  Adding a platform-transitioned `glibc_floor_test` (using 64-bit host `objdump`
  and `readelf`, which inspect 32-bit ELF binaries natively without i386 host
  libraries) would cover 32-bit `.so` outputs on any x86_64 Linux runner.

## Non-x86 hosts

`sourcepawn_vm` falls back to `code-stubs-null.cpp` on non-x86 CPUs and
`_SPCOMP_DEFINES` sets `DARWIN` on macOS, so `sourcemod_plugin` and
`sourcemod_test` are wired for Apple silicon and Linux arm64 hosts (though CI
does not yet exercise an arm64 runner, and `code-stubs-null.cpp` does not
support fake natives).

Linux arm64 hosts still cannot cross-compile x86 server binaries because
`@llvm_linux` downloads the x64 LLVM release. Selecting between the `Linux-X64`
and `Linux-ARM64` LLVM releases by `rctx.os.arch` would enable arm64 Linux hosts
to cross-compile all x86/x64 Linux and Windows targets as well (`xwin` already
publishes `aarch64-unknown-linux-musl` binaries).
