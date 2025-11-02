# Life HUD Tech Stack

## Application Framework
- **Flutter 3.x (Dart)** for a single codebase targeting Windows, macOS, and Android while keeping future iOS support feasible.
- **State management:** Riverpod (or Bloc as a fallback) with feature-first module organization and `freezed`/`json_serializable` for immutable models and serialization.

## Offline-First Data Layer
- **Storage layout:** File-backed JSON store rooted at the Life Hud data directory (`%USERPROFILE%/.lifehud`, `~/.lifehud`, Android `context.getFilesDir()/lifehud`) with a `task-config.json` file plus per-task folders containing `active.json` and archive subdirectories (`<completion-year>-<completion-month>/<completion-day>-<completion-hour>-<uuid>.json`).
- **Device identity:** Generate a persistent UUIDv7 on first launch (`device-info.json`) and inject it into audit metadata for every write operation.
- **Serialization:** Dart data classes (`freezed`) with custom serializers that guard against schema drift and support migration hooks.
- **Schema reference:** Maintain shared definitions in `json-schemas.md` to keep runtime models aligned with on-disk documents.
- **Data integrity:** Write via temp-file + validation + atomic rename, layer in checksums/versions, and reserve optional encryption wrapper for future sensitive data.
- **Repositories:** Abstraction layer that hides the file-system details while preserving a path to future remote adapters.

## Scheduling & Notifications
- **Recurrence engine:** Shared Dart package that interprets cron-like expressions and expands upcoming occurrences inside an isolate.
- **Schedule UI:** Guided builders and presets that generate cron strings without displaying raw syntax to end users.
- **Local scheduling:** `flutter_local_notifications` for foreground/background reminders; `android_alarm_manager_plus` for Android background triggers; macOS/Windows leverage platform notification APIs via Flutter plugins.

## Desktop Overlay Implementation
- **Window control:** `window_manager` + `bitsdojo_window` (Windows) and `window_manager` + AppKit channel integrations (macOS) to position, pin, and manage the translucent hover overlay.
- **Visual effects:** Flutter `BackdropFilter`/shader-based opacity transitions synchronized with hover dwell timers.

## Build & Distribution
- **Windows:** MSIX or installer built via `msix` Flutter plugin for sideloading.
- **macOS:** Notarized DMG created with `create-dmg` (or `appdmg`) scripts; Developer ID signing via `codesign` and `notarytool`.
- **Android:** Sideloadable APK/AAB produced through `flutter build apk` with Gradle signing configs.
- **Local dev:** Default to `flutter run` during implementation; add manual install packaging steps to `README.md` once ready for distribution.

## Tooling & Automation
- **CI/CD:** GitHub Actions matrices for macOS, Windows, and Android artifacts; notarization steps scripted for mac builds.
- **Testing:** `flutter_test` unit tests, golden tests for UI opacity tiers, and `integration_test` suites for end-to-end flows; require new features to land with accompanying automated coverage.
- **Crash & analytics:** Sentry (or Firebase Crashlytics) integrated with offline caching and deferred upload once online.

## Future Connectivity
- Retain hooks for optional sync providers (e.g., Supabase Edge Functions, Firebase) without impacting offline-first operation and assume TLS-secured HTTPS endpoints for any remote transport.
- Event log replay and conflict resolution planned for when remote sync becomes a priority.
