import 'entities/outbox_entry.dart';

/// Picks the entries to send next from [ordered] (pending and failed entries
/// of one store, sorted by id).
///
/// Entries of a session wait for that session's open entry, and a session
/// close waits for every other entry of its session. A session open also
/// waits for every earlier session close that is not sent before it, so the
/// server never sees a new session while the previous one is still open.
List<OutboxEntry> selectBatch(
  List<OutboxEntry> ordered, {
  required DateTime now,
  int limit = 20,
}) {
  final selected = <OutboxEntry>[];
  final selectedIds = <int>{};

  bool notSelected(OutboxEntry e) => !selectedIds.contains(e.id);

  for (final entry in ordered) {
    if (selected.length >= limit) break;
    if (entry.state != OutboxState.pending) continue;
    final next = entry.nextAttemptAt;
    if (next != null && next.isAfter(now)) continue;

    final waitsForEarlierClose =
        entry.type == SyncEntryType.sessionOpen &&
        ordered
            .takeWhile((e) => e.id != entry.id)
            .any((e) => e.type == SyncEntryType.sessionClose && notSelected(e));
    if (waitsForEarlierClose) continue;

    final others = ordered.where(
      (e) => e.sessionLocalId == entry.sessionLocalId && e.id != entry.id,
    );
    final waitsForOpen =
        entry.type != SyncEntryType.sessionOpen &&
        others.any(
          (e) => e.type == SyncEntryType.sessionOpen && notSelected(e),
        );
    if (waitsForOpen) continue;
    final waitsForSession =
        entry.type == SyncEntryType.sessionClose && others.any(notSelected);
    if (waitsForSession) continue;

    selected.add(entry);
    selectedIds.add(entry.id);
  }
  return selected;
}
