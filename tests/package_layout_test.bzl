"""Analysis tests for the rules_pkg install paths declared by extensions, plugins, and addons."""

load("@bazel_skylib//lib:unittest.bzl", "analysistest", "asserts")
load("@rules_pkg//pkg:providers.bzl", "PackageFilegroupInfo", "PackageFilesInfo")

def _install_paths(env):
    target = analysistest.target_under_test(env)
    if PackageFilegroupInfo in target:
        paths = []
        for pfi, _ in target[PackageFilegroupInfo].pkg_files:
            paths.extend(pfi.dest_src_map.keys())
        return sorted(paths)
    return sorted(target[PackageFilesInfo].dest_src_map.keys())

def _layout_test_impl(ctx):
    env = analysistest.begin(ctx)
    asserts.equals(env, sorted(ctx.attr.expected_paths), _install_paths(env))
    return analysistest.end(env)

def _make_platform_layout_test(platform):
    return analysistest.make(
        _layout_test_impl,
        attrs = {"expected_paths": attr.string_list(mandatory = True)},
        config_settings = {
            "//command_line_option:platforms": str(Label(platform)),
        },
    )

extension_linux_suffix_test = _make_platform_layout_test("//platforms:linux_x86_64")
extension_linux32_suffix_test = _make_platform_layout_test("//platforms:linux_x86_32")
extension_windows_suffix_test = _make_platform_layout_test("//platforms:windows_x86_32")
addon_layout_test = analysistest.make(
    _layout_test_impl,
    attrs = {"expected_paths": attr.string_list(mandatory = True)},
)

def _plugin_layout_test_impl(ctx):
    env = analysistest.begin(ctx)
    asserts.equals(
        env,
        ["addons/sourcemod/plugins/test_plugin.smx"],
        _install_paths(env),
    )
    return analysistest.end(env)

plugin_layout_test = analysistest.make(_plugin_layout_test_impl)
