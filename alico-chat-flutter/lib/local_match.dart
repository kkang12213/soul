import 'dart:math';

// 同分时用蓄水池抽样，让每位最高分候选人等概率入选。
T? pickMatch<T>(Iterable<T> candidates, int Function(T) score, Random random) {
  T? selected;
  var best = 0;
  var ties = 0;
  for (final candidate in candidates) {
    final value = score(candidate);
    if (value <= 0 || value < best) continue;
    if (value > best) {
      best = value;
      ties = 1;
      selected = candidate;
    } else if (random.nextInt(++ties) == 0) {
      selected = candidate;
    }
  }
  return selected;
}
