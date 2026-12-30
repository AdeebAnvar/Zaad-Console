# Zaad Console support unlock API

The console never stores support passwords. Edit mode unlocks only after the
tenant backend accepts a support username and password.

Internet is required. Support connects remotely to the POS machine.

## Unlock

`POST {tenantBaseUrl}/api/v1/zaad-console/unlock`

Request JSON:

```json
{
  "username": "support1",
  "password": "********",
  "device_id": "pos-installation-uuid",
  "tenant_id": "optional-tenant-code",
  "branch_id": 12
}
```

Success JSON:

```json
{
  "ok": true,
  "username": "support1",
  "token": "short-lived-edit-token",
  "expires_at": "2026-12-30T12:00:00Z"
}
```

Failure JSON:

```json
{
  "ok": false,
  "message": "Invalid support login"
}
```

The backend should allow only the two support accounts, hash passwords, rate
limit failures, and issue a short-lived token. Log the username, device, tenant
and branch. Never log the password.

## Audit

`POST {tenantBaseUrl}/api/v1/zaad-console/audit`

Header: `Authorization: Bearer {token}`

Body is the same event the console appends to
`ZaadPOS/local/console_edit_audit.jsonl`:

```json
{
  "action": "update_row",
  "username": "support1",
  "table": "orders",
  "before": {},
  "after": {},
  "sql": null,
  "at": "2026-12-30T12:01:00.000",
  "device_id": "pos-installation-uuid",
  "tenant_id": "optional-tenant-code",
  "branch_id": 12,
  "db_path": "C:/Users/shop/Documents/ZaadPOS/local/pos.sqlite"
}
```

Actions include `unlock`, `lock`, `update_row`, and `sql`.

If the audit upload fails, the local jsonl file remains the source of truth.
