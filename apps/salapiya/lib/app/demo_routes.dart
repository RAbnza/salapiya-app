import 'package:flutter/material.dart';

import '../design_system/kit/motion_transitions.dart';
import '../design_system/kit/section_page.dart';
import '../design_system/motion.dart';
import '../features/finance/presentation/financial_widgets.dart';

export '../design_system/kit/section_page.dart' show RouteEscape;

/// A single SDK stack for detail/task/utility routes. Primary tabs never push.
/// Await removal before unlocking callers and restoring their focus.
/// The page title travels as the route arguments for the shell's breadcrumb.
Future<T?> openDemoPage<T>(
  BuildContext context,
  Widget page,
  String name, {
  String? title,
}) async {
  if (!(ModalRoute.of(context)?.isCurrent ?? true)) return null;
  final origin = FocusManager.instance.primaryFocus;
  final route = _demoRoute<T>(context, page, name, title);
  final result = await Navigator.of(context).push<T>(route);
  await route.completed;
  // A page replaced by another (Add a debt's "A new loan") is still covered:
  // focus comes back only when its opener shows again.
  final opener = origin?.context;
  if (opener != null &&
      opener.mounted &&
      (ModalRoute.of(opener)?.isCurrent ?? true)) {
    origin!.requestFocus();
  }
  return result;
}

/// Puts [page] in place of the current page, as the same kind of route, for
/// a form that hands over to another (Add a debt's "A new loan" opens Log a
/// new loan).
Future<void> replaceDemoPage(
  BuildContext context,
  Widget page,
  String name, {
  String? title,
}) => Navigator.of(
  context,
).pushReplacement<void, void>(_demoRoute<void>(context, page, name, title));

PageRouteBuilder<T> _demoRoute<T>(
  BuildContext context,
  Widget page,
  String name,
  String? title,
) {
  final reduced = MediaQuery.disableAnimationsOf(context);
  return PageRouteBuilder<T>(
    settings: RouteSettings(
      name: name,
      arguments:
          title ??
          switch (page) {
            FinancePage(:final title) ||
            DemoPage(:final title) ||
            SectionPage(:final title) => title,
            _ => null,
          },
    ),
    // Page forward and back (0.9, §10): instant with reduced motion.
    transitionDuration: reduced ? Duration.zero : Motion.long,
    reverseTransitionDuration: reduced
        ? Duration.zero
        : Motion.exitOf(Motion.long),
    pageBuilder: (_, _, _) => page,
    transitionsBuilder: (_, animation, secondary, child) =>
        PageMotion(animation: animation, secondary: secondary, child: child),
  );
}

class DemoPage extends StatelessWidget {
  const DemoPage({super.key, required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => RouteEscape(
    child: Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
              child: Row(
                children: [
                  const BackButton(),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'DEMO · synthetic data · resets when closed',
                        ),
                        const SizedBox(height: 24),
                        child,
                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
