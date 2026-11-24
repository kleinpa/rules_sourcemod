"""sourcemod_game_server — compiles SourceMod + Metamod for a game server image.

Private to //sourcemod; depend on the ready-made presets in //sourcemod:BUILD.bazel
(`sourcemod_cstrike`, `sourcemod_tf2`, `sourcemod_hl2dm`, `sourcemod_dods`,
`sourcemod_l4d2`, `sourcemod_sdk2013`, `sourcemod_ep1`).
Bundled SourcePawn plugins are intentionally omitted so deployments pick only
what they want via `//sourcemod:plugin_<name>`.
"""

load("@rules_cc//cc:defs.bzl", "cc_binary")
load("//hl2sdk:repositories.bzl", "HL2SDK_BRANCHES", "branch_target_compatible_with")
load("//private:files.bzl", "SourceModFilesInfo", "record_sourcemod_entry")
load("//private:flags.bzl", "SERVER_COPTS", "SERVER_LINKOPTS", "WINDOWS_CRT_FEATURES")
load("//private:shared_lib.bzl", "shared_lib_output")

visibility("private")

_SM = "@sourcemod_sdk"
_X86_64 = "@platforms//cpu:x86_64"
_WINDOWS = "@platforms//os:windows"
_WINDOWS_X86_64 = "@rules_sourcemod//platforms:is_windows_x86_64"
_PRIVATE = ["//visibility:private"]

# Branches for which upstream ships a dedicated `extensions/<game>` binary.
_GAME_EXTENSIONS = {
    "css": "cstrike",
    "tf2": "tf2",
}

def _repo_rel_path(f):
    p = f.short_path
    if p.startswith("../"):
        parts = p.split("/", 2)
        return parts[2] if len(parts) > 2 else ""
    return p

def _single_file(target):
    files = target[DefaultInfo].files.to_list()
    if len(files) != 1:
        fail("expected single file from {}, got {}".format(target.label, files))
    return files[0]

def _sourcemod_preset_impl(ctx):
    where = "sourcemod_game_server '{}'".format(ctx.label.name)
    is_windows = ctx.target_platform_has_constraint(
        ctx.attr._windows_constraint[platform_common.ConstraintValueInfo],
    )
    is_x86_64 = ctx.target_platform_has_constraint(
        ctx.attr._x86_64_constraint[platform_common.ConstraintValueInfo],
    )
    ext = ctx.attr.engine_ext
    lib_suffix = "dll" if is_windows else "so"

    entries = {}
    all_files = []

    def add(dest, mode, f):
        record_sourcemod_entry(where, entries, dest, mode, f)
        all_files.append(f)

    # Loader always installs in bin/ (never bin/x64/), taking an .x64 stem on 64-bit.
    loader_stem = "sourcemod_mm.x64" if is_x86_64 else "sourcemod_mm"
    add(
        "addons/sourcemod/bin/{}.{}".format(loader_stem, lib_suffix),
        "0755",
        _single_file(ctx.attr.loader),
    )

    # Core, logic, and SourcePawn runtime (`sourcepawn.vm` on x64, `sourcepawn.jit.x86` on x86).
    bin_dir = "addons/sourcemod/bin/x64" if is_x86_64 else "addons/sourcemod/bin"
    vm_stem = "sourcepawn.vm" if is_x86_64 else "sourcepawn.jit.x86"
    add("{}/sourcemod.{}.{}".format(bin_dir, ext, lib_suffix), "0755", _single_file(ctx.attr.core))
    add("{}/sourcemod.logic.{}".format(bin_dir, lib_suffix), "0755", _single_file(ctx.attr.logic))
    add("{}/{}.{}".format(bin_dir, vm_stem, lib_suffix), "0755", _single_file(ctx.attr.sourcepawn_vm))

    # Extensions.
    ext_dir = "addons/sourcemod/extensions/x64" if is_x86_64 else "addons/sourcemod/extensions"
    for target, stem in ctx.attr.extensions.items():
        add("{}/{}.{}".format(ext_dir, stem, lib_suffix), "0755", _single_file(target))

    # Autoload sentinels always live in top-level extensions/, never extensions/x64/.
    for f in ctx.files.autoloads:
        add("addons/sourcemod/extensions/" + f.basename, "0644", f)

    # Stock configs/, gamedata/, and translations/.
    for f in ctx.files.data_files:
        add("addons/sourcemod/" + _repo_rel_path(f), "0644", f)

    # Stock cfg/sourcemod/*.cfg.
    for f in ctx.files.cfg_files:
        rel = _repo_rel_path(f).removeprefix("configs/cfg/")
        add("cfg/sourcemod/" + rel, "0644", f)

    # Metamod VDFs and binaries.
    add("addons/metamod/sourcemod.vdf", "0644", ctx.file.sourcemod_vdf)
    if is_x86_64 and is_windows:
        mm_bin_dir = "addons/metamod/bin/win64"
        mm_vdf_name = "addons/metamod_win64.vdf"
    elif is_x86_64:
        mm_bin_dir = "addons/metamod/bin/linux64"
        mm_vdf_name = "addons/metamod_x64.vdf"
    else:
        mm_bin_dir = "addons/metamod/bin"
        mm_vdf_name = "addons/metamod.vdf"

    add("{}/metamod.{}.{}".format(mm_bin_dir, ext, lib_suffix), "0755", _single_file(ctx.attr.metamod_core))
    add("{}/server.{}".format(mm_bin_dir, lib_suffix), "0755", _single_file(ctx.attr.metamod_loader))
    add(mm_vdf_name, "0644", ctx.file.metamod_vdf)

    return [
        DefaultInfo(files = depset(all_files)),
        SourceModFilesInfo(entries = entries),
    ]

