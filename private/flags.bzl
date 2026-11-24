"""Shared C++ compiler flags, defines, and linker settings across SourceMod, Metamod, and HL2SDK."""

# Upstream AMBuild links all Windows deliverables (Metamod, SourceMod, spcomp,
# extensions) against the static MSVC CRT (/MT or /MTd) so DLLs do not depend
# on a separate msvcp140/vcruntime140 install. Ignored by Unix toolchains.
WINDOWS_CRT_FEATURES = ["static_link_msvcrt"]

# Silences compiler diagnostics when compiling pinned third-party C/C++ sources
# (@hl2sdk_*, @metamod_source, @sourcemod_sdk). User `sourcemod_extension`
# targets do not use this — they isolate SDK headers via `external_include_paths`
# (`-isystem`) so `-Wall` stays active on extension authors' own code.
THIRD_PARTY_WARNING_COPTS = select({
    Label("@rules_cc//cc/compiler:msvc-cl"): ["/W0"],
    # `-Wno-narrowing` accompanies `-w` because Clang promotes C++11 narrowing
    # (`0x80000000` -> `int` in HL2SDK `mathlib/sse.cpp`) to an error by default.
    "//conditions:default": [
        "-w",
        "-Wno-narrowing",
    ],
})

# Standard Win32 import libraries upstream's configure_msvc() links unconditionally.
UPSTREAM_WINDOWS_LINKOPTS = select({
    Label("@platforms//os:windows"): [
        "kernel32.lib",
        "user32.lib",
        "gdi32.lib",
        "winspool.lib",
        "comdlg32.lib",
        "advapi32.lib",
        "shell32.lib",
        "ole32.lib",
        "oleaut32.lib",
        "uuid.lib",
        "odbc32.lib",
        "odbccp32.lib",
    ],
    "//conditions:default": [],
})

# Maps MSVC-spelled C string functions used across Metamod and SourceMod headers.
POSIX_COMPAT_DEFINES = [
    "stricmp=strcasecmp",
    "_stricmp=strcasecmp",
    "_snprintf=snprintf",
    "_vsnprintf=vsnprintf",
    "HAVE_STDINT_H",
    "GNUC",
]

_MSVC_COMMON_DEFINES = [
    "WIN32",
    "_WINDOWS",
    "_CRT_SECURE_NO_DEPRECATE",
    "_CRT_SECURE_NO_WARNINGS",
    "_CRT_NONSTDC_NO_DEPRECATE",
    "_ITERATOR_DEBUG_LEVEL=0",
    "COMPILER_MSVC",
]

SOURCEMOD_PLATFORM_DEFINES = select({
    Label("@rules_sourcemod//platforms:is_windows_x86_64"): _MSVC_COMMON_DEFINES + ["WIN64", "COMPILER_MSVC64"],
    Label("@platforms//os:windows"): _MSVC_COMMON_DEFINES + ["COMPILER_MSVC32"],
    "//conditions:default": ["_LINUX", "POSIX", "COMPILER_GCC"] + POSIX_COMPAT_DEFINES,
})

# Shared compiler and linker flags for SourceMod server components and bundled extensions.
SERVER_COPTS = select({
    Label("@rules_cc//cc/compiler:msvc-cl"): ["/EHsc", "/GR-", "/Oy-", "/std:c++17"],
    "//conditions:default": [
        "-std=c++17",
        "-Wno-register",
        "-fPIC",
        "-fno-strict-aliasing",
        "-fno-rtti",
        "-fno-omit-frame-pointer",
        "-fvisibility=hidden",
        "-fvisibility-inlines-hidden",
    ],
}) + THIRD_PARTY_WARNING_COPTS

SERVER_LINKOPTS = select({
    Label("@platforms//os:linux"): ["-lpthread", "-lrt", "-ldl"],
    "//conditions:default": [],
}) + UPSTREAM_WINDOWS_LINKOPTS
