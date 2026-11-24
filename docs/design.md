# Design

How `rules_sourcemod` works, and the details [`README.md`](../README.md) leaves
out. For runnable workspaces, see [`examples/`](../examples/README.md).

- [Overview](#overview)
- [SourcePawn rules](#sourcepawn-rules)
- [Extensions](#extensions)
- [Packaging](#packaging)
- [Game-server presets](#game-server-presets)
- [Toolchains](#toolchains)
- [Upstream sources](#upstream-sources)
- [Reproducibility](#reproducibility)
- [Testing](#testing)

## Overview

A SourceMod build mixes two kinds of outputs with different platform rules:

- **SourcePawn plugins (`.smx`)** are platform-independent bytecode. `spcomp` is
  built from source for the **host** machine and compiles plugins once, whatever
  OS or CPU the server runs on.
- **C++ binaries (`.so` / `.dll`)**—extensions, SourceMod, and Metamod:Source—are
  built for the **target** platform selected with `--platforms` (or transitioned
  to with `platform_transition_pkg`).

Every rule that produces server files also attaches `SourceModFilesInfo` install
paths relative to the game's mod directory (`cstrike/`, `tf/`, `dod/`, and so
on), and `sourcemod_addon` stages those files as a mod-relative symlink tree so
plugins, extensions, and full server presets drop straight into `rules_img`'s
`image_layer` or `sourcemod_tar` without manual path mapping.

## SourcePawn rules

### How includes and sources resolve

`sourcemod_library` and `sourcemod_extension` (when `pawn_hdrs` is set) return
`SourcePawnInfo`, which carries `.inc` headers, companion `.sp` files, and `-i`
search directories transitively through `deps`.

When `sourcemod_plugin` runs `spcomp`, search directories are passed in this
order:

1. Transitive `deps` (in topological preorder)
2. Targets listed in `includes`
3. SourceMod's bundled `plugins/include/` directory (`<sourcemod>`, `<sdktools>`,
   and the rest of the standard library)

Putting `deps` and `includes` ahead of the standard library lets a target
intentionally shadow a built-in header—which is also how `sourcemod_test`
replaces `<float>` (see [Unit testing](#unit-testing)).

In `sourcemod_library`:

- Put public headers meant for `#include <name>` in `hdrs`, and set
  `strip_include_prefix` when they live under a subdirectory such as `include/`.
  A leading `/` makes the prefix relative to the repository root; otherwise it
  is relative to the `BUILD.bazel` package.
- Put implementation files pulled in by relative path (such as
  `#include "detail/helpers.sp"`) in `srcs` so they are present in the compile
  sandbox without adding new `-i` directories.

### `sourcemod_plugin` attributes

| Attribute     | Meaning                                                                                                  |
| ------------- | -------------------------------------------------------------------------------------------------------- |
| `src`         | Entry `.sp` file passed to `spcomp`                                                                      |
| `plugin_name` | Output `.smx` stem when different from `name` (for example, `name = "plugin"`, `plugin_name = "my_mod"`) |
| `deps`        | `sourcemod_library` or `sourcemod_extension` targets providing `SourcePawnInfo`                          |
| `extra_srcs`  | Additional `.sp` / `.inc` files included by relative path (`#include "sub/part.sp"`)                     |
| `includes`    | File targets whose directories should be added to `-i` directly                                          |
| `defines`     | Preprocessor defines, as `"KEY"` (passed as `KEY=1`) or `"KEY=VAL"`                                      |
| `copts`       | Extra `spcomp` flags, such as `["-w234"]`                                                                |
| `werror`      | Pass `-E` to treat warnings as errors (`True` by default)                                                |

### Unit testing

`sourcemod_test` compiles a `.sp` file and runs its `public main()` inside
`spshell`, SourcePawn's standalone command-line VM. No game server or SourceMod
core is started, so game and SourceMod natives (`PrintToServer`, `CreateConVar`,
`SDKCall`, and similar) are unavailable—keep pure logic in a `sourcemod_library`
and test it there.

Float math (`+`, `-`, `*`, `/`, comparisons, `DegToRad`, `RadToDeg`) works out
of the box: `spcomp` implicitly injects `#tryinclude <float>` into every `.sp`
file, and `sourcemod_test` places `spcomp/float.inc` ahead of SourceMod's
standard library so float operators bind to `spshell`'s built-in VM natives
rather than SourceMod's `smn_float`.

Include `<spshell>` in tests for output and assertions. Any failed assertion or
unhandled VM exception prints a line-numbered stack trace and fails the test:

| Helper                              | Behavior                                    |
| ----------------------------------- | ------------------------------------------- |
| `assert_eq(actual, expected)`       | Fails if two cell values differ             |
| `assert_true(cond, message = ...)`  | Fails with `message` if `cond` is false     |
| `assert_false(cond, message = ...)` | Fails with `message` if `cond` is true      |
| `assert_streq(actual, expected)`    | Fails if two null-terminated strings differ |
| `print(str)` / `printf(fmt, ...)`   | Writes to test stdout                       |

`sourcemod_test` accepts the same `deps`, `includes`, `extra_srcs`, `defines`,
`copts`, and `werror` attributes as `sourcemod_plugin`, plus standard Bazel test
attributes (`size`, `timeout`, `tags`, `flaky`).

## Extensions

`sourcemod_extension` builds a SourceMod C++ extension shared library. Do **not**
list `smsdk_ext.cpp` in `srcs`: the rule compiles SourceMod's
`public/smsdk_ext.cpp` automatically and links with hidden symbol visibility
(plus a Linux `--version-script`) so only `GetSMExtAPI` (and
`CreateInterface_MMS` when `SMEXT_CONF_METAMOD` is enabled) is exported.

Extensions come in three forms:

- **Engine-independent** (neither `branch` nor `branches`): uses only SourceMod's
  own `IShareSys` interfaces and builds `<extension_name>.ext.<so|dll>`. One
  binary works across every Source 1 game on that OS and CPU.
- **Single-engine** (`branch = "<branch>"`): links that branch's HL2SDK headers,
  `tier1`, `mathlib`, and Metamod:Source headers, restricts the target to
  platforms the branch supports, and names the output
  `<extension_name>.ext.<engine>.<so|dll>` (such as `my_ext.ext.2.tf2.so`).
- **Multi-engine** (`branches = [...]`): declares `:<name>_<branch>` for each
  listed branch plus a combined `:<name>` target that selects every branch
  compatible with the active platform (deduplicating `.autoload`).

| Attribute                   | Meaning                                                                                                                          |
| --------------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| `extension_name`            | Output name before `.ext` when different from `name`                                                                             |
| `branch`                    | Single HL2SDK branch (`"css"`, `"tf2"`, `"hl2dm"`, `"dods"`, `"l4d2"`, `"sdk2013"`, `"ep1"`)                                     |
| `branches`                  | List of HL2SDK branches built side by side (`:<name>` bundles compatible ones; `:<name>_<branch>` targets each individually)     |
| `game_server_hdrs`          | Also add the branch's `game/server` headers (`baseentity.h`, `variant_t.h`); requires `branch` or `branches`                     |
| `detours`                   | Also link `@rules_sourcemod//sourcemod:detours` (`CDetour` + `safetyhook`)                                                       |
| `autoload`                  | Also generate `<extension_name>.autoload` so SourceMod loads the extension at startup without waiting for a plugin to request it |
| `pawn_hdrs`                 | Companion `.inc` files exposed to `sourcemod_plugin` via `SourcePawnInfo`                                                        |
| `pawn_strip_include_prefix` | Prefix stripped from `pawn_hdrs` when computing `-i` include paths                                                               |

### Cross-platform plugins with `<name>_inc`

When `pawn_hdrs` is set, `sourcemod_extension` also declares a companion
`<name>_inc` `sourcemod_library` target with no platform constraints.

If a plugin and its extension are always built for the same compatible platform,
`deps = [":my_extension"]` is enough. If the extension is restricted to specific
platforms—for example `branch = "ep1"` (Windows-only) or `branch = "l4d2"`
(32-bit-only)—depend on `deps = [":my_extension_inc"]` so the `.smx` plugin can
still be built on any host.

### Helper `cc_library` targets

If you split extension C++ code into a separate `cc_library` in `deps`, set
`alwayslink = True` on that `cc_library` whenever its files register natives or
hooks through static initializers not referenced directly from `SDKExtension`.
Otherwise the linker drops the unreferenced object files from the archive.

### Detours and libcurl

- **`@rules_sourcemod//sourcemod:detours`** (or `detours = True` on
  `sourcemod_extension`): provides SourceMod's `CDetour` (`<CDetour/detours.h>`)
  backed by `safetyhook` and `Zydis` without vendoring them. Define
  `SMEXT_ENABLE_GAMECONF` in your `smsdk_config.h` when using `CDetour`.
- **`@rules_sourcemod//sourcemod:curl`**: provides a static HTTPS-capable
  `libcurl` for use in extension `deps` (and backs the presets' `webternet.ext`,
  replacing upstream's TLS-less curl 7.19):
  - **Linux**: links BoringSSL and reads `/etc/ssl/certs/ca-certificates.crt`
    (so minimal container images must install `ca-certificates`).
  - **Windows**: uses native Schannel and the OS certificate store with no
    external TLS library, and defines `WIN32_LEAN_AND_MEAN` so `<windows.h>`
    does not pull in `<winsock.h>` ahead of `<winsock2.h>`.

## Packaging

Install paths in `rules_sourcemod` are relative to the **mod directory**
(`cstrike/`, `tf/`, `hl2mp/`, `dod/`, `left4dead2/`):

| Target                    | Path inside mod directory                                                     |
| ------------------------- | ----------------------------------------------------------------------------- |
| `sourcemod_plugin`        | `addons/sourcemod/plugins/<plugin_name>.smx`                                  |
| `sourcemod_extension`     | `addons/sourcemod/extensions/<stem>.so` (`.dll`, `extensions/x64/` on 64-bit) |
| `autoload = True`         | `addons/sourcemod/extensions/<extension_name>.autoload`                       |
| `sourcemod_addon`         | `gamedata/`, `translations/`, `configs/`, `cfg/sourcemod/`, and mod root      |
| `//sourcemod:sourcemod_*` | `addons/metamod/...`, `addons/sourcemod/...`, `cfg/sourcemod/...`             |

Two details worth knowing:

- `.autoload` files always go in `addons/sourcemod/extensions/`, never
  `extensions/x64/`, because SourceMod's `TryAutoload()` only scans the top-level
  `extensions/` directory even on 64-bit servers.
- `pawn_hdrs` (`.inc` files) are exposed only through `SourcePawnInfo` and are
  never copied into packages.

### Multi-part addons (`sourcemod_addon` and `sourcemod_tar`)

When an addon combines plugins, extensions, and runtime files, expose a
`sourcemod_addon` target (which stages a mod-relative file tree in
`DefaultInfo.files` and emits `SourceModFilesInfo`) and keep `sourcemod_tar`
separate for standalone release archives:

```starlark
load("@rules_sourcemod//:defs.bzl", "sourcemod_addon", "sourcemod_tar")

sourcemod_addon(
    name = "my_addon",
    deps = [
        ":my_extension",
        ":my_plugin",
    ],
    gamedata = ["gamedata/my_addon.games.txt"],
    translations = glob(["translations/**"]),
    visibility = ["//visibility:public"],
)

# Standalone archive users extract into their mod directory.
sourcemod_tar(
    name = "my_addon_tar",
    srcs = [":my_addon"],
    compress = "gzip",
    out = "my_addon.tar.gz",
)
```

`sourcemod_addon` attributes:

| Attribute        | Installs to                                                                   |
| ---------------- | ----------------------------------------------------------------------------- |
| `deps`           | Each plugin, extension, transitioned package, or child addon's install paths  |
| `gamedata`       | `addons/sourcemod/gamedata/` (stripping a leading `gamedata/` if present)     |
| `translations`   | `addons/sourcemod/translations/`, keeping `<lang>/` subdirectories            |
| `configs`        | `addons/sourcemod/configs/` (stripping a leading `configs/` if present)       |
| `cfgs`           | `cfg/sourcemod/` (stripping a leading `cfg/sourcemod/`, `cfgs/`, or `cfg/`)   |
| `autoexec_stubs` | Non-empty `cfg/sourcemod/<name>.cfg` stub preventing `AutoExecConfig` clobber |
| `game_files`     | Mod root (`materials/`, `models/`, `sound/`, ...; optional `strip_prefix`)    |

`sourcemod_tar` streams inputs directly through `bsdtar` from a deterministic BSD
`mtree` manifest without intermediate copies, so archives that do not need extra
companion files (such as container layers in
[`examples/cross/BUILD.bazel`](../examples/cross/BUILD.bazel)) can list plugins,
extensions, presets, or `platform_transition_pkg` targets straight in `srcs`:

| Attribute     | Meaning                                                                                               |
| ------------- | ----------------------------------------------------------------------------------------------------- |
| `srcs`        | Targets providing `SourceModFilesInfo` (addons, plugins, extensions, presets, transitioned targets)   |
| `compress`    | `""` (`.tar`), `"gzip"` (`.tar.gz`), or `"zstd"` (`.tar.zst`); `"gzip"` in `-c opt`, `""` otherwise   |
| `package_dir` | Optional archive path prefix (leading and trailing `/` stripped)                                      |
| `out`         | Explicit output filename (defaults to `<name>.tar[.<gz\|zst>]`)                                       |
| `owner`       | Numeric UID recorded for every archive entry (`0` by default)                                         |
| `group`       | Numeric GID recorded for every archive entry (`0` by default)                                         |

Duplicate `.autoload` files across multi-platform `platform_transition_pkg`
targets in `deps` are deduplicated automatically, while conflicting non-autoload
files fail at analysis time. Downstream server images can put `@my_addon` (or a
local `sourcemod_addon`) straight into `rules_img`'s `image_layer(srcs =
{"/opt/game/cstrike/": "@my_addon"})` without intermediate tarballs.

`platform_transition_pkg` forwards `SourceModFilesInfo` and `DefaultInfo.files`
(stripping `executable` so transitioned `cc_binary` targets work cleanly) across
`--platforms` transitions, so transitioned presets, extensions, and addons keep
the same install paths (see [`examples/cross/BUILD.bazel`](../examples/cross/BUILD.bazel)).

## Game-server presets

Each `//sourcemod:sourcemod_<game>` target provides `SourceModFilesInfo` (and
`DefaultInfo.files`) containing a complete Metamod:Source and SourceMod
installation built from source for one engine branch:

| Preset              | Branch    | Supported platforms             | Game extension     |
| ------------------- | --------- | ------------------------------- | ------------------ |
| `sourcemod_cstrike` | `css`     | Linux and Windows, 32- & 64-bit | `game.cstrike.ext` |
| `sourcemod_tf2`     | `tf2`     | Linux and Windows, 32- & 64-bit | `game.tf2.ext`     |
| `sourcemod_hl2dm`   | `hl2dm`   | Linux and Windows, 32- & 64-bit | none               |
| `sourcemod_dods`    | `dods`    | Linux and Windows, 32- & 64-bit | none               |
| `sourcemod_l4d2`    | `l4d2`    | Linux and Windows, 32-bit       | none               |
| `sourcemod_sdk2013` | `sdk2013` | Linux and Windows, 32-bit       | none               |
| `sourcemod_ep1`     | `ep1`     | Windows, 32-bit                 | none               |

### What is included (and what is opt-in)

Every preset ships:

- **Metamod:Source**: `addons/metamod.vdf` (or `metamod_x64.vdf` /
  `metamod_win64.vdf`), the `server.<so|dll>` loader shim, and the branch's
  `metamod.<engine>.<so|dll>` core.
- **SourceMod core**: `addons/metamod/sourcemod.vdf`, the
  `sourcemod_mm[.x64].<so|dll>` loader in `addons/sourcemod/bin/`, and
  `sourcemod.<engine>`, `sourcemod.logic`, and `sourcepawn.vm` (or
  `sourcepawn.jit.x86` on 32-bit) in `bin/` (`bin/x64/` on 64-bit), plus stock
  `configs/`, `gamedata/`, `translations/`, and `cfg/sourcemod/` (with
  `DisableAutoUpdate` set to `"yes"` in `core.cfg` and unbundled-plugin convars
  commented out in `sourcemod.cfg`).
- **Autoloaded extensions**: `sdktools`, `sdkhooks`, `topmenus`, `bintools`, and
  the branch's game extension (`game.cstrike` or `game.tf2`) if it has one.
- **On-demand extensions**: `clientprefs`, `dbi.sqlite`, `dhooks` (Linux x86 and
  Windows x86/x64, matching upstream), `geoip`, `regex`, and `webternet` (loaded
  automatically when a plugin uses them).

Left out of presets on purpose:

- **Bundled SourcePawn plugins** (`adminmenu`, `basecommands`, `mapchooser`,
  `rockthevote`, and the rest in [`sourcemod/plugins.bzl`](../sourcemod/plugins.bzl)):
  each is its own `@rules_sourcemod//sourcemod:plugin_<name>` target so servers
  only ship the commands and voting plugins they want.
- **`dbi.mysql` and `dbi.pgsql`**: optional database drivers not built yet
  (`dbi.mysql` requires an external MySQL client library).
- **`updater`**: mutates `gamedata/` in place at runtime rather than keeping
  server images immutable.

### Sharing work across branches

Engine-independent binaries (`metamod_loader`, `loader`, `logic`,
`sourcepawn_vm`, `topmenus`, `bintools`, `clientprefs`, `dbi.sqlite`, `dhooks`,
`geoip`, `regex`, `webternet`) are compiled once per OS/CPU in `@sourcemod_sdk`
and `@metamod_source` and reused across every preset. Only HL2SDK-coupled
binaries (`metamod.<engine>`, `sourcemod.<engine>`, `sdktools`, `sdkhooks`, and
`game.<game>`) are compiled per branch.

Every target in a preset carries its branch's `target_compatible_with`
constraints, so `bazel build //...` automatically skips presets (and avoids
downloading their HL2SDK archives) when `--platforms` cannot target them.

Bazel defaults to unoptimized `fastbuild` builds; pass `-c opt` when building
server images or release artifacts.

On Episode One (`sourcemod_ep1`), the Source 2006 engine resolves
`addons/metamod.vdf` relative to `hl2/` rather than the mod directory, so mods
other than `hl2` must stack an override layer setting `"file"` to
`"../<mod>/addons/metamod/bin/server"` (see
[`examples/cross/BUILD.bazel`](../examples/cross/BUILD.bazel)).

## Toolchains

| Build host       | Target platform                     | Toolchain                                       | Extra setup                                                     |
| ---------------- | ----------------------------------- | ----------------------------------------------- | --------------------------------------------------------------- |
| Linux `x86_64`   | `linux_x86_64`, `linux_x86_32`      | Hermetic Clang + lld (`//linux:all`)            | `register_toolchains("@rules_sourcemod//linux:all")`            |
| Linux `x86_64`   | `linux_x86_64`                      | Host GCC or Clang (`@local_config_cc`)          | None (output inherits host glibc/libstdc++ floor)               |
| Linux `x86_64`   | `windows_x86_32`                    | `clang-cl` + `lld-link` + `xwin` sysroot        | `sourcemod.windows_cross_toolchain(...)` + `--extra_toolchains` |
| Windows `x86_64` | `windows_x86_64`, `windows_x86_32`  | Native MSVC (`cl.exe` / `link.exe`)             | Visual Studio Build Tools with x64 and x86 targets              |
| macOS / ARM64    | Host (SourcePawn plugins and tests) | Host C++17 compiler (builds `spcomp`/`spshell`) | None (`spshell` uses its bytecode interpreter)                  |

### Linux

`@rules_sourcemod//linux:all` registers hermetic Clang/lld toolchains for 64-bit
and 32-bit Linux backed by pinned LLVM binaries and Debian 11 (`bullseye`)
sysroots assembled from pinned `.deb` packages. `libstdc++` and `libgcc_eh` are
linked statically (with archive symbols hidden), so linked `.so` files depend
only on glibc (at most `GLIBC_2.31`)—loading on Debian 11+, Ubuntu 20.04+, and
Steam Runtime `sniper` regardless of how new the build machine is, without
needing `libstdc++.so.6` in minimal server images or clashing with older
`bin/libstdc++.so.6` copies bundled in game depots.

`rules_sourcemod` registers these toolchains as `dev_dependency = True` for its
own builds. Consumer modules opt in from `MODULE.bazel`:

```starlark
register_toolchains("@rules_sourcemod//linux:all")
```

LLVM and the Debian sysroots are fetched lazily—only when one of those
toolchains is actually selected. Without them, Bazel falls back to the host
compiler, which targets only the host CPU and binds against the host's glibc and
`libstdc++`.

### Windows

Native Windows builds use MSVC with static CRT linking (`/MT`, or `/MTd` in debug
builds) to match upstream AMBuild, avoiding a runtime dependency on a matching
`vcruntime140.dll` / `msvcp140.dll` install on the server.

Bazel's `@local_config_cc` detects MSVC's 32-bit cross compiler
(`cc-compiler-x64_x86_windows`) on 64-bit Windows hosts but only registers the
64-bit and ARM64 toolchains by default; `rules_sourcemod` registers the 32-bit
toolchain automatically so `--platforms=@rules_sourcemod//platforms:windows_x86_32`
works out of the box.

If an extension depends on third-party `cc_library` targets outside
`rules_sourcemod`, add this to `.bazelrc` so those libraries also compile with
`/MT` instead of Bazel's default `/MD`:

```text
build --features=static_link_msvcrt
```

### Windows from Linux (`clang-cl`)

64-bit Linux hosts can cross-compile 32-bit Windows targets with `clang-cl`,
`lld-link`, and a case-normalized Windows SDK + MSVC CRT sysroot downloaded via
[xwin](https://github.com/Jake-Shadle/xwin). Opting in accepts the
[Microsoft Windows SDK and MSVC CRT license terms](https://github.com/Jake-Shadle/xwin#license)
from the root `MODULE.bazel`:

```starlark
sourcemod = use_extension("@rules_sourcemod//:extensions.bzl", "sourcemod")
sourcemod.windows_cross_toolchain(accept_license = True)
use_repo(sourcemod, "llvm_toolchain_windows_x86_32")
```

Pass `--extra_toolchains` on commands (or under a `.bazelrc` config) rather than
registering it globally, so ordinary Linux builds never download the Windows SDK:

```console
$ bazel build \
    --platforms=@rules_sourcemod//platforms:windows_x86_32 \
    --extra_toolchains=@llvm_toolchain_windows_x86_32//:cc-toolchain-x86_32-windows \
    @rules_sourcemod//sourcemod:sourcemod_ep1
```

Scope of `clang-cl` cross-builds: engine-independent extensions,
`//sourcemod:curl`, `spcomp`, and `//sourcemod:sourcemod_ep1` build cleanly from
Linux. Orange Box HL2SDK branches (`css`, `tf2`, `hl2dm`, `dods`, `l4d2`,
`sdk2013`) use MSVC-specific inline assembly and `__m128` union layout in
`mathlib` and require native MSVC on Windows (`ep1` carries patches for those in
[`patches/`](../patches/README.md)).

## Upstream sources

All upstream C and C++ trees are fetched as pinned archives verified by SHA256:

| Upstream tree                           | Pinned in                                                     | Root-module override tag |
| --------------------------------------- | ------------------------------------------------------------- | ------------------------ |
| SourceMod, SourcePawn, amtl, safetyhook | [`sourcemod/repositories.bzl`](../sourcemod/repositories.bzl) | `sourcemod.sdk(...)`     |
| Metamod:Source and its `amtl`           | [`hl2sdk/repositories.bzl`](../hl2sdk/repositories.bzl)       | `sourcemod.metamod(...)` |
| HL2SDK (one repository per branch)      | [`hl2sdk/repositories.bzl`](../hl2sdk/repositories.bzl)       | `sourcemod.hl2sdk(...)`  |
| libcurl                                 | [`sourcemod/repositories.bzl`](../sourcemod/repositories.bzl) | none                     |

The only prebuilt HL2SDK binaries linked are `tier0` and `vstdlib` (Valve does
not release their source, and `srcds` supplies them at runtime) plus upstream's
prebuilt `libpcre` for `regex.ext`. `tier1` and `mathlib` are compiled from
source just as upstream's `SdkHelpers.ambuild` does.

### Overriding pinned commits

A root `MODULE.bazel` can test or pin different upstream commits without forking
`rules_sourcemod` (non-root modules cannot set these tags; see
[`extensions.bzl`](../extensions.bzl) for all attributes):

```starlark
sourcemod = use_extension("@rules_sourcemod//:extensions.bzl", "sourcemod")

sourcemod.sdk(
    sourcemod_commit = "<commit>",
    sourcemod_sha256 = "<sha256>",
    # Optional: sourcepawn_commit/sha256, amtl_commit/sha256, safetyhook_commit/sha256
)

sourcemod.metamod(
    commit = "<commit>",
    sha256 = "<sha256>",
    # Optional: amtl_commit, amtl_sha256
)

sourcemod.hl2sdk(
    branch = "tf2",  # repeatable once per branch
    commit = "<commit>",
    sha256 = "<sha256>",
)
```

### Upgrading SourceMod

1. Pick a commit on SourceMod's stable branch and inspect its submodule pointers:
   `git ls-tree <commit> public/amtl public/safetyhook sourcepawn`.
2. Update the commit SHAs and archive SHA256s in
   [`sourcemod/repositories.bzl`](../sourcemod/repositories.bzl).
3. Diff `sourcemod/sdk.BUILD.bazel` against upstream's `AMBuildScript` and
   `AMBuilder` files for added or removed source files, defines, or flags.
4. Run `bazel test //...` across target platforms and refresh any patch in
   [`patches/`](../patches/README.md) that no longer applies cleanly.

## Reproducibility

Builds produce identical outputs across machines and runs:

- **Pinned inputs**: every upstream archive, `.deb` sysroot package, and LLVM
  release is pinned by SHA256.
- **Fixed timestamps**: `spcomp` runs with `SOURCE_DATE_EPOCH=315532800`
  (`1980-01-01 00:00:00 UTC`), `sourcemod_tar` pins `mtree` entry mtimes
  (`2000-01-01 00:00:00 UTC`), numeric `uid`/`gid`, and `gzip:!timestamp`,
  `//linux` Clang redacts `__DATE__`, `__TIME__`, and `__TIMESTAMP__`, and
  source patches pin Metamod and SourceMod version timestamps (since native MSVC
  ignores `-D__DATE__` and `SOURCE_DATE_EPOCH`). Every patch and the reason it
  exists is documented in [`patches/README.md`](../patches/README.md).
- **Hermetic Linux compiler & sysroot**: registering `@rules_sourcemod//linux:all`
  isolates builds from the host compiler, headers, and glibc.

## Testing

```console
$ bazel test //...
```

What `//tests/...` checks:

- **Unit & bytecode tests**: `spshell_unit_test` exercises `sourcemod_test` and
  `SourcePawnInfo` propagation; `plugin_emits_sp1_bytecode_test` checks `.smx`
  output headers; `builtin_plugins_build_test` compiles every bundled SourceMod
  plugin.
- **Package layout tests**: transition single-branch, multi-branch, and
  `sourcemod_addon` targets to Linux (32- and 64-bit) and Windows platforms and
  verify output suffixes (`.ext.so`, `.ext.2.tf2.dll`), `x64/` placement,
  deduplicated `.autoload` paths, and companion file mappings.
- **Export & symbol closure tests**: `extension_hides_non_entry_exports_test`
  verifies the Linux `--version-script` hides non-entry symbols (including C++
  stdlib template instantiations), and `*_resolves_its_symbols_test` verifies
  self-contained shared libraries (`loader`, `logic`, `detours`, and
  engine-independent extensions) have no undefined dynamic symbols outside
  `DT_NEEDED`.
- **ABI floor test (`sourcemod_cstrike_glibc_floor_test`)**: inspects dynamic
  dependencies and symbol versions across every `.so` in `sourcemod_cstrike` and
  `test_ext`, failing if anything dynamically links `libstdc++.so` / `libgcc_s.so`
  or requires newer than `GLIBC_2.31`.
- **Preset build tests (`sourcemod_<game>_builds_test`)**: build every preset
  compatible with the active `--platforms` and skip the rest cleanly.

The Windows layout transition tests are tagged `manual` so plain Linux hosts do
not need a Windows toolchain; run them on Windows natively or on Linux with
`--extra_toolchains=@llvm_toolchain_windows_x86_32//:cc-toolchain-x86_32-windows`.
32-bit Linux and 32-bit Windows are target-only platforms in CI (`bazel build
//sourcemod/... //spcomp/...`), since Bazel test runners execute on 64-bit hosts.
