# Build Instructions

All commands are run from the repository root unless noted.

## Requirements

| Tool | Version | Notes |
|---|---|---|
| Godot | **4.3-stable** (standard, not .NET) | must match the export templates |
| Godot export templates | 4.3-stable | only `ios.zip` is needed for iOS |
| Python 3 + Pillow | any recent | only to regenerate icons |
| Python 3 + numpy, ffmpeg (libvorbis) | any recent | only to regenerate audio |
| Xcode | 15+ on macOS | only to compile/sign iOS builds |

Download Godot and templates from the official release page:
`https://github.com/godotengine/godot/releases/tag/4.3-stable`
(`Godot_v4.3-stable_<platform>.zip` and `Godot_v4.3-stable_export_templates.tpz`).
Install templates via the editor (*Editor → Manage Export Templates → Install from File*)
or unpack `templates/*` into:
- Linux: `~/.local/share/godot/export_templates/4.3.stable/`
- macOS: `~/Library/Application Support/Godot/export_templates/4.3.stable/`

## Play on desktop

```bash
godot --path Games/Grandma-Heard-That/Game
```

Open in the editor with `godot --editor --path Games/Grandma-Heard-That/Game`.
The first run imports assets (creates `.godot/`, which is git-ignored).

## Run the tests

```bash
Games/Grandma-Heard-That/Tests/run_tests.sh            # import + all tests
Games/Grandma-Heard-That/Tests/run_tests.sh microphone # only matching files
```

Set `GODOT=/path/to/godot` if it isn't on your PATH. A JUnit report is written to
`Games/Grandma-Heard-That/Tests/results/junit.xml`.

## Shared modules

```bash
Shared/tools/sync_shared.sh Games/Grandma-Heard-That           # copy Shared/* into Game/shared/
Shared/tools/sync_shared.sh Games/Grandma-Heard-That --check   # verify (CI does this)
```

Edit shared code in `Shared/`, never in `Game/shared/`.

## iOS

### 1. Icons

The supplied artwork is not in the public repo (rights pending). Put it at
`Games/Grandma-Heard-That/Assets/Art/grandma_key_art_source.jpg`, then:

```bash
python3 Games/Grandma-Heard-That/iOS/tools/generate_icons.py
```

Without the artwork, `--placeholder-if-missing` writes plain placeholder icons (validation
only — never ship them). The export script does this automatically if no icons exist.

### 2. Export the Xcode project (works on Linux, macOS, Windows)

```bash
APPLE_TEAM_ID=YOURTEAMID Games/Grandma-Heard-That/iOS/tools/export_xcode_project.sh debug
```

Without `APPLE_TEAM_ID` the placeholder `UNSIGNED00` is used, which is only suitable for
validating the export and for unsigned simulator builds. The committed
`export_presets.cfg` keeps the team ID empty on purpose. Output:
`build/grandma-heard-that/ios/GrandmaHeardThat.xcodeproj` (+ `.pck`, frameworks).

### 3. Compile (macOS only)

Simulator, no signing:

```bash
cd build/grandma-heard-that/ios
xcodebuild -project GrandmaHeardThat.xcodeproj -scheme GrandmaHeardThat -configuration Debug -sdk iphonesimulator -destination "generic/platform=iOS Simulator" CODE_SIGNING_ALLOWED=NO build
```

Device: open `GrandmaHeardThat.xcodeproj` in Xcode, select your team under *Signing &
Capabilities*, choose a connected device and Run. Bundle ID:
`com.ridiculousinteractive.grandmaheardthat` (placeholder — confirm before registering).

### Settings that matter for iOS (already configured)
- `audio/driver/enable_input = true`, `audio/general/ios/session_category = Play and Record`
- `privacy/microphone_usage_description` in the export preset
- Landscape (sensor) orientation, iPhone + iPad, iOS 14.0 minimum, Mobile renderer
- `include_filter = "*.json"` so data files ship in the `.pck`

## CI

- `.github/workflows/grandma-heard-that-ci.yml` — on changes under
  `Games/Grandma-Heard-That/**` or `Shared/**`: shared-module sync check, JSON validation,
  icon-pipeline check (placeholder icons, since the art isn't committed), headless import + all tests (JUnit artifact), then an unsigned Xcode-project
  export (artifact).
- `.github/workflows/grandma-heard-that-ios.yml` — manual / release-tag only, macOS:
  export + `xcodebuild` for the simulator without signing. **Not yet run.** Optional secret
  `APPLE_TEAM_ID`.

## Audio (only when changing sounds)

```bash
python3 Games/Grandma-Heard-That/Assets/Audio/tools/synth_audio.py Games/Grandma-Heard-That/Game/assets/audio
```

Deterministic; see `Assets/Audio/README.md`.

## Versioning & releases

Version lives in `Games/Grandma-Heard-That/VERSION`, `project.godot`
(`config/version`) and the export preset (`application/short_version`); bump all three.
Tag releases as `grandma-heard-that/vX.Y.Z`.
