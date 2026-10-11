/// Delay before the next sync attempt after [attempts] failed attempts in a
/// row: 30 seconds, 1 minute, 2 minutes, then 5 minutes at most.
Duration retryBackoff(int attempts) {
  if (attempts <= 1) return const Duration(seconds: 30);
  if (attempts == 2) return const Duration(minutes: 1);
  if (attempts == 3) return const Duration(minutes: 2);
  return const Duration(minutes: 5);
}
