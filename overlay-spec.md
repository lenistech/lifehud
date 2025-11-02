# Desktop Overlay Specification

## Intent & Scope
- Provide an always-on-top Life Hud task overlay that can float above **all** desktop applications, independent of the main Flutter window.
- Platforms covered: macOS (Apple silicon & Intel) and Windows 10/11.
- Out of scope for this phase: Linux support, mobile overlays, full sync UX.

## Functional Requirements
- Render the existing task summary (due today, upcoming) with hover-activation and opacity tiers identical to `DesktopOverlayShell`.
- Persist user preferences for corner position, hover delay, opacity, and visibility.
- Allow click-through passthrough when idle and full interaction when active (matching current hover behavior).
- Auto-launch alongside the main Life Hud window; closing either window should not crash the other.
- Support future expansion for quick actions (mark complete, open task detail) but not mandatory for first release.

## Architecture Overview
- Promote the overlay to a **separate native window** managed by the platform host while sharing the same Dart isolate/state.
- Introduce a `OverlayWindowController` interface in Dart with platform channels delegating to native implementations:
  - `showOverlay(WindowConfig config)` → create/show window with geometry & opacity.
  - `updateOverlay(WindowConfig config)` → adjust size, position, opacity, hover pass-through.
  - `hideOverlay()` / `closeOverlay()` → toggle visibility or tear down.
- Reuse Riverpod providers by bootstrapping a minimal Flutter tree inside the overlay window; use the same `ProviderScope` with shared container or a `ProviderContainer` wired to the root.
- Add a startup coordinator to create both main window and overlay window during app launch, handling error fallback if native APIs fail.

## macOS Implementation Notes
- Use a Flutter macOS plugin (Objective-C/Swift) to access `NSWindow` APIs.
- Window style:
  - `styleMask`: `.borderless`, `.nonactivatingPanel`, `.utilityWindow`.
  - `level`: `NSWindow.Level.statusBar` or higher for always-on-top.
  - `collectionBehavior`: `.canJoinAllSpaces` + `.stationary` to show across workspaces.
  - `isOpaque = false`, background color clear, enable `hasShadow` per design.
  - Handle hover detection by toggling `ignoresMouseEvents` to allow click-through when inactive.
- Coordinate conversion: respect multi-monitor setups and safe areas.
- App sandbox considerations (if shipping notarized build) – add appropriate entitlements if needed.

## Windows Implementation Notes
- Implement via Win32 interop in a Flutter plugin (C++).
- Create a layered window using `CreateWindowEx` with `WS_EX_LAYERED | WS_EX_TOPMOST | WS_EX_TOOLWINDOW`.
- Manage transparency through `SetLayeredWindowAttributes` or `UpdateLayeredWindow` for opacity fades.
- Toggle hit-testing using `SetWindowLongPtr` (`WS_EX_TRANSPARENT`) to allow cursor passthrough while idle.
- Ensure DPI awareness (`SetProcessDpiAwarenessContext`) so positioning matches logical Flutter coordinates.
- Listen for display changes (`WM_DISPLAYCHANGE`) to reposition when monitors reconfigure.

## Shared Concerns
- **State Sharing:** expose the overlay UI via a dedicated widget tree (e.g., `OverlayWindowApp`) that reads from Riverpod providers; use `ProviderContainer` handoff to avoid duplicate initialization costs.
- **Error Handling:** if native creation fails, log telemetry and fall back to in-app overlay to avoid regressions.
- **Configuration Storage:** extend `OverlaySettingsStore` to persist window bounds and hover timing.
- **Interaction Policy:** define explicit focus rules—activation should not steal focus from the current app unless the user interacts.
- **Accessibility:** ensure text contrast, support screen readers (AX on macOS, UIA on Windows) by exposing semantic labels.

## Testing & QA Strategy
- Unit tests for new controller abstractions (simulate success/failure paths).
- Golden/widget tests remain for overlay widget layout (hosted in test harness without native windows).
- Manual platform QA checklist: multi-monitor behavior, focus handoff, opacity transitions, hover timing, CPU usage idle vs. active.
- Eventually integrate integration tests with `integration_test` + manual harness that validates window presence via native automation (future work).

## Rollout Plan
1. Build platform plugins with stubbed window creation; guard behind feature flag.
2. Port existing overlay widget into dedicated entry point and verify macOS behavior.
3. Repeat for Windows; confirm DPI scaling and click-through semantics.
4. Expose user toggle in settings, default off until beta testing.
5. Gather feedback, iterate, and enable by default once stable.
