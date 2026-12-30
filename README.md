# Zaad Console (formerly ZaadPOS Doctor)

A read-only diagnostic and recovery console for ZaadPOS terminals. It opens a
shop's `pos.sqlite` without modifying it, so support staff can inspect a device
while ZaadPOS keeps running.

The console lives in the `packages/zaad_console` Flutter package and runs two ways:

- **Embedded** in the POS, in-process, via Navigator (`openZaadConsole` or a
  named `/console` route). See [packages/zaad_console/README.md](packages/zaad_console/README.md).
- **Standalone**: this repo's root app, which adds a file picker so you can open
  any `pos.sqlite` or ZaadPOS folder.

## Sections

| Section     | What it does                                                                 |
|-------------|------------------------------------------------------------------------------|
| Open        | Auto-filled ZaadPOS and POS folders; click a path to correct it. Backup is review-only. |
| Health      | Branch name/logo, logged-in user, branch users, counts, last sync.           |
| Diagnostics | Stuck sync inbox, duplicate `server_order_id`, missing invoices, backlog, catalog integrity. |
| Orders      | Search by invoice number or id; order detail with `hub_metadata` and logs.  |
| Tables      | Browse any table with paging. After support unlock, tap a row to edit it.    |
| SQL         | Workbench-style editor: one statement, current result. Writes need unlock.   |
| Logs        | All discovered logs, grouped and shown in a readable line format.            |
| Compare     | Diff two databases table by table (e.g. MAIN vs SUB terminal).              |

Each section keeps its state in a cubit scoped to the open database, so
switching sections doesn't lose searches, pages, query history or log filters.

## Read-only by default

- Databases open with `OpenMode.readOnly` and `PRAGMA query_only = ON`.
- The SQL shell accepts read statements until support unlocks edit mode.
- After unlock, INSERT/UPDATE/DELETE/REPLACE and table-row edits are allowed.
  Schema changes stay blocked. Every unlock and write is appended to
  `ZaadPOS/local/console_edit_audit.jsonl` and posted to the tenant audit API.
- Log files are opened with `FileMode.read` only.
- Backup files are listed for review; the console never writes or deletes them.
- Files that can't be read in place (e.g. mobile content URIs) are copied to the
  app's temp directory first; the original is never touched.

Close ZaadPOS on the device before opening its database if you see "database is locked".

## Running standalone

```sh
flutter pub get
flutter run -d windows      # also: android, ios, macos, linux (web is not supported)
```

The standalone app doesn't need `ENABLE_CONSOLE`; that flag gates only the
embedded POS entry points (see the package README).

## Launching from the POS (Windows / macOS)

```sh
zaad_console --db <pos.sqlite> --device-id <id> [--logs <dir>] [--backups <dir>] [--tenant <id>] [--mode readonly]
```

`--flag=value` works too. On macOS the same request can be sent as a link:
`zaadconsole://open?db=<path>&device-id=<id>&logs=<dir>&backups=<dir>&tenant=<id>`.
Build either form with `ConsoleLaunchRequest(...).toArguments()` / `.toUri()`.

- Valid arguments open the database straight away. Missing or invalid ones
  show the picker, with the reason.
- `--db` must be an absolute path to a readable SQLite file. Unusable `--logs`
  / `--backups` folders are ignored with a warning.
- Device and tenant ids may only use letters, digits, `.`, `_`, `:` and `-`.
- `--mode edit` is always refused: edit mode is reachable only through the
  in-console unlock flow.
- Single instance: launching again while the console is running hands the new
  arguments to the running window (Windows: named mutex + `WM_COPYDATA`;
  macOS: LaunchServices) and brings it to the front.

## Development

```sh
cd packages/zaad_console
flutter analyze
flutter test
```

Tests create throwaway SQLite files in the system temp directory; no real POS
data is needed or should be committed (`*.sqlite`, `*-wal`, `*-shm` are ignored).

## Windows installer

```sh
flutter build windows --release
```

Then compile `installer/zaadpos_doctor.iss` with Inno Setup 6. Output goes to
`installer/output/` (ignored by git). The executable is `zaad_console.exe`.

## Layout

```
lib/
  main.dart                  standalone entry: launch arguments or file picker -> ConsoleConfig
  launch_channel.dart        launches forwarded by the native runner (second instance, URL)
  picked_file_resolver.dart  file_picker / path_provider adapter (standalone only)
packages/zaad_console/       the console package (embedded + standalone UI)
installer/                   Inno Setup script
```
