// Fixture for rules_sourcemod analysis and `-Werror` tests. Exercises both
// SourceMod headers and (when `branch`/`branches` is set) HL2SDK + Metamod
// headers to ensure `external_include_paths` keeps user builds warning-free.
#include "smsdk_ext.h"

#if defined(SOURCE_ENGINE) && !defined(_WIN32)
#include <ISmmPlugin.h>
#include <eiface.h>
#include <filesystem.h>
#endif

namespace {
SDKExtension g_test_extension;
}  // namespace

SMEXT_LINK(&g_test_extension);
