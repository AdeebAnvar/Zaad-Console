/// ZaadPOS Drift table/column names (copied from pos client for read-only diagnostics).
/// This app does not import the POS package — names must stay aligned with production schema.
library;

abstract final class ZaadTables {
  static const orders = 'orders';
  static const orderLogs = 'order_logs';
  static const items = 'items';
  static const categories = 'categories';
  static const pullItemRows = 'pull_item_rows';
  static const syncInbox = 'sync_inbox';
  static const syncOutbox = 'sync_outbox';
  static const sessions = 'sessions';
  static const syncMetaState = 'sync_meta_state';
  static const branches = 'branches';
  static const users = 'users';
}

/// Minimal column documentation mirroring ZaadPOS [Orders], [OrderLogs], etc.
abstract final class OrdersCols {
  static const id = 'id';
  static const cartId = 'cart_id';
  static const invoiceNumber = 'invoice_number';
  static const totalAmount = 'total_amount';
  static const discountAmount = 'discount_amount';
  static const finalAmount = 'final_amount';
  static const cashAmount = 'cash_amount';
  static const creditAmount = 'credit_amount';
  static const cardAmount = 'card_amount';
  static const onlineAmount = 'online_amount';
  static const createdAt = 'created_at';
  static const status = 'status';
  static const orderType = 'order_type';
  static const branchId = 'branch_id';
  static const serverOrderId = 'server_order_id';
  static const hubMetadata = 'hub_metadata';
  static const hubSyncPending = 'hub_sync_pending';
  static const pickupToken = 'pickup_token';
  static const salePushUuid = 'sale_push_uuid';
}

abstract final class SyncInboxCols {
  static const id = 'id';
  static const eventId = 'event_id';
  static const type = 'type';
  static const payload = 'payload';
  static const rawEnvelope = 'raw_envelope';
  static const receivedAt = 'received_at';
  static const applied = 'applied';
}

abstract final class SyncOutboxCols {
  static const id = 'id';
  static const eventType = 'event_type';
  static const status = 'status';
  static const createdAt = 'created_at';
}

abstract final class ItemsCols {
  static const id = 'id';
  static const name = 'name';
  static const active = 'active';
  static const categoryId = 'category_id';
}

abstract final class SessionsCols {
  static const branchId = 'branch_id';
  static const role = 'role';
}
