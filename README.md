# ZaadPOS Doctor

A read-only diagnostic and recovery console for ZaadPOS terminals. It opens a
shop's `pos.sqlite` without modifying it, so support staff can inspect a device
while ZaadPOS keeps running.

> Being refactored into **Zaad Console**: an embeddable Flutter package the POS
> opens in-process, plus a standalone desktop build.

## Sections

| Section     | What it does                                                                 |
|-------------|------------------------------------------------------------------------------|
| Open        | Pick a `pos.sqlite` file or a ZaadPOS folder (`local/pos.sqlite` layout).    |
| Health      | Terminal role, order/item counts, last sync, backup folder summary.          |
| Diagnostics | Stuck sync inbox, duplicate `server_order_id`, missing invoices, backlog, catalog integrity. |
| Orders      | Search by invoice number or id; order detail with `hub_metadata` and logs.  |
| Tables      | Browse any table with paging.                                                |
| SQL         | Run read-only queries (`SELECT`, `WITH`, `EXPLAIN`, safe `PRAGMA`).          |
| Logs        | View, search, filter and tail `hub-node.log`, `app.log`, reconcile logs.    |
| Compare     | Diff two databases table by table (e.g. MAIN vs SUB terminal).              |

## Read-only guarantees

- Databases are opened with `OpenMode.readOnly` and `PRAGMA query_only = ON`.
- The SQL shell only accepts read statements; writes and unsafe pragmas are refused.
- Log files are opened with `FileMode.read` only.
- Files that can't be read in place (e.g. mobile content URIs) are copied to the
  app's temp directory first; the original is never touched.

Close ZaadPOS on the device before opening its database if you see "database is locked".

## Running

```sh
flutter pub get
flutter run -d windows      # also: android, ios, macos, linux (web is not supported)
```

## Development

```sh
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
`installer/output/` (ignored by git).

## Layout

```
lib/
  main.dart          app entry, Provider setup
  state/             DoctorState (ChangeNotifier)
  db/                PosDb (read-only handle), queries, table browser, SQL runner, compare
  services/          folder/file resolution, log reading, report export
  screens/           one folder/file per section
  widgets/           shared UI
test/                unit tests
installer/           Inno Setup script
```