_sourcemod_preset = rule(
    implementation = _sourcemod_preset_impl,
    doc = "Assembles a SourceMod + Metamod game-server preset with `SourceModFilesInfo`.",
    attrs = {
        "autoloads": attr.label_list(allow_files = True, mandatory = True),
        "cfg_files": attr.label_list(allow_files = True, mandatory = True),
        "core": attr.label(mandatory = True),
        "data_files": attr.label_list(allow_files = True, mandatory = True),
        "engine_ext": attr.string(mandatory = True),
        "extensions": attr.label_keyed_string_dict(mandatory = True),
        "loader": attr.label(mandatory = True),
        "logic": attr.label(mandatory = True),
        "metamod_core": attr.label(mandatory = True),
        "metamod_loader": attr.label(mandatory = True),
        "metamod_vdf": attr.label(allow_single_file = True, mandatory = True),
        "sourcemod_vdf": attr.label(allow_single_file = True, mandatory = True),
        "sourcepawn_vm": attr.label(mandatory = True),
        "_windows_constraint": attr.label(default = Label("@platforms//os:windows")),
        "_x86_64_constraint": attr.label(default = Label("@platforms//cpu:x86_64")),
    },
    provides = [SourceModFilesInfo],
)

def _shared_lib(name, srcs, deps, target_compatible_with, defines = []):
    """Compiles per-engine `srcs` into a `linkshared` `cc_binary` and narrows output to `.so`/`.dll`."""
    cc_binary(
        name = name + "_bin",
        srcs = srcs,
        copts = SERVER_COPTS,
        defines = defines,
        features = WINDOWS_CRT_FEATURES,
        linkopts = SERVER_LINKOPTS,
        linkshared = True,
        deps = deps,
        target_compatible_with = target_compatible_with,
        visibility = _PRIVATE,
    )
    shared_lib_output(
        name = name,
        binary = ":" + name + "_bin",
        target_compatible_with = target_compatible_with,
        visibility = _PRIVATE,
    )

