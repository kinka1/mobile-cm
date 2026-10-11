/// Longest text the backend accepts in synced data (backend guide §9). A
/// longer text is saved in a queued payload that never changes, so the
/// server would reject it with `invalid_payload` on every retry.
abstract final class TextLimits {
  /// Item name, including a manual item's description.
  static const itemName = 255;

  /// Notes of an item, a cash movement or a cashier session.
  static const notes = 1000;

  static const tableLabel = 100;
  static const customerName = 255;
  static const cashCategory = 100;
}
