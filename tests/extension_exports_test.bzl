"""Asserts that a Linux `sourcemod_extension` exports only the expected entry points."""

load("@bazel_skylib//rules:build_test.bzl", "build_test")

def extension_exports_test(name, ext, expected_exports = ["GetSMExtAPI"]):
    check = name + "_exports"
    expected = "\\n".join(sorted(expected_exports))
    native.genrule(
        name = check,
        srcs = [ext],
        outs = [check + ".txt"],
        cmd = (
            'so=$$(printf "%s\\n" $(SRCS) | grep "\\.so$$") && ' +
            'actual=$$(nm -D --defined-only "$$so" | sed "s/.* //" | sed "s/@.*//" | sort -u) && ' +
            'expected=$$(printf "{expected}\\n") && ' +
            'if [ "$$actual" != "$$expected" ]; then ' +
            'echo "{ext}: unexpected dynamic exports:" >&2 && ' +
            'echo "expected: $$expected" >&2 && ' +
            'echo "actual:   $$actual" >&2 && exit 1; fi && ' +
            'echo "$$actual" > $@'
        ).format(
            ext = ext,
            expected = expected,
        ),
        target_compatible_with = ["@platforms//os:linux"],
        testonly = True,
    )
    build_test(
        name = name,
        targets = [":" + check],
    )
