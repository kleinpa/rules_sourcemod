# Ideas

Unimplemented proposals for `rules_sourcemod`. Upstream facts refer to the
commits pinned in `sourcemod/repositories.bzl` and `hl2sdk/repositories.bzl`
unless noted.

| Area              | Document                                                 | Proposal                                                               |
| ----------------- | -------------------------------------------------------- | ---------------------------------------------------------------------- |
| Addon authoring   | [better-examples.md](better-examples.md)                 | Standalone consumer template and CI test                               |
| Developer tooling | [sourcemod-test-natives.md](sourcemod-test-natives.md)   | Call SourceMod natives in `sourcemod_test`                             |
| Developer tooling | [sourcepawn-lsp.md](sourcepawn-lsp.md)                   | Generate editor config for SourcePawn Studio                           |
| Server builds     | [all-branches.md](all-branches.md)                       | Support the remaining Source 1 HL2SDK branches (`csgo`, `l4d`, `bms`, `insurgency`, ...) |
| Server builds     | [build-parity.md](build-parity.md)                       | Optional extensions (`updater`, `pgsql`, `mysql`), `ep1` VDF, resources |
| Server builds     | [sourcemod-1.13.md](sourcemod-1.13.md)                   | Upgrade to SourceMod 1.13, with or without SourcePawn 2                |
| Toolchains        | [platform-quirks.md](platform-quirks.md)                 | Cross-compile all branches + `windows_x86_64` from Linux, shared LLVM  |
| Toolchains        | [reducing-patches.md](reducing-patches.md)               | Trade-offs for eliminating remaining `patches/*.patch`                 |
