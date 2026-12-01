# iOS / iPadOS — Grandma Heard That!

First release platform. The Godot project in `../Game` exports to an Xcode project.

| Item | Where |
|---|---|
| Export preset ("iOS") | `../Game/export_presets.cfg` |
| Icon generator (supplied art → every iOS size, no edits) | `tools/generate_icons.py` |
| Xcode asset catalogue copy (for native use) | `AppIcon.appiconset/` (`Contents.json` committed; PNGs generated locally — art not in the public repo) |
| Xcode project export (any OS) | `tools/export_xcode_project.sh` |
| Simulator build workflow (macOS, manual, unverified) | `/.github/workflows/grandma-heard-that-ios.yml` |

Configured: iPhone + iPad, landscape (sensor), iOS 14.0+, arm64, Mobile renderer,
microphone usage description, Play-and-Record audio session, privacy manifest with no data
collection or tracking, dark launch-screen background.

**Verified here:** Xcode project export on Linux (contents inspected).
**Not verified:** compile, signing, simulator, devices. See
`../Documentation/BUILD.md` and `../Documentation/KNOWN_LIMITATIONS.md`.

Before any distribution: confirm artwork rights, supply a ≥1024 px icon master, choose
the final bundle ID and team.
