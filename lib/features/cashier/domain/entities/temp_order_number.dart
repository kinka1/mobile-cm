DateTime _wib(DateTime orderedAtUtc) =>
    orderedAtUtc.toUtc().add(const Duration(hours: 7));

String _two(int value) => value.toString().padLeft(2, '0');

String formatTempOrderNumber({
  required int storeId,
  required DateTime orderedAtUtc,
  required int sequence,
}) {
  final date = _wib(orderedAtUtc);
  final yy = _two(date.year % 100);
  final seq = sequence.toString().padLeft(4, '0');
  return 'T$storeId-$yy${_two(date.month)}${_two(date.day)}-$seq';
}

final _tempOrderNumber = RegExp(r'^T(\d+)-(\d{2})(\d{2})(\d{2})-(\d+)$');

/// The day counter key and sequence of a temporary order number such as
/// `T3-261227-0012`, or null for any other number.
({String counterKey, int sequence})? parseTempOrderNumber(String number) {
  final match = _tempOrderNumber.firstMatch(number.trim());
  if (match == null) return null;
  final storeId = match.group(1)!;
  final year = 2000 + int.parse(match.group(2)!);
  return (
    counterKey: 'order_seq:$storeId:$year-${match.group(3)}-${match.group(4)}',
    sequence: int.parse(match.group(5)!),
  );
}

String tempOrderCounterKey({
  required int storeId,
  required DateTime orderedAtUtc,
}) {
  final date = _wib(orderedAtUtc);
  final year = date.year.toString().padLeft(4, '0');
  return 'order_seq:$storeId:$year-${_two(date.month)}-${_two(date.day)}';
}
