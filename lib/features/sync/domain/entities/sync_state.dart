enum SyncState {
  pending,
  synced,
  failed,
  ignored;

  static SyncState parse(String value) {
    for (final state in SyncState.values) {
      if (state.name == value) return state;
    }
    return SyncState.pending;
  }
}
