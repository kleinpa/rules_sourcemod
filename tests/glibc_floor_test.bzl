"""Asserts shipped Linux binaries link C++ runtimes statically and stay at or below the glibc floor.

With the hermetic toolchain (//linux), `libstdc++` and `libgcc_eh` are linked
statically with hidden symbols and glibc is capped at Debian bullseye's 2.31.
A host toolchain (@local_config_cc) links `libstdc++.so.6` dynamically and
targets the host's glibc, failing this test as intended.
"""

load("@bazel_skylib//rules:build_test.bzl", "build_test")

# Prints the highest `<prefix>_<version>` symbol version any of $libs needs.
_MAX_VERSION = (
    "objdump -T $$libs | grep -o '{prefix}_[0-9.]*' | sed 's/{prefix}_//' | " +
    "sort -uV | tail -n1"
)

def glibc_floor_test(name, srcs, glibc = "2.31"):
    """Checks every `.so` among `srcs` (e.g. a whole game-server preset)."""
    check = name + "_versions"
    native.genrule(
        name = check,
        srcs = srcs,
        outs = [check + ".txt"],
        cmd = (
            "libs=$$(printf '%s\\n' $(SRCS) | grep '\\.so$$') && " +
            "glibc=$$({glibc_max}) && " +
            "bad_needed=$$(readelf -d $$libs | grep -E '\\(NEEDED\\).*\\[(libstdc\\+\\+|libgcc_s)\\.so' || true) && " +
            "cxx_vers=$$(objdump -T $$libs | grep -oE '(GLIBCXX|CXXABI)_[0-9.]+' | sort -uV || true) && " +
            'if [ -n "$$bad_needed" ] || [ -n "$$cxx_vers" ]; then ' +
            'echo "expected static C++ runtime (no libstdc++/libgcc_s DT_NEEDED or GLIBCXX/CXXABI imports)" >&2 && ' +
            '[ -n "$$bad_needed" ] && echo "$$bad_needed" >&2; ' +
            '[ -n "$$cxx_vers" ] && echo "$$cxx_vers" >&2; ' +
            "exit 1; fi && " +
            'newer() {{ [ -n "$$2" ] && [ "$$(printf \'%s\\n\' $$1 $$2 | sort -V | tail -n1)" != "$$1" ]; }} && ' +
            'if newer {glibc} "$$glibc"; then ' +
            'echo "needs GLIBC_$$glibc; floor is GLIBC_{glibc}" >&2 && ' +
            "objdump -T $$libs | grep -oE 'GLIBC_[0-9.]+\\)? +[^ ]+$$' | sort -uV | tail -n20 >&2 && exit 1; fi && " +
            'echo "GLIBC_$$glibc static-libstdc++" > $@'
        ).format(
            glibc = glibc,
            glibc_max = _MAX_VERSION.format(prefix = "GLIBC"),
        ),
        target_compatible_with = ["@platforms//os:linux"],
        testonly = True,
    )
    build_test(
        name = name,
        targets = [":" + check],
    )
