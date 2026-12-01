import '../design_system/kit/kit.dart' show FormulaLine, percentLabel;

/// Shared words for "How it's worked out": the money formatter's type and a
/// sum written out, used by Groups' formulas and every other area's.
typedef Money = String Function(BigInt);

/// A tile's change line: the change as a share of the earlier figure, in
/// the words the tile's `ChangeLine` uses. [basisPoints] is the tile's own.
FormulaLine changeFormula(
  Money a, {
  required String name,
  required BigInt now,
  required BigInt before,
  required int? basisPoints,
  required String why,
}) => FormulaLine(
  name: name,
  formula: '(Now − then) ÷ then',
  worked: '(${a(now)} − ${a(before)}) ÷ ${a(before)}',
  result: basisPoints == null
      ? 'no earlier amount'
      : basisPoints == 0
      ? 'no change'
      : '${basisPoints > 0 ? 'up' : 'down'} ${percentLabel(basisPoints)}',
  why: why,
);

/// A change: "+₱500.00", or "−₱185.50" as the formatter writes it.
String signedWords(Money a, BigInt v) => v > BigInt.zero ? '+${a(v)}' : a(v);

/// "₱100.00 + ₱250.00 − ₱20.00": the parts of a sum in words, the first
/// [most] of them, then how many in all. A negative part reads as
/// "− ₱20.00", not "+ -₱20.00".
String sumWords(Money a, Iterable<BigInt> parts, {int most = 6}) {
  final list = parts.toList();
  if (list.isEmpty) return a(BigInt.zero);
  final shown = list.take(most).toList();
  final words = StringBuffer(
    shown.first < BigInt.zero ? '−${a(-shown.first)}' : a(shown.first),
  );
  for (final v in shown.skip(1)) {
    words.write(v < BigInt.zero ? ' − ${a(-v)}' : ' + ${a(v)}');
  }
  if (list.length > most) words.write(' + … (${list.length} in all)');
  return words.toString();
}
