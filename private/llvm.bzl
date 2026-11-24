"""Pinned Linux x86_64 LLVM release and pruning helper shared by //linux and //windows."""

# Pinned to LLVM 23.1.2+ so modern MSVC STL headers pass their _EMIT_STL_ERROR
# version gate and lld-link does not dynamically link legacy libxml2.so.2.
LLVM_VERSION = "23.1.6"
LLVM_MAJOR = LLVM_VERSION.split(".")[0]
LLVM_URL = "https://github.com/llvm/llvm-project/releases/download/llvmorg-{ver}/LLVM-{ver}-Linux-X64.tar.xz".format(ver = LLVM_VERSION)
LLVM_SHA256 = "bd4d1c434ff69ef06d19e7934c04708da677e5f2eb51f5bcf052ab91818f0094"
LLVM_STRIP_PREFIX = "LLVM-{}-Linux-X64".format(LLVM_VERSION)

# Everything the toolchains in //linux:toolchain.bzl and //windows:toolchain.bzl
# run, plus the binaries those names symlink to (clang-<major>, lld, llvm-ar, ...).
_BIN = [
    "clang",
    "clang-cl",
    "clang-cpp",
    "ld.lld",
    "lld",
    "lld-link",
    "llvm-ar",
    "llvm-cov",
    "llvm-dwp",
    "llvm-lib",
    "llvm-nm",
    "llvm-objcopy",
    "llvm-objdump",
    "llvm-profdata",
    "llvm-strip",
]

def prune_llvm(rctx, llvm_major):
    """Deletes all of an LLVM release but the tools in `_BIN` and clang's resource directory.

    A full release is over 11 GB, mostly flang, MLIR, and static libraries.

    Args:
      rctx: Repository context whose root holds the extracted release.
      llvm_major: LLVM major version.
    """
    keep = {
        ".": ["bin", "lib"],
        "bin": _BIN + ["clang-" + llvm_major],
        "lib": ["clang"],
    }
    for directory, names in keep.items():
        for entry in rctx.path(directory).readdir():
            if entry.basename not in names:
                rctx.delete(entry)
