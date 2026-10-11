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

String tempOrderCounterKey({
  required int storeId,
  required DateTime orderedAtUtc,
}) {
  final date = _wib(orderedAtUtc);
  final year = date.year.toString().padLeft(4, '0');
  return 'order_seq:$storeId:$year-${_two(date.month)}-${_two(date.day)}';
}
