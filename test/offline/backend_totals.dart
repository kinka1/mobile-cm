import 'dart:math' as math;

/// Mirrors the backend's `OrderHandler::assertTotals` (backend guide §9.2):
/// true when the server would accept the totals of an `order` [payload]
/// instead of rejecting it with `invalid_totals`.
bool backendAcceptsTotals(Map<String, dynamic> payload) {
  double number(Object? value) => (value as num).toDouble();

  var subtotal = 0.0;
  for (final item in payload['items'] as List<dynamic>) {
    final quantity = number(item['quantity']);
    var modifierTotal = 0.0;
    for (final modifier in item['modifiers'] as List<dynamic>) {
      modifierTotal +=
          number(modifier['price_delta']) *
          number(modifier['quantity']) *
          quantity;
    }
    subtotal += number(item['unit_price']) * quantity + modifierTotal;
  }

  final total = number(payload['total']);
  final expectedTotal = math.max(subtotal - number(payload['discount']), 0);
  var consistent =
      (subtotal - number(payload['subtotal'])).abs() < 1 &&
      (expectedTotal - total).abs() < 1;

  if (payload['payment_method'] == 'cash') {
    final paid = number(payload['amount_paid']);
    consistent =
        consistent &&
        paid + 1 > total &&
        ((paid - total) - number(payload['change'])).abs() < 1;
  }
  return consistent;
}
