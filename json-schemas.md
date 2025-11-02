# Life Hud JSON Schemas

Defines the on-disk JSON documents that power Life Hud's offline-first storage strategy. All documents are UTF-8 encoded, prettified with two-space indentation, and use ISO-8601 timestamps in UTC unless otherwise noted.

## Directory Layout Recap
- Data root (desktop): `%USERPROFILE%/.lifehud` on Windows, `~/.lifehud` on macOS.
- Data root (Android): `context.getFilesDir()/lifehud`.
- Files inside the root:
  - `device-info.json`
  - `task-config.json`
  - `/tasks/<task-id>/active.json`
  - `/tasks/<task-id>/<completion-year>-<completion-month>/<completion-day>-<completion-hour>-<uuid>.json`

`<task-id>` is a stable slug or UUIDv7 string. Month/day/hour components are zero-padded to two digits.

## `device-info.json`
Stores the local installation identity used for audit attribution. Generated once during first launch.

```json
{
  "deviceId": "9ba8b0ad-e2ab-4a53-9d0b-11f9d2aeead1",
  "createdAt": "2025-10-30T04:10:00Z",
  "platform": "macos",
  "appVersion": "0.1.0"
}
```

- `deviceId` — UUIDv7 persisted for the lifetime of the install.
- `platform` — optional enumeration (`windows`, `macos`, `android`, etc.) aiding diagnostics.
- `appVersion` — version string that generated the ID.
- `createdAt` — timestamp of ID creation.

## `task-config.json`
Top-level configuration for all tasks.

```json
{
  "version": "1.0",
  "generatedAt": "2025-10-30T00:00:00Z",
  "generatedDeviceId": "9ba8b0ad-e2ab-4a53-9d0b-11f9d2aeead1",
  "tasks": [
    {
      "id": "68f7cbf4-4a4c-4f2b-9f66-94b3985601a5",
      "slug": "pay-rent",
      "label": "Pay Rent",
      "description": "Monthly rent payment",
      "enabled": true,
      "timeZone": "America/Chicago",
      "schedule": {
        "type": "recurring",
        "cron": "0 12 1 * *",
        "startDate": "2023-01-01",
        "endDate": null,
        "skipHolidays": false
      },
      "display": {
        "tierOverrides": [
          { "maxDaysUntilDue": 7, "opacity": 0.85 },
          { "maxDaysUntilDue": 30, "opacity": 0.65 }
        ]
      },
      "notes": {
        "requireOnCompletion": true,
        "maxLength": 1000
      },
      "metadata": {
        "createdAt": "2023-01-01T17:05:00Z",
        "createdDeviceId": "9ba8b0ad-e2ab-4a53-9d0b-11f9d2aeead1",
        "updatedAt": "2025-10-30T03:15:22Z",
        "updatedDeviceId": "9ba8b0ad-e2ab-4a53-9d0b-11f9d2aeead1"
      }
    }
  ]
}
```

### Field Guide
- `version` — semantic version for schema migrations.
- `generatedAt` — timestamp of last write.
- `generatedDeviceId` — `device-info.json` identifier responsible for the write.
- `tasks` — array of task definitions.
  - `id` — canonical UUIDv7 used to reference folders.
  - `slug` — optional human-readable identifier reused in UI or exports.
  - `label`/`description` — display text.
  - `enabled` — soft delete toggle; disabled tasks remain on disk but ignored at startup.
  - `timeZone` — Olson tz database name for schedule calculations.
  - `schedule` — recurrence definition.
    - `type` — `single` or `recurring`.
      - `single` tasks include `dueDate` (ISO date) instead of `cron`.
      - `recurring` tasks use `cron`, optional `startDate`/`endDate`, and flags like `skipHolidays`.
    - Optional `exceptions` array can hold ISO date overrides; omitted in example for brevity.
  - `display` — opacity tier overrides; omit to use global defaults (100% for day 0).
  - `notes` — completion note rules.
  - `metadata` — audit fields capturing created/updated timestamps and device IDs (`createdDeviceId`, `updatedDeviceId`), extendable for tags or ownership.

