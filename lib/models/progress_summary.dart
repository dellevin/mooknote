class ProgressSummary {
  final int done;
  final int total;

  const ProgressSummary({required this.done, required this.total});

  static const zero = ProgressSummary(done: 0, total: 0);
}
