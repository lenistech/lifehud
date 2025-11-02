# Life HUD Requirements

Life Hud (also referenced as `lifehud`) requirements and scope.

## Target Platforms
- **Primary release:** Windows 10+, macOS 13 Ventura+, and Android 12+ native clients to support day-one cross-desktop functionality and faster local iteration on macOS hardware.
- **Distribution approach:** Provide sideloaded installers for Windows and Android, and manual macOS builds (Developer ID notarization optional) until the final release targets official store listings.
- **Future roadmap:** iOS 16+ support targeted for a later milestone once desktop and Android experiences stabilize.
- **Implementation reference:** See `tech-stack.md` for stack selections aligned with these platform goals.

## Core Experience
- Present a "Today" task list as the default landing view showing all tasks due on the current calendar date.
- Surface upcoming tasks based on their configured lead-time visibility so users see what is coming next without leaving the main list.
- Allow users to add free-form notes to each task occurrence.
- Support marking any task occurrence as completed, relocating it to a dedicated "History" tab while preserving its details and notes.
- Enable editing notes even after a task occurrence is moved into history.
- Ensure the full experience (viewing, editing, scheduling, history) functions without network connectivity.

## Scheduling & Recurrence
- Support both one-time and recurring tasks.
- Provide a cron-like rules engine to describe recurrence patterns (e.g., daily, weekly, monthly, custom expressions).
- Hide raw cron syntax from the UI by offering guided schedule builders and presets, while retaining cron strings in storage for power-user edits.
- Wrap the cron configuration in an approachable UI that guides non-technical users through common patterns while keeping advanced options available.

## Task Visibility & Opacity Controls
- Default display: tasks due in 0 days (today) render at 100% opacity.
- Allow users to define up to two additional opacity tiers for upcoming tasks, each with:
  - A configurable day-range threshold (e.g., show at opacity tier 2 when due within 7 days).
  - A configurable opacity percentage (e.g., 85%).
- Apply opacity tiers consistently across Windows, macOS, and Android experiences.

## Task History & Details
- Maintain a "History" tab that lists completed task occurrences in reverse chronological order.
- Selecting any historical task should reveal all notes captured before completion.
- Provide edit capabilities for notes on historical occurrences (no reversion required to active status).

## Desktop Overlay Experience
- Offer a translucent, read-only overlay window on desktop builds (Windows and macOS).
- Overlay behaves as a watermark until the user hovers the cursor over it for a configurable dwell time, after which it becomes fully opaque and interactive.
- Allow users to position the overlay in the top-left or top-right corner of the display.
- Only enable interactions (e.g., marking complete, viewing notes) once the hover-duration threshold is met; otherwise the overlay remains passive.
- Account for platform-specific window management constraints (e.g., macOS window levels vs. Windows always-on-top behavior) while keeping feature parity.

## Configuration & Settings
- Include user-accessible settings for:
  - Opacity tier definitions (threshold in days + opacity percentage).
  - Hover activation delay for the desktop overlay.
  - Overlay corner placement.
  - Default note behavior (e.g., prompt for note on completion).
  - Offline/online mode selection and any future sync preferences.

## Data Persistence & Offline Operation
- Store all task data, schedules, completion state, and notes locally so the app remains fully functional without Internet connectivity.
- Persist configuration in a single `task-config.json` file containing task metadata, schedule rules, and display settings.
- Maintain one folder per task containing an `active.json` file for the in-progress occurrence plus archived completion records organized in `<completion-year>-<completion-month>/` subdirectories named `<completion-day>-<completion-hour>-<uuid>.json`.
- Store all Life Hud data beneath a hidden `.lifehud` directory in the user's home folder on desktop platforms (Windows: `%USERPROFILE%\.lifehud`, macOS: `~/.lifehud`); Android keeps data in the app-private `files/lifehud` directory with future iOS treatment to be defined.
- Generate and persist a `device-info.json` file on first launch containing a stable `deviceId` (UUIDv7) used to attribute future writes; never mutate this file automatically across reinstalls or clones.
- On startup, load `task-config.json`, hydrate active occurrences from each task folder, create missing `active.json` files for configured tasks, and ignore any folders not represented in the config.
- When populating audit metadata (e.g., `generatedAt`, `completedAt`, `version`), include the originating `deviceId` fields to aid multi-device diagnostics.
- All JSON writes occur via temp-file + validation + atomic rename to guard against partial writes or crashes.
- See `json-schemas.md` for detailed JSON file layouts, naming conventions, device-aware audit fields, and migration guidance.
- Provide transparent handling of recurrence evaluation and notification triggers entirely on-device.

## Quality & Testing
- Accompany every feature with automated test coverage (unit, widget, or integration) targeting schedule logic, JSON persistence, and overlay interactions.
- Include validation tests for cron expression parsing/generation and atomic write error handling.
- Maintain developer workflows for local Flutter runs; packaging instructions will be added to `README.md` when distribution hardens.

## Sync & Future Connectivity
- Design data models and repositories to allow an optional future sync service without disrupting offline users.
- Use standard TLS-secured HTTPS endpoints when remote sync is implemented to protect data in transit.
- Allow the user to opt into remote sync once available, maintaining conflict resolution policies that respect offline edits.

## Accessibility & UX Considerations
- Adhere to platform accessibility guidelines (Windows, macOS, Android) including contrast ratios and keyboard/screen reader support.
- Provide clear visual differentiation for task states (due today, upcoming tiers, completed) beyond opacity alone.

## Future Enhancements (Post-MVP)
- Introduce opt-in backend sync for multi-device scenarios once the offline-first foundation is stable.
- Expand client availability to iOS with feature parity to other platforms.
- Publish to the Microsoft Store, Mac App Store, Google Play, and Apple App Store once distribution and compliance requirements are satisfied.
- Explore advanced overlays (multi-monitor support, custom sizing) once core desktop overlay proves stable.
- Streamline packaging/signing (Windows installers, macOS notarization) as part of a refined release pipeline.
