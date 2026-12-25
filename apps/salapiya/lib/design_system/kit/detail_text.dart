import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Text whose details stay whole (`detailLine`) while each one fits on a
/// line. When one is wider than the line, it breaks between words like any
/// other text; glued together, it broke inside a word ("28 Dec 20/26", 1.0).
class DetailText extends StatelessWidget {
  const DetailText(String this.data, {super.key, this.style, this.textAlign})
    : span = null;

  /// The same for text with parts of its own style, such as a row's status.
  const DetailText.rich(InlineSpan this.span, {super.key, this.style})
    : data = null,
      textAlign = null;

  final String? data;
  final InlineSpan? span;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => _WholeWords(
    child: span == null
        ? Text(data!, style: style, textAlign: textAlign)
        : Text.rich(span!, style: style),
  );
}

class _WholeWords extends SingleChildRenderObjectWidget {
  const _WholeWords({required super.child});
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderWholeWords();
}

class _RenderWholeWords extends RenderProxyBox {
  /// The text as the widget gives it, and what's drawn when it's too wide.
  InlineSpan? _glued, _loose;

  static final _glue = RegExp('\u00A0(?!·)');

  static InlineSpan _loosen(InlineSpan span) => switch (span) {
    TextSpan(:final text, :final style, :final children) => TextSpan(
      text: text?.replaceAll(_glue, ' '),
      style: style,
      children: [for (final s in children ?? const <InlineSpan>[]) _loosen(s)],
    ),
    _ => span,
  };

  RenderParagraph? _paragraph() {
    RenderObject? at = child;
    while (at != null && at is! RenderParagraph) {
      at = at is RenderProxyBox ? at.child : null;
    }
    return at as RenderParagraph?;
  }

  @override
  void performLayout() {
    final paragraph = _paragraph();
    if (paragraph != null) {
      final now = paragraph.text;
      if (_loose == null || now != _loose) {
        _glued = now;
        _loose = null;
      }
      final glued = _glued!;
      if (_loose != null || glued.toPlainText().contains(_glue)) {
        invokeLayoutCallback<BoxConstraints>((_) {
          paragraph.text = glued;
          _loose = null;
          if (paragraph.getMinIntrinsicWidth(double.infinity) >
              constraints.maxWidth) {
            paragraph.text = _loose = _loosen(glued);
          }
        });
      }
    }
    super.performLayout();
  }
}
