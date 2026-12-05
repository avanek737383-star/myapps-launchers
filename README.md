# MyApps Launchers — archive snapshot

Clean snapshot pushed December 5, 2026. The source of truth remains the
originals on Andrew's Mac; this archive does not replace them.

## Layout

- The `.command` launcher files at the root are the live tiles from
  `~/Applications/MyApps Folders/MyApps/` — one per app in the MyApps hub.
- `hub/` holds the source for the MyApps hub app itself
  (`~/Applications/MyApps.app`): `main.swift` (the apps hub) and
  `main-folders.swift` (the Folder Shortcuts variant), plus the build and
  re-signing scripts. The hub enumerates the launcher folder at launch, so a
  new `.command` file becomes a new tile with no rebuild.

## Excluded from this snapshot

- All `*.bak-*` files — dated hand backups of individual launchers and of the
  hub sources.
- Two Finder aliases that live in the launcher folder (File Converter.app and
  Scam Defense Dashboard.app are symlinks to apps elsewhere; symlinks can't be
  archived here). The folder's zero-byte `Icon` file was also left out.
- Icon artwork (`.iconset` PNGs and `.icns` files) — binary assets; the
  snapshot push format carries text only.
- The compiled `MyApps.app` / `Folder Shortcuts.app` binaries themselves —
  their Swift source is what `hub/` preserves.

A secrets audit found no credentials or keys in any launcher or source file.