## `tasks/<task-id>/active.json`
Represents the current occurrence awaiting completion.

```json
{
  "taskId": "68f7cbf4-4a4c-4f2b-9f66-94b3985601a5",
  "occurrenceId": "20251001T120000Z-2cd21a11-1eca-4db8-9d40-2b7a1b2a7e1f",
  "status": "pending",
  "dueAt": "2025-11-01T12:00:00Z",
  "scheduledWindow": {
    "start": "2025-11-01T00:00:00Z",
    "end": "2025-11-01T23:59:59Z"
  },
  "lastShownOpacity": 1.0,
  "notes": "",
  "history": {
    "createdAt": "2025-10-01T12:00:00Z",
    "createdDeviceId": "9ba8b0ad-e2ab-4a53-9d0b-11f9d2aeead1",
    "generatedBy": "engine",
    "generatedByDeviceId": "9ba8b0ad-e2ab-4a53-9d0b-11f9d2aeead1",
    "lastUpdatedAt": "2025-10-30T04:00:00Z",
    "lastUpdatedDeviceId": "9ba8b0ad-e2ab-4a53-9d0b-11f9d2aeead1"
  }
}
```

### Field Guide
- `taskId` — matches `tasks[].id`.
- `occurrenceId` — unique identifier; embed timestamp for easier debugging.
- `status` — `pending` or `snoozed` (extendable).
- `dueAt` — precise due timestamp.
- `scheduledWindow` — optional window boundaries for UI (omit if not needed).
- `lastShownOpacity` — cached value from last render, aiding diff-based UI updates.
- `notes` — editable scratchpad for the active occurrence.
- `history` — metadata for diagnostics, including device attribution fields (`createdDeviceId`, `generatedByDeviceId`, `lastUpdatedDeviceId`) and optional extras like `generatedByVersion`.

## Archived Occurrence Files
Located in per-month folders; filename encodes completion time.

Example path:
```
/tasks/68f7cbf4-4a4c-4f2b-9f66-94b3985601a5/2025-10/31-18-57f3c3e1-13a7-4a9c-a47f-82b8eb9f9156.json
```

```json
{
  "taskId": "68f7cbf4-4a4c-4f2b-9f66-94b3985601a5",
  "occurrenceId": "20251001T120000Z-2cd21a11-1eca-4db8-9d40-2b7a1b2a7e1f",
  "dueAt": "2025-10-31T12:00:00Z",
  "completedAt": "2025-10-31T18:42:10Z",
  "completedDeviceId": "9ba8b0ad-e2ab-4a53-9d0b-11f9d2aeead1",
  "completionUser": "local-profile",
  "notes": "Paid via ACH confirmation #1234",
  "opacityAtCompletion": 1.0,
  "generatedDeviceId": "9ba8b0ad-e2ab-4a53-9d0b-11f9d2aeead1",
  "metadata": {
    "generatedAt": "2025-09-30T12:00:00Z",
    "generatedDeviceId": "9ba8b0ad-e2ab-4a53-9d0b-11f9d2aeead1",
    "carriedOverFrom": null,
    "carriedOverDeviceId": null,
    "appVersion": "0.3.0"
  }
}
```

### Field Guide
- `completedAt` — authoritative completion timestamp.
- `completedDeviceId` — device identifier that recorded the completion.
- `generatedDeviceId` — device that generated the occurrence (usually matches creator).
- `completionUser` — optional; useful when future sync introduces multiple profiles.
- `opacityAtCompletion` — persisted so history can reconstruct past visuals.
- `metadata` — flexible bag for auditing, including historical device context (`generatedDeviceId`, `carriedOverDeviceId`).

## Extensions & Validation
- Add a JSON Schema draft (e.g., draft-07) inside `/schemas/` once formats stabilize; current document stays descriptive.
- Persist files using temp-write + validation + atomic rename to guard against truncated documents.
- Include a lightweight checksum (e.g., SHA-256) or version increment inside each file to detect partial writes.
- Provide migration utilities when bumping `version` (e.g., `1.1`) to transform existing documents in place.
