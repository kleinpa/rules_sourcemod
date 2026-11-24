"""Provider and helpers for mod-directory-relative SourceMod file layouts."""

SourceModFilesInfo = provider(
    doc = "Mod-directory-relative install layout for SourceMod plugins, extensions, addons, and presets.",
    fields = {
        "entries": "dict[str, tuple[str, File]] mapping mod-relative destination path to `(mode, File)`.",
    },
)

def record_sourcemod_entry(where, entries, dest, mode, src):
    """Inserts `(mode, src)` at `dest`, deduplicating `.autoload` and rejecting conflicts."""
    dest = dest.strip("/")
    if not dest:
        fail("{}: empty destination path for '{}'".format(where, src.short_path))
    if dest in entries:
        existing_mode, existing_src = entries[dest]
        if existing_src == src or dest.endswith(".autoload"):
            return
        fail("{}: conflicting files mapped to '{}': {} vs {}".format(
            where,
            dest,
            existing_src.short_path,
            src.short_path,
        ))
    entries[dest] = (mode, src)

def collect_sourcemod_deps(where, deps):
    """Merges `SourceModFilesInfo` from `deps` into a new `dict[str, tuple[str, File]]`."""
    entries = {}
    for dep in deps:
        if SourceModFilesInfo not in dep:
            fail("{}: dep '{}' must provide SourceModFilesInfo".format(where, dep.label))
        for dest, (mode, src) in dep[SourceModFilesInfo].entries.items():
            record_sourcemod_entry(where, entries, dest, mode, src)
    return entries
