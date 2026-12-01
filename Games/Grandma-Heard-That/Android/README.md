# Android — not distributed yet

Android is a planned second platform. Nothing here is built or shipped in 0.1.0.

Compatibility already preserved:
- All gameplay is cross-platform GDScript; no iOS-only code paths in gameplay.
- Mobile renderer with ETC2/ASTC texture import enabled.
- The microphone backend already calls
  `OS.request_permission("android.permission.RECORD_AUDIO")`; the monitor's
  no-signal timeout covers a refusal.
- Touch controls, gamepad support and the 30 FPS battery saver work the same way.
- Local-only save in `user://`.

To add later: an "Android" export preset (package name, RECORD_AUDIO permission, adaptive
icon foreground/background from the key art once rights are confirmed), a path-filtered
workflow `grandma-heard-that-android.yml`, and device testing (audio latency and
microphone behaviour vary widely across Android devices).
