// Exercises `@rules_sourcemod//sourcemod:detours` (`CDetour` + `safetyhook`),
// verifies our `smsdk_config.h` is not shadowed by `detours`'s internal config,
// and defines symbols that `--version-script` must keep out of `.dynsym`.
#define SMEXT_ENABLE_GAMECONF
#include "smsdk_ext.h"
#include <CDetour/detours.h>

#include <string>
#include <vector>

static_assert(
    sizeof(SMEXT_CONF_LOGTAG) == sizeof("TEST"),
    "extension's own smsdk_config.h must win on the include path");

#ifndef _WIN32
__attribute__((visibility("default")))
#endif
int LeakedSymbolThatVersionScriptMustHide() {
  std::vector<std::string> items{"alpha", "beta"};
  return static_cast<int>(items.size());
}

DETOUR_DECL_STATIC1(SampleTarget, int, int, x) {
  return DETOUR_STATIC_CALL(SampleTarget)(x + LeakedSymbolThatVersionScriptMustHide());
}

namespace {
class DetourTestExtension : public SDKExtension {
 public:
  bool SDK_OnLoad(char *, size_t, bool) override {
    CDetourManager::Init(smutils->GetScriptingEngine(), nullptr);
    CDetour *d = CDetourManager::CreateDetour(
        reinterpret_cast<void *>(&SampleTarget),
        reinterpret_cast<void **>(&SampleTarget_Actual),
        static_cast<void *>(nullptr));
    if (d != nullptr) {
      d->Destroy();
    }
    return true;
  }
};

DetourTestExtension g_detour_test_extension;
}  // namespace

SMEXT_LINK(&g_detour_test_extension);