def sourcemod_game_server(name, branch, visibility = None):
    """Compiles SourceMod + Metamod for `branch` into a `SourceModFilesInfo` preset."""
    spec = HL2SDK_BRANCHES[branch]
    ext = spec["extension"]
    game = _GAME_EXTENSIONS.get(branch)
    compat = branch_target_compatible_with(spec)
    hl2sdk = "@hl2sdk_{}//:hl2sdk".format(branch)
    p = name + "_"

    # Per-engine SourceMod core and HL2SDK-linked extensions.
    _shared_lib(
        name = p + "core",
        srcs = [_SM + "//:core_srcs"],
        defines = select({
            "@rules_cc//cc/compiler:msvc-cl": ["_ALLOW_KEYWORD_MACROS"],
            "//conditions:default": [],
        }),
        deps = [_SM + "//:sm_root_hdrs", hl2sdk],
        target_compatible_with = compat,
    )
    _shared_lib(
        name = p + "sdktools",
        srcs = [_SM + "//:sdktools_srcs"],
        defines = ["HAVE_STRING_H", "HOOKING_ENABLED"],
        deps = [_SM + "//:sdktools_hdrs", hl2sdk, "@hl2sdk_{}//:hl2sdk_game_server".format(branch)],
        target_compatible_with = compat,
    )
    _shared_lib(
        name = p + "sdkhooks",
        srcs = [_SM + "//:sdkhooks_srcs"],
        deps = [_SM + "//:sdkhooks_hdrs", hl2sdk],
        target_compatible_with = compat,
    )
    if game:
        _shared_lib(
            name = p + "game",
            srcs = [_SM + "//:{}_srcs".format(game)],
            defines = ["HAVE_STRING_H"],
            deps = [_SM + "//:{}_hdrs".format(game), hl2sdk],
            target_compatible_with = compat,
        )

    ext_stems = {
        ":" + p + "sdktools": "sdktools.ext." + ext,
        ":" + p + "sdkhooks": "sdkhooks.ext." + ext,
        _SM + "//:topmenus": "topmenus.ext",
        _SM + "//:bintools": "bintools.ext",
        _SM + "//:clientprefs": "clientprefs.ext",
        _SM + "//:sqlite": "dbi.sqlite.ext",
        _SM + "//:geoip": "geoip.ext",
        _SM + "//:regex": "regex.ext",
        _SM + "//:webternet": "webternet.ext",
    }
    autoload_srcs = [
        _SM + "//:sdktools.autoload",
        _SM + "//:sdkhooks.autoload",
        _SM + "//:topmenus.autoload",
        _SM + "//:bintools.autoload",
    ]
    if game:
        ext_stems[":" + p + "game"] = "game.{}.ext.{}".format(game, ext)
        autoload_srcs.append(_SM + "//:game.{}.autoload".format(game))

    # Upstream builds dhooks on Linux x86 and Windows x86/x64, skipping Linux x64.
    ext_stems_with_dhooks = dict(ext_stems, **{_SM + "//:dhooks": "dhooks.ext"})

    _sourcemod_preset(
        name = name,
        autoloads = autoload_srcs,
        cfg_files = [_SM + "//:configs_cfg"],
        core = ":" + p + "core",
        data_files = [
            _SM + "//:configs",
            _SM + "//:gamedata",
            _SM + "//:translations",
        ],
        engine_ext = ext,
        extensions = select({
            "@rules_sourcemod//platforms:is_linux_x86_64": ext_stems,
            "//conditions:default": ext_stems_with_dhooks,
        }),
        loader = _SM + "//:loader",
        logic = _SM + "//:logic",
        metamod_core = "@metamod_source//:metamod_core_" + branch,
        metamod_loader = "@metamod_source//:metamod_loader",
        metamod_vdf = select({
            _WINDOWS_X86_64: "@metamod_source//:support/metamod_win64.vdf",
            _X86_64: "@metamod_source//:support/metamod_linux64.vdf",
            "//conditions:default": "@metamod_source//:support/metamod.vdf",
        }),
        sourcemod_vdf = _SM + "//:sourcemod_vdf",
        sourcepawn_vm = _SM + "//:sourcepawn_vm_shared",
        target_compatible_with = compat,
        visibility = visibility,
    )
