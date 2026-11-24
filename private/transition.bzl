"""Platform transition rule that preserves `SourceModFilesInfo`."""

load("//private:files.bzl", "SourceModFilesInfo")

def _transition_platform_impl(_, attr):
    return {"//command_line_option:platforms": str(attr.target_platform)}

_transition_platform = transition(
    implementation = _transition_platform_impl,
    inputs = [],
    outputs = ["//command_line_option:platforms"],
)

def _platform_transition_pkg_impl(ctx):
    src = ctx.attr.src[0]
    providers = [DefaultInfo(files = src[DefaultInfo].files)]
    if SourceModFilesInfo in src:
        providers.append(src[SourceModFilesInfo])
    return providers

platform_transition_pkg = rule(
    implementation = _platform_transition_pkg_impl,
    doc = "Transitions `src` (preset, extension, plugin, addon, or binary) to `target_platform`, forwarding `DefaultInfo.files` and `SourceModFilesInfo`.",
    attrs = {
        "_allowlist_function_transition": attr.label(
            default = "@bazel_tools//tools/allowlists/function_transition_allowlist",
        ),
        "src": attr.label(
            cfg = _transition_platform,
            mandatory = True,
            doc = "Target to transition.",
        ),
        "target_platform": attr.label(
            mandatory = True,
            doc = "Destination platform label.",
        ),
    },
)
