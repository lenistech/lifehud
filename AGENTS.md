# Repository Guidelines

## Project Structure & Module Organization
- `lib/` — Flutter/Dart application code, organized by feature modules (e.g., `tasks/`, `overlay/`, `storage/`).
- `test/` & `integration_test/` — unit, widget, and integration coverage. Mirror lib structure when possible.
- `docs/` — product documentation (`requirements.md`, `tech-stack.md`, `json-schemas.md`).
- Platform builds live under `windows/`, `macos/`, and `android/`. Generated artifacts and installer scripts stay out of version control.

## Build, Test, and Development Commands
- `flutter pub get` — install/update dependencies.
- `flutter run -d macos` (or `windows`, `android`) — launch Life Hud locally without packaging.
- `flutter test` — execute unit/widget tests.
- `flutter test integration_test` — run integration suites.
- `dart format lib test integration_test` — enforce formatting (CI will fail otherwise).

## Coding Style & Naming Conventions
- Follow Dart style: 2-space indentation, lowerCamelCase for variables/functions, UpperCamelCase for types.
- Keep feature modules self-contained; share models via `lib/shared/` when unavoidable.
- Prefer immutable data classes generated via `freezed`; JSON models must align with `json-schemas.md`.
- Store files and folders using kebab-case (e.g., `lifehud-overlay`); task IDs use UUIDv7.

## Testing Guidelines
- Cover each feature with at least one automated test (unit/widget/integration) before merging.
- Name tests after the behavior: `tasks_repository_test.dart`, `overlay_hover_test.dart`.
- Include persistence tests ensuring temp-write + atomic rename logic works.
- Golden tests capture opacity tier visuals; update references intentionally with review.

## Commit & Pull Request Guidelines
- Use conventional-style prefixes when practical (`feat:`, `fix:`, `chore:`). Keep subject lines under 72 characters.
- Squash commits before merge unless history adds clarity.
- PRs must describe scope, testing evidence (`flutter test` output), and reference relevant docs/issues.
- Include screenshots or short clips when UI changes affect the HUD or overlay.

## Security & Configuration Tips
- Never commit `.lifehud` data directories or generated JSON artifacts.
- Device IDs live in `device-info.json`; treat them as diagnostic identifiers, not secrets.
- Assume TLS (HTTPS) for future sync endpoints; document any config changes in `README.md`.
