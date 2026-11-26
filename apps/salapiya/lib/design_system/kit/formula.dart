import 'package:flutter/material.dart';

import '../theme.dart';
import 'buttons.dart';
import 'focus_ring.dart' show hitTarget;
import 'modals.dart';

/// One worked-out figure, for "How it's worked out" (review 5 of Simpler
/// groups): its [name], the [formula] in words, the [worked] line with the
/// real numbers, the [result], and [why] in plain words.
class FormulaLine {
  const FormulaLine({
    required this.name,
    required this.formula,
    required this.worked,
    required this.result,
    required this.why,
  });
  final String name, formula, worked, result, why;
}

/// Opens "How it's worked out · [title]": each line's name, formula, the
/// same with the real numbers, the result, and Why? to explain it. While
/// amounts are [hidden], or the records aren't complete ([unavailable]),
/// the numbers give way to a word and the formulas and Why? stay.
/// [seeAll] opens the full breakdown page where there is one.
Future<void> showFormulas(
  BuildContext context, {
  required String title,
  required List<FormulaLine> lines,
  bool hidden = false,
  bool unavailable = false,
  VoidCallback? seeAll,
}) => showAdaptiveModal<void>(
  context,
  title: 'How it’s worked out · $title',
  purpose: ModalPurpose.choice,
  primary: null,
  secondary: const ModalAction.cancel(label: 'Close'),
  body: _Formulas(
    lines: lines,
    blank: hidden
        ? 'hidden'
        : unavailable
        ? 'not available yet'
        : null,
    seeAll: seeAll,
  ),
);

class _Formulas extends StatelessWidget {
  const _Formulas({required this.lines, this.blank, this.seeAll});
  final List<FormulaLine> lines;
  final String? blank;
  final VoidCallback? seeAll;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (blank != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: Text(
              blank == 'hidden'
                  ? 'Amounts are hidden, so the numbers are left out. The formulas are the same.'
                  : 'Your records aren’t complete yet, so the numbers are left out. The formulas are the same.',
              style: text.bodySmall?.copyWith(color: c.secondary),
            ),
          ),
        for (final (i, l) in lines.indexed) ...[
          if (i > 0) Divider(height: Space.lg, color: c.divider),
          _Line(line: l, blank: blank),
        ],
        if (seeAll != null) ...[
          const SizedBox(height: Space.md),
          AppButton.secondary(
            'See every step',
            key: const ValueKey('formula-see-all'),
            icon: Icons.list_alt_outlined,
            expand: true,
            onPressed: () {
              // Closed at once, not maybePop's later, so a page that only
              // opens over the current route (openDemoPage) opens (14.5).
              Navigator.of(context).pop();
              seeAll!();
            },
          ),
        ],
      ],
    );
  }
}

class _Line extends StatefulWidget {
  const _Line({required this.line, this.blank});
  final FormulaLine line;
  final String? blank;
  @override
  State<_Line> createState() => _LineState();
}

class _LineState extends State<_Line> {
  var open = false;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final l = widget.line;
    final figures = text.bodyMedium?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.name, style: text.titleSmall),
        const SizedBox(height: Space.xxs),
        Text(l.formula, style: text.bodyMedium?.copyWith(color: c.secondary)),
        const SizedBox(height: Space.xxs),
        Text(
          widget.blank == null
              ? '${l.worked} = ${l.result}'
              : '= ${widget.blank}',
          style: figures,
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppButton.tertiary(
            open ? 'Hide why' : 'Why?',
            key: ValueKey('formula-why-${l.name}'),
            icon: open ? Icons.expand_less : Icons.help_outline,
            onPressed: () => setState(() => open = !open),
          ),
        ),
        if (open) Text(l.why, style: text.bodyMedium),
      ],
    );
  }
}

/// A title with the ⓘ beside it, `Space.sm` from its text, without making
/// its line taller (review 6): [builder] lays out the title with room for
/// the icon only ([slot] wide, at no height), and the button sits over that
/// room in a Stack, placed from the title's measured size. Its touch area
/// stays full. No layer tricks, so its tooltip and focus work. A card's title
/// and a KPI tile's label both use it.
class InfoBeside extends StatelessWidget {
  const InfoBeside({
    super.key,
    required this.title,
    required this.style,
    required this.onInfo,
    required this.builder,
  });
  final String title;
  final TextStyle? style;
  final VoidCallback onInfo;
  final Widget Function(double slot) builder;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final target = hitTarget(context);
      final icon =
          Theme.of(context).iconButtonTheme.style?.iconSize?.resolve(
            const {},
          ) ??
          Space.lg + Space.sm;
      const gap = Space.sm;
      final slot = gap + icon;
      final painter = TextPainter(
        text: TextSpan(text: title, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: (box.maxWidth - slot).clamp(0, double.infinity));
      final width = painter.width, height = painter.height;
      painter.dispose();
      final rtl = Directionality.of(context) == TextDirection.rtl;
      final centre = width + gap + icon / 2;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          builder(slot),
          Positioned(
            left: rtl ? null : centre - target / 2,
            right: rtl ? centre - target / 2 : null,
            top: height / 2 - target / 2,
            child: SizedBox.square(
              dimension: target,
              child: Center(
                child: FormulaButton(
                  key: ValueKey('formula-info-$title'),
                  onPressed: onInfo,
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// The ⓘ in a card's header that opens "How it's worked out".
class FormulaButton extends StatelessWidget {
  const FormulaButton({super.key, required this.onPressed});
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => AppIconButton(
    // A key given to the button stays on the button alone, so a finder
    // matches it once.
    key: key == null ? const ValueKey('formula-info') : null,
    icon: Icons.info_outline,
    tooltip: 'How it’s worked out',
    onPressed: onPressed,
  );
}
