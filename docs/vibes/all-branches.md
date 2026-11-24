# Remaining Source 1 HL2SDK Branches

`HL2SDK_BRANCHES` covers `css`, `tf2`, `hl2dm`, `dods`, `l4d2`, `sdk2013`, and
`ep1`. Platforms and libraries below come from
[hl2sdk-manifests](https://github.com/alliedmodders/hl2sdk-manifests) at
`fbc3a11`. Source 2 branches (`cs2`, `dota`, `deadlock`) are out of scope;
SourceMod 1.x excludes them.

## Cost

- **Unused branches are free.** Bazel fetches `@hl2sdk_<branch>` lazily—only
  when a target in that branch is analyzed—and `//...` skips branches
  incompatible with `--platforms`.
- **Used branches are cheap.** Engine-independent binaries (`loader`, `logic`,
  `sourcepawn_vm`, `dhooks`, `webternet`, ...) are compiled once per OS/CPU and
  shared; adding a branch compiles only `tier1`, `mathlib`, Metamod core,
  SourceMod core, `sdktools`, `sdkhooks`, and any game extension.
- **High adoption leverage.** Most public multi-engine extensions on GitHub
  compile against `css`, `tf2`, `l4d2`, `sdk2013`, and `csgo` (plus `l4d`,
  `bms`, and `insurgency` when general-purpose). Having those four Tier-1
  branches lets authors port existing `branches = [...]` matrices without
  dropping games.

## Candidates

| Priority | Branch        | `define`      | Infix          | Windows  | Linux    | Extra work                                      |
| -------- | ------------- | ------------- | -------------- | -------- | -------- | ----------------------------------------------- |
| 1        | `bms`         | `BMS`         | `2.bms`        | x86      | x86      | None                                            |
| 1        | `l4d`         | `LEFT4DEAD`   | `2.l4d`        | x86      | x86      | Linux `tier0` / `vstdlib` filenames             |
| 1        | `insurgency`  | `INSURGENCY`  | `2.insurgency` | x86, x64 | x86      | Per-(OS, CPU) constraints, `interfaces` archive |
| 1        | `csgo`        | `CSGO`        | `2.csgo`       | x86      | x86, x64 | All of the above + protobuf + `cstrike` extras  |
| 2        | `nucleardawn` | `NUCLEARDAWN` | `2.nd`         | x86      | x86      | None                                            |
| 2        | `contagion`   | `CONTAGION`   | `2.contagion`  | x86      | -        | None                                            |
| 2        | `pvkii`       | `PVKII`       | `2.pvkii`      | x86, x64 | x86, x64 | Linux `tier0` / `vstdlib` filenames             |
| 2        | `doi`         | `DOI`         | `2.doi`        | x86, x64 | x86      | Per-(OS, CPU) constraints, `interfaces` archive |
| 3        | `orangebox`   | `ORANGEBOX`   | `2.ep2`        | x86      | x86      | Linux `tier0_i486.so` / `vstdlib_i486.so`       |

Other branches are low priority: `swarm`, `bgt`, `eye`, and `darkm` (Windows x86
only), `blade` and `mcv` (protobuf), and `portal2` (its manifest lists no
platforms).

## Tier-1 branch details (`bms`, `l4d`, `insurgency`, `csgo`)

### 1. Per-(OS, CPU) `target_compatible_with` (`insurgency`, `csgo`, `doi`)

`branch_target_compatible_with` in `hl2sdk/repositories.bzl` currently derives a
flat list of `@platforms` constraints, which assumes Windows and Linux support
the same CPU widths. That breaks on asymmetric branches (`insurgency` has 64-bit
Windows only; `csgo` has 64-bit Linux only).

Fix: emit a `select()` keyed on `//platforms:is_{linux,windows}_x86_{32,64}`
driven directly by which `lib_<os>_<cpu>` keys are present in `HL2SDK_BRANCHES`
(matching `_PLATFORM_LIB_KEYS` in `private/extension.bzl`):

```starlark
target_compatible_with = select({
    "@rules_sourcemod//platforms:is_linux_x86_32": [] if "lib_linux_x86_32" in spec else ["@platforms//:incompatible"],
    "@rules_sourcemod//platforms:is_linux_x86_64": [] if "lib_linux_x86_64" in spec else ["@platforms//:incompatible"],
    "@rules_sourcemod//platforms:is_windows_x86_32": [] if "lib_windows_x86_32" in spec else ["@platforms//:incompatible"],
    "@rules_sourcemod//platforms:is_windows_x86_64": [] if "lib_windows_x86_64" in spec else ["@platforms//:incompatible"],
    "//conditions:default": ["@platforms//:incompatible"],
})
```

### 2. Configurable Linux `tier0` / `vstdlib` filenames (`l4d`, `csgo`, `pvkii`, `orangebox`)

`hl2sdk.BUILD.bazel` hardcodes `libtier0_srv.so` and `libvstdlib_srv.so`. Add
optional per-arch filename overrides in `HL2SDK_BRANCHES` (defaulting to
`libtier0_srv.so` / `libvstdlib_srv.so`):

- **`l4d` and `pvkii`**: `libtier0.so` and `libvstdlib.so`.
- **`csgo`**: `libtier0.so` / `libvstdlib.so` on `linux_x86_32`, and
  `libtier0_client.so` / `libvstdlib_client.so` on `linux_x86_64`.
- **`orangebox`**: `tier0_i486.so` and `vstdlib_i486.so`.

### 3. Prebuilt `interfaces` library (`insurgency`, `csgo`, `doi`)

Post-Alien-Swarm branches split `ConnectTier1Libraries` / `DisconnectTier1Libraries`
out of `tier1` into a separate `interfaces` library (`interfaces.cpp` in newer
SDKs, or prebuilt `interfaces.lib` / `libinterfaces*.a` where source is absent).
Check whether `tier1/interfaces.cpp` or `interfaces/interfaces.cpp` exists in
the branch tree (preferring source compilation like `tier1`), falling back to an
optional `cc_import` on `hl2sdk_libs`.

### 4. `csgo`-specific build requirements

From upstream's `core/AMBuilder` and `extensions/cstrike/AMBuilder`:

- **Pre-C++11 string ABI on Linux (`_GLIBCXX_USE_CXX11_ABI=0`)**: `hl2sdk-csgo`
  ships prebuilt `lib/linux32/release/libprotobuf.a` and
  `lib/linux64/release/libprotobuf.a` compiled against the legacy `std::string`
  ABI (`hl2sdk-manifests` defines `_GLIBCXX_USE_CXX11_ABI=0` on `csgo`). Because
  `//linux` links `libstdc++.a` (which contains **both** old `std::basic_string`
  and `__cxx11::basic_string` symbols), defining `_GLIBCXX_USE_CXX11_ABI=0` in
  `HL2SDK_BRANCHES["csgo"]["posix_defines"]` works without changing the sysroot.
- **Protobuf in `sourcemod.2.csgo` (`core/AMBuilder`)**:
  - Headers: `public/engine/protobuf`, `public/game/shared/csgo/protobuf`, and
    `common/protobuf-2.5.0/src`.
  - Sources added to `sourcemod_csgo_core`: `core/smn_protobuf.cpp`,
    `public/engine/protobuf/netmessages.pb.cc`,
    `public/game/shared/csgo/protobuf/cstrike15_usermessages.pb.cc`,
    `public/game/shared/csgo/protobuf/cstrike15_usermessage_helpers.cpp`,
    `public/game/shared/csgo/protobuf/cstrike15_gcmessages.pb.cc`, and
    `public/engine/protobuf/engine_gcmessages.pb.cc`.
  - Static library: `lib/linux{32,64}/release/libprotobuf.a` (with
    `-Wl,--exclude-libs=libprotobuf.a`) on Linux; on Windows,
    `lib/win32/release/vs2017/libprotobuf.lib` (note: check `/MT` vs `/MD` CRT
    mismatch—compiling `common/protobuf-2.5.0/src` from source if present, or
    picking the matching static-CRT `.lib`, avoids `LNK2038`).
- **`game.cstrike.ext.2.csgo` (`extensions/cstrike/AMBuilder`)**:
  - Adds `extensions/cstrike/rulesfix.cpp` and defines
    `VERSION_SAFE_STEAM_API_INTERFACES`.
  - Links `lib/public/steam_api.lib` on Windows and `lib/linux{32,64}/libsteam_api.so`
    on Linux.

Only `pvkii` has an upstream `tier1/AMBuilder`; `bms`, `l4d`, `insurgency`, and
`csgo` link prebuilt `tier1` and `mathlib` upstream, so check source compilation
of `tier1/*.cpp` and `mathlib/*.cpp` on each branch as done for `ep1`.

## Adding a branch

1. Add the entry to `HL2SDK_BRANCHES` in `hl2sdk/repositories.bzl`.
2. Add `hl2sdk_<branch>` to `use_repo` in `MODULE.bazel`.
3. Add the alias in `hl2sdk/BUILD.bazel` and `metamod_core` in
   `hl2sdk/metamod.BUILD.bazel`.
4. Add the preset in `sourcemod/BUILD.bazel` (and `_GAME_EXTENSIONS` in
   `sourcemod/server.bzl` for `csgo`) and a build test in `tests/BUILD.bazel`.
5. Update the branch lists in `README.md`, `docs/design.md`, and the
   `sourcemod_extension` docstring.
