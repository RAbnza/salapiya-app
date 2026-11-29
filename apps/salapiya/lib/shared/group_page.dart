import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';

/// A page in Groups: a [SectionPage] whose buttons are a step smaller on a
/// phone (review 5 of Simpler groups), as the section's own tabs are.
class GroupPage extends StatelessWidget {
  const GroupPage({
    super.key,
    required this.title,
    required this.child,
    this.caption,
    this.status,
    this.actions = const [],
    this.maxWidth = Space.contentMaxWidth,
    this.scroll = true,
  });
  final String title;
  final String? caption;
  final Widget? status;
  final List<Widget> actions;
  final double maxWidth;
  final bool scroll;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final page = SectionPage(
      title: title,
      caption: caption,
      status: status,
      actions: actions,
      maxWidth: maxWidth,
      scroll: scroll,
      child: child,
    );
    return isDesktop(context) ? page : CompactButtons(child: page);
  }
}
