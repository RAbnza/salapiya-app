import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show timeDilation;
import 'package:flutter/services.dart';

import '../../prototype/fixtures.dart';
import '../cue.dart';
import '../theme.dart';
import 'kit.dart';
import 'review.dart' show FormStatus;

// Debug-only component gallery. main.dart starts it only when kDebugMode is
// true and SALAPIYA_COMPONENTS is defined, so release builds tree-shake it.
// Amounts are synthetic, formatted by the app's own DemoMoney.format.

enum _ThemeView { both, light, dark, highContrast }

class ComponentGalleryApp extends StatefulWidget {
  const ComponentGalleryApp({super.key});
  @override
  State<ComponentGalleryApp> createState() => _ComponentGalleryAppState();
}

class _ComponentGalleryAppState extends State<ComponentGalleryApp> {
  TargetPlatform platform = defaultTargetPlatform;
  _ThemeView view = _ThemeView.both;
  double textScale = 1;
  bool reduceMotion = false;

  /// Slow motion (0.9): every animation at a fifth of its speed, to check
  /// a new one against the system.
  bool slow = false;

  /// Closes what a guided tour's step didn't ask for (1.0).
  final tourGuard = TourRouteGuard();

  @override
  void dispose() {
    timeDilation = 1;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Salapiya components',
    debugShowCheckedModeBanner: false,
    theme: SalapiyaTheme.build(Brightness.light),
    navigatorObservers: [tourGuard],
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
        disableAnimations:
            reduceMotion || MediaQuery.disableAnimationsOf(context),
      ),
      child: TourHost(child: child!),
    ),
    home: Builder(builder: _page),
  );

  Widget _page(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final shown = !wide && view == _ThemeView.both ? _ThemeView.light : view;
    Widget pane(Brightness b, {bool hc = false}) => _Pane(
      key: ValueKey('$b-$hc'),
      id: '${b.name}${hc ? '-hc' : ''}',
      theme: SalapiyaTheme.build(b, highContrast: hc, platform: platform),
    );
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Toolbar(
              wide: wide,
              platform: platform,
              view: shown,
              textScale: textScale,
              reduceMotion: reduceMotion,
              slow: slow,
              onSlow: (v) => setState(() {
                slow = v;
                timeDilation = v ? 5 : 1;
              }),
              onPlatform: (v) => setState(() => platform = v),
              onView: (v) => setState(() => view = v),
              onTextScale: (v) => setState(() => textScale = v),
              onReduceMotion: (v) => setState(() => reduceMotion = v),
            ),
            const Divider(height: 1, thickness: 1),
            Expanded(
              child: switch (shown) {
                _ThemeView.both => Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: pane(Brightness.light)),
                    const VerticalDivider(width: 1, thickness: 1),
                    Expanded(child: pane(Brightness.dark)),
                  ],
                ),
                _ThemeView.light => pane(Brightness.light),
                _ThemeView.dark => pane(Brightness.dark),
                _ThemeView.highContrast => pane(Brightness.light, hc: true),
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.wide,
    required this.platform,
    required this.view,
    required this.textScale,
    required this.reduceMotion,
    required this.slow,
    required this.onSlow,
    required this.onPlatform,
    required this.onView,
    required this.onTextScale,
    required this.onReduceMotion,
  });
  final bool wide, reduceMotion, slow;
  final ValueChanged<bool> onSlow;
  final TargetPlatform platform;
  final _ThemeView view;
  final double textScale;
  final ValueChanged<TargetPlatform> onPlatform;
  final ValueChanged<_ThemeView> onView;
  final ValueChanged<double> onTextScale;
  final ValueChanged<bool> onReduceMotion;
  @override
  Widget build(BuildContext context) {
    final w = WidthClass.of(context);
    return ColoredBox(
      color: CraftTheme.of(context).surface,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(
          horizontal: Space.pageGutter(w),
          vertical: Space.sm,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (i, picker) in <Widget>[
              OptionPicker<TargetPlatform>(
                label: 'Platform behavior',
                value: platform == TargetPlatform.android
                    ? TargetPlatform.android
                    : TargetPlatform.windows,
                onChanged: onPlatform,
                options: const [
                  PickerOption(value: TargetPlatform.windows, label: 'Windows'),
                  PickerOption(value: TargetPlatform.android, label: 'Android'),
                ],
              ),
              OptionPicker<_ThemeView>(
                label: 'Theme',
                value: view,
                onChanged: onView,
                options: [
                  if (wide)
                    const PickerOption(value: _ThemeView.both, label: 'Both'),
                  const PickerOption(value: _ThemeView.light, label: 'Light'),
                  const PickerOption(value: _ThemeView.dark, label: 'Dark'),
                  const PickerOption(
                    value: _ThemeView.highContrast,
                    label: 'Contrast',
                  ),
                ],
              ),
              OptionPicker<double>(
                label: 'Text size',
                value: textScale,
                onChanged: onTextScale,
                options: const [
                  PickerOption(value: 1, label: '100%'),
                  PickerOption(value: 2, label: '200%'),
                ],
              ),
              OptionPicker<bool>(
                label: 'Motion',
                value: reduceMotion,
                onChanged: onReduceMotion,
                options: const [
                  PickerOption(value: false, label: 'Normal'),
                  PickerOption(value: true, label: 'Reduced'),
                ],
              ),
              OptionPicker<bool>(
                key: const ValueKey('gallery-slow-motion'),
                label: 'Speed',
                value: slow,
                onChanged: onSlow,
                options: const [
                  PickerOption(value: false, label: 'Normal'),
                  PickerOption(value: true, label: 'Slow ×5'),
                ],
              ),
            ].indexed) ...[
              if (i > 0) const SizedBox(width: Space.xl),
              IntrinsicWidth(child: picker),
            ],
          ],
        ),
      ),
    );
  }
}

/// One theme's copy of every section.
class _Pane extends StatelessWidget {
  const _Pane({super.key, required this.theme, required this.id});
  final ThemeData theme;

  /// Keeps each pane's tour targets apart when two panes show.
  final String id;
  @override
  Widget build(BuildContext context) => Theme(
    data: theme,
    child: Builder(
      builder: (context) {
        final w = WidthClass.of(context);
        final sections = <(String, String, Widget)>[
          (
            'Sample form',
            'Log a debt payment at the compact form scale.',
            const _SampleForm(),
          ),
          (
            'Guided tour',
            'A sample tour of a small frame. The sidebar step is left out '
                'in a narrow pane; Activity and New tap through.',
            _TourSample(pane: id),
          ),
          (
            'Motion and sound',
            'Every pattern from the Motion section. Slow ×5 in the '
                'toolbar slows them down to check.',
            const _Motion(),
          ),
          (
            'Buttons',
            'Hover, Tab and press to see each state.',
            const _Buttons(),
          ),
          (
            'Form fields',
            'Label above, helper below, ⓘ for what it does.',
            const _Fields(),
          ),
          (
            'Option picker',
            'Each option says what it does before you choose.',
            const _Pickers(),
          ),
          (
            'Dialogs and sheets',
            'Confirmations are dialogs; choices are sheets on Android.',
            const _Modals(),
          ),
          (
            'Cards and section headers',
            'One focal value per card.',
            const _Cards(),
          ),
          (
            'Tabs and swiping',
            'On Android, swipe the card sideways; the chart keeps its drags.',
            const _Tabs(),
          ),
          ('List rows', 'Right side centered on the row.', const _Rows()),
          (
            'Image cropper',
            'Drag, pinch, scroll or the slider; arrow keys, + and −.',
            const _Cropper(),
          ),
          (
            'Tick rows and quantities',
            'A 48 tall tick; an exact amount with its unit.',
            const _Ticks(),
          ),
          ('Status', 'Icon and words, never color alone.', const _Status()),
          ('Amounts', 'Formatted by the app; display only.', const _Amounts()),
          (
            'Google sign-in',
            "Follows Google's branding, not the Salapiya theme.",
            const _Google(),
          ),
          (
            'Empty, loading and error',
            'Static skeletons; calm error text.',
            const _States(),
          ),
        ];
        return ColoredBox(
          color: CraftTheme.of(context).canvas,
          child: DefaultTextStyle.merge(
            style: TextStyle(color: CraftTheme.of(context).text),
            child: ListView.separated(
              padding: EdgeInsets.fromLTRB(
                Space.pageGutter(w),
                Space.pageTop(w),
                Space.pageGutter(w),
                Space.pageBottom(w),
              ),
              itemCount: sections.length,
              separatorBuilder: (_, _) => SizedBox(height: Space.sectionGap(w)),
              itemBuilder: (context, i) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionHeader(sections[i].$1, caption: sections[i].$2),
                  SizedBox(height: Space.headerGap(w)),
                  sections[i].$3,
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

String _php(int centavos) => DemoMoney.format(BigInt.from(centavos));

/// The motion system on one card (0.9): the tokens, then each pattern with
/// a way to play it, and the five sounds.
class _Motion extends StatefulWidget {
  const _Motion();
  @override
  State<_Motion> createState() => _MotionState();
}

class _MotionState extends State<_Motion> with SingleTickerProviderStateMixin {
  late final curves = AnimationController(vsync: this, duration: Motion.long);
  int saved = 0, shakes = 0, paidOff = 0;
  int total = 12500000;
  String? error;

  @override
  void dispose() {
    curves.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    Widget label(String s) =>
        Text(s, style: text.labelMedium?.copyWith(color: c.secondary));
    final durations = [
      ('quick', Motion.quick, 'press, hover, focus, toggles'),
      ('short', Motion.short, 'menus, chips, the segmented pill'),
      ('medium', Motion.medium, 'sheets, dialogs, lists, press release'),
      ('long', Motion.long, 'pages, rolling amounts, progress'),
      ('tick', Motion.tick, 'the success tick'),
      ('moment', Motion.moment, 'Debt paid off'),
    ];
    final curveRows = [
      ('enter', Motion.enter),
      ('exit', Motion.exit),
      ('move', Motion.move),
      ('spring', Motion.spring),
    ];
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          label('Durations'),
          const SizedBox(height: Space.sm),
          for (final (name, d, use) in durations)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.xs),
              child: LayoutBuilder(
                builder: (context, box) => Row(
                  children: [
                    SizedBox(
                      width: Space.xxxl * 2,
                      child: Text(
                        '$name ${d.inMilliseconds}',
                        style: text.bodySmall,
                      ),
                    ),
                    Container(
                      height: Space.sm,
                      width:
                          (box.maxWidth - Space.xxxl * 2) *
                          d.inMilliseconds /
                          Motion.moment.inMilliseconds /
                          2,
                      decoration: BoxDecoration(
                        color: c.primary,
                        borderRadius: BorderRadius.circular(Radii.pill),
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: Text(
                        use,
                        style: text.bodySmall?.copyWith(color: c.secondary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: Space.md),
          Row(
            children: [
              Expanded(child: label('Curves, over long')),
              AppButton.secondary(
                'Play curves',
                icon: Icons.play_arrow_rounded,
                onPressed: () => curves.forward(from: 0),
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
          for (final (name, curve) in curveRows)
            SizedBox(
              height: Space.xl,
              child: Row(
                children: [
                  SizedBox(
                    width: Space.xxxl * 2,
                    child: Text(name, style: text.bodySmall),
                  ),
                  Expanded(
                    child: AnimatedBuilder(
                      animation: curves,
                      builder: (context, _) => Align(
                        alignment: Alignment(
                          -1 + 2 * curve.transform(curves.value),
                          0,
                        ),
                        child: Container(
                          width: Space.md,
                          height: Space.md,
                          decoration: BoxDecoration(
                            color: c.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: Space.lg),
          label('Press: 94% an icon button, 96% a button, 98% a card'),
          const SizedBox(height: Space.sm),
          Wrap(
            spacing: Space.md,
            runSpacing: Space.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppIconButton(
                icon: Icons.add,
                tooltip: 'Add',
                variant: AppIconButtonVariant.filled,
                onPressed: () {},
              ),
              AppButton('Log payment', onPressed: () {}),
            ],
          ),
          const SizedBox(height: Space.sm),
          SurfaceCard(
            onTap: () {},
            title: 'A tappable card',
            child: const Text('Press and hold; it sinks 2% and springs back.'),
          ),
          const SizedBox(height: Space.lg),
          Row(
            children: [
              Expanded(child: label('Saved: the tick, with the success sound')),
              AppButton.secondary(
                'Play',
                icon: Icons.play_arrow_rounded,
                onPressed: () => setState(() => saved++),
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
          FormStatus(
            key: ValueKey('gallery-saved-$saved'),
            title: 'Payment logged',
            message: '${_php(250000)} to GLoan · today',
            tone: NoticeTone.success,
          ),
          Row(
            children: [
              Expanded(
                child: label('Paid off: the tick, a burst, the paid-off sound'),
              ),
              AppButton.secondary(
                'Play',
                icon: Icons.play_arrow_rounded,
                onPressed: () => setState(() => paidOff++),
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
          FormStatus(
            key: ValueKey('gallery-paid-off-$paidOff'),
            title: 'Paid off',
            message: 'GLoan · nothing left to pay',
            tone: NoticeTone.success,
            paidOff: true,
          ),
          Row(
            children: [
              Expanded(
                child: label('Refused: the field shakes, the error sounds'),
              ),
              AppButton.secondary(
                'Play',
                icon: Icons.play_arrow_rounded,
                onPressed: () {
                  setState(() {
                    shakes++;
                    error = 'More than what you owe. Check the amount.';
                  });
                  Cue.error(context);
                },
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
          ErrorShake(
            trigger: shakes,
            child: HelpTextField(
              label: 'Amount',
              helper: 'What you paid this time.',
              errorText: error,
            ),
          ),
          const SizedBox(height: Space.lg),
          label('An amount after my change'),
          const SizedBox(height: Space.sm),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              AppButton.secondary(
                'Pay ${_php(125050)}',
                onPressed: () {
                  MyChange.mark();
                  setState(() => total -= 125050);
                },
              ),
              AppButton.secondary(
                'Add ${_php(980000)}',
                onPressed: () {
                  MyChange.mark();
                  setState(() => total += 980000);
                },
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
          MoneyAmount(
            _php(total),
            kind: MoneyKind.owed,
            size: MoneySize.card,
            textAlign: TextAlign.start,
            roll: true,
          ),
          const SizedBox(height: Space.lg),
          label('Sounds'),
          const SizedBox(height: Space.sm),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              for (final (name, play)
                  in <(String, void Function(BuildContext))>[
                    ('Success', Cue.saved),
                    ('Error', Cue.error),
                    ('Soft down', Cue.softDown),
                    ('Paid off', Cue.paidOff),
                    ('Chime', Cue.chime),
                  ])
                AppButton.tertiary(
                  name,
                  icon: Icons.volume_up_outlined,
                  onPressed: () => play(context),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// `ImageCropper` on a sample drawn here, so the gallery needs no asset.
class _Cropper extends StatefulWidget {
  const _Cropper();
  @override
  State<_Cropper> createState() => _CropperState();
}

class _CropperState extends State<_Cropper> {
  ui.Image? image;
  Rect? crop;

  @override
  void initState() {
    super.initState();
    final recorder = ui.PictureRecorder();
    const size = Size(Space.xxxl * 16, Space.xxxl * 12);
    final canvas = Canvas(recorder);
    final series = const CraftTheme(dark: false).chartSeries;
    for (var i = 0; i < series.length; i++) {
      canvas.drawRect(
        Rect.fromLTWH(
          size.width / series.length * i,
          0,
          size.width / series.length,
          size.height,
        ),
        Paint()..color = series[i],
      );
    }
    canvas.drawCircle(
      size.center(Offset.zero),
      size.shortestSide / 4,
      Paint()..color = series.first.withValues(alpha: .5),
    );
    recorder
        .endRecording()
        .toImage(size.width.round(), size.height.round())
        .then((drawn) {
          if (mounted) {
            setState(() => image = drawn);
          } else {
            drawn.dispose();
          }
        });
  }

  @override
  void dispose() {
    image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final drawn = image;
    if (drawn == null) return const SizedBox(height: Space.xxxl);
    return Wrap(
      spacing: Space.xl,
      runSpacing: Space.md,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: Space.xxxl * 7,
          child: ImageCropper(
            image: drawn,
            onChanged: (r) => setState(() => crop = r),
          ),
        ),
        Text(
          crop == null
              ? 'Kept: whole'
              : 'Kept: ${crop!.width.round()} × ${crop!.height.round()} at '
                    '${crop!.left.round()}, ${crop!.top.round()}',
        ),
      ],
    );
  }
}

/// `AppTabs` over a `SwipeTabs` body: a swipe does what a tap on the row
/// does. Spending's chart is in a `NoTabSwipe`, and Activity's period
/// control scrolls sideways at large text, so both win their own drags.
class _Tabs extends StatefulWidget {
  const _Tabs();
  @override
  State<_Tabs> createState() => _TabsState();
}

class _TabsState extends State<_Tabs> {
  static const tabs = ['Summary', 'Spending', 'Activity'];
  static const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const spent = [42000, 18050, 0, 63500, 27025, 91000, 15000];
  String tab = tabs.first;
  String period = 'Week';

  void select(String next) => setState(() => tab = next);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppTabs<String>(
        tabs: [for (final t in tabs) (t, t)],
        selected: tab,
        onSelected: select,
      ),
      SizedBox(height: Space.cardGapOf(context)),
      SwipeTabs<String>(
        tabs: tabs,
        selected: tab,
        onSelected: select,
        child: SurfaceCard(
          title: tab,
          caption: switch (tab) {
            'Spending' => 'Drag across the bars for each day',
            'Activity' => 'The period control scrolls at 200% text',
            _ => 'A fling or a drag past a third changes tab',
          },
          child: switch (tab) {
            'Spending' => OverviewBarChart(
              values: [for (final v in spent) BigInt.from(v)],
              label: (i) => days[i],
              tooltip: (i) => '${days[i]} · ${_php(spent[i])}',
              semanticsLabel: 'Spending by day',
            ),
            'Activity' => Align(
              alignment: AlignmentDirectional.centerStart,
              child: MiniSegmented<String>(
                label: 'Period',
                options: const [
                  ('Week', 'This week'),
                  ('Month', 'This month'),
                  ('Quarter', 'This quarter'),
                  ('Year', 'This year'),
                ],
                selected: period,
                onSelected: (v) => setState(() => period = v),
              ),
            ),
            _ => const Text(
              'Swiping stops at the first and last tab, and the reduced '
              'motion switch makes it change without sliding.',
            ),
          },
        ),
      ),
    ],
  );
}

/// Equal-width cards with the grid-owned gap (§4).
Widget _grid(BuildContext context, List<Widget> children) => LayoutBuilder(
  builder: (context, box) {
    final gap = Space.cardGapOf(context);
    final columns = (box.maxWidth / (Space.formMaxWidth / 2)).floor().clamp(
      1,
      children.length,
    );
    final width = (box.maxWidth - gap * (columns - 1)) / columns;
    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: [for (final c in children) SizedBox(width: width, child: c)],
    );
  },
);

Widget _labelled(BuildContext context, String label, Widget child) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(
      label,
      style: Theme.of(context).textTheme.labelSmall
          ?.copyWith(color: CraftTheme.of(context).secondary),
    ),
    const SizedBox(height: Space.sm),
    child,
  ],
);

class _Buttons extends StatefulWidget {
  const _Buttons();
  @override
  State<_Buttons> createState() => _ButtonsState();
}

class _ButtonsState extends State<_Buttons> {
  bool busy = false;
  @override
  Widget build(BuildContext context) {
    void noop() {}
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _labelled(
            context,
            'VARIANTS',
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                AppButton('Log expense', icon: Icons.add, onPressed: noop),
                AppButton.secondary('Edit debt', onPressed: noop),
                AppButton.tertiary('Show details', onPressed: noop),
                AppButton.destructive(
                  'Delete debt',
                  icon: Icons.delete_outline,
                  onPressed: noop,
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.groupGap),
          _labelled(
            context,
            'DISABLED WITH REASON AND BUSY',
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                const AppButton(
                  'Log debt payment',
                  onPressed: null,
                  disabledReason: 'Add a debt first.',
                ),
                const AppButton.secondary(
                  'Export',
                  onPressed: null,
                  disabledReason: 'Nothing to export yet.',
                ),
                AppButton(
                  'Save changes',
                  icon: Icons.check,
                  busy: busy,
                  onPressed: () => setState(() => busy = true),
                ),
                AppButton.tertiary(
                  'Reset busy',
                  onPressed: () => setState(() => busy = false),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.groupGap),
          _labelled(
            context,
            'ICON BUTTONS',
            Wrap(
              spacing: Space.sm,
              children: [
                AppIconButton(
                  icon: Icons.edit_outlined,
                  tooltip: 'Edit',
                  onPressed: noop,
                ),
                AppIconButton(
                  icon: Icons.add,
                  tooltip: 'Add',
                  variant: AppIconButtonVariant.filled,
                  onPressed: noop,
                ),
                AppIconButton(
                  icon: Icons.more_horiz,
                  tooltip: 'More actions',
                  variant: AppIconButtonVariant.outlined,
                  onPressed: noop,
                ),
                const AppIconButton(
                  icon: Icons.delete_outline,
                  tooltip: 'Delete (unavailable)',
                  onPressed: null,
                ),
                AppIconButton(
                  icon: Icons.close,
                  tooltip: 'Remove',
                  variant: AppIconButtonVariant.destructive,
                  onPressed: noop,
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.groupGap),
          // Delete, remove, discard and let go are red wherever they show.
          _labelled(
            context,
            'DESTRUCTIVE',
            Wrap(
              spacing: Space.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                CardMenu(
                  tooltip: 'More actions',
                  items: [
                    MenuItemButton(
                      leadingIcon: const Icon(Icons.edit_outlined),
                      onPressed: noop,
                      child: const Text('Edit details'),
                    ),
                    const Divider(height: 1),
                    DeleteMenuItem(label: 'Delete debt', onPressed: noop),
                  ],
                ),
                CardLink(
                  'Remove',
                  chevron: false,
                  destructive: true,
                  onPressed: noop,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Fields extends StatefulWidget {
  const _Fields();
  @override
  State<_Fields> createState() => _FieldsState();
}

class _FieldsState extends State<_Fields> {
  final countFocus = FocusNode(), dateFocus = FocusNode();
  final currency = TextEditingController(text: 'PHP');
  bool hide = false, remind = true;
  DateTime? firstDue, statement = DateTime(2026, 10, 15);
  @override
  void dispose() {
    countFocus.dispose();
    dateFocus.dispose();
    currency.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SurfaceCard(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: Space.formMaxWidth),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FormErrorSummary(
            errors: [
              FieldError(
                'Installments',
                'Enter a whole number from 1 to 360.',
                focusNode: countFocus,
              ),
              FieldError(
                'First due date',
                'Choose the first due date.',
                focusNode: dateFocus,
              ),
            ],
          ),
          const SizedBox(height: Space.groupGap),
          Text(
            '* Required',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: CraftTheme.of(context).secondary),
          ),
          const SizedBox(height: Space.fieldGap),
          const HelpTextField(
            label: 'Debt name',
            hintText: 'Example: car loan',
            required: true,
          ),
          const SizedBox(height: Space.fieldGap),
          const HelpTextField(
            label: 'Current balance',
            amount: true,
            required: true,
            helper: "The amount on your lender's latest statement.",
            info: 'This becomes the starting balance. Payments you log later reduce it.',
          ),
          const SizedBox(height: Space.fieldGap),
          HelpTextField(
            label: 'Installments',
            focusNode: countFocus,
            required: true,
            helper: 'How many payments are left.',
            info: 'Each payment you log is matched to the earliest unpaid due date.',
            errorText: 'Enter a whole number from 1 to 360.',
          ),
          const SizedBox(height: Space.fieldGap),
          DateField(
            label: 'First due date',
            focusNode: dateFocus,
            required: true,
            value: firstDue,
            onChanged: (v) => setState(() => firstDue = v),
            helper: 'The next date a payment is due.',
            errorText: firstDue == null ? 'Choose the first due date.' : null,
          ),
          const SizedBox(height: Space.fieldGap),
          DateField(
            label: 'Statement date',
            value: statement,
            onChanged: (v) => setState(() => statement = v),
            helper: "The date on your lender's statement.",
            info: 'Due dates in your reminders count from this date.',
          ),
          const SizedBox(height: Space.fieldGap),
          const DateField(
            label: 'Closed on',
            value: null,
            onChanged: null,
            disabledReason: 'Only a fully paid debt can be closed.',
          ),
          const SizedBox(height: Space.fieldGap),
          const HelpTextField(
            label: 'Paid from',
            enabled: false,
            disabledReason: 'Add an account first.',
          ),
          const SizedBox(height: Space.fieldGap),
          HelpTextField(
            label: 'Currency',
            controller: currency,
            readOnly: true,
            helper: 'Salapiya records amounts in Philippine pesos.',
          ),
          const SizedBox(height: Space.groupGap),
          HelpField(
            label: 'Hide amounts',
            info: 'Replaces amounts on screen with "Amount hidden". Your records do not change.',
            helper: 'Useful when others can see your screen.',
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppSwitch(
                value: hide,
                onChanged: (v) => setState(() => hide = v),
              ),
            ),
          ),
          const SizedBox(height: Space.fieldGap),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: remind,
            onChanged: (v) => setState(() => remind = v ?? false),
            title: const Text('Remind me before each due date'),
          ),
        ],
      ),
    ),
  );
}

class _Pickers extends StatefulWidget {
  const _Pickers();
  @override
  State<_Pickers> createState() => _PickersState();
}

class _PickersState extends State<_Pickers> {
  String period = 'month', amounts = 'same', repeats = 'monthly';
  String? required;
  static const repeatOptions = [
    PickerOption(
      value: 'once',
      label: 'Once',
      description: 'Records a single due date with no repeat.',
    ),
    PickerOption(
      value: 'weekly',
      label: 'Every week',
      description: 'Repeats on the same weekday.',
    ),
    PickerOption(
      value: 'biweekly',
      label: 'Every two weeks',
      description: 'Use when you are paid every other week.',
    ),
    PickerOption(
      value: 'monthly',
      label: 'Every month',
      description: 'Repeats on the same day each month.',
    ),
    PickerOption(
      value: 'quarterly',
      label: 'Every three months',
      description: 'Repeats four times a year.',
    ),
    PickerOption(
      value: 'custom',
      label: 'Custom interval',
      description: 'Use when your lender set a different number of days.',
    ),
  ];
  static const amountOptions = [
    PickerOption(
      value: 'same',
      label: 'Same each time',
      description: 'Splits the total evenly across all payments.',
    ),
    PickerOption(
      value: 'different',
      label: 'Different each time',
      description:
          'Use when your lender gave you a payment-by-payment schedule.',
    ),
  ];
  @override
  Widget build(BuildContext context) => SurfaceCard(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: Space.formMaxWidth),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OptionPicker<String>(
            label: 'Period',
            value: period,
            onChanged: (v) => setState(() => period = v),
            options: const [
              PickerOption(value: 'week', label: 'Week'),
              PickerOption(value: 'month', label: 'Month'),
              PickerOption(value: 'year', label: 'Year'),
            ],
          ),
          const SizedBox(height: Space.fieldGap),
          OptionPicker<String>(
            label: 'Payment amounts',
            info: 'Decides how the balance is spread across the schedule.',
            value: amounts,
            onChanged: (v) => setState(() => amounts = v),
            options: amountOptions,
          ),
          const SizedBox(height: Space.fieldGap),
          OptionPicker<String>(
            label: 'Repeats',
            info: 'Sets how often a due date comes up in your reminders.',
            value: repeats,
            onChanged: (v) => setState(() => repeats = v),
            options: repeatOptions,
          ),
          const SizedBox(height: Space.fieldGap),
          OptionPicker<String>(
            label: 'Reminder schedule',
            required: true,
            value: required,
            errorText: required == null ? 'Choose how often it repeats.' : null,
            onChanged: (v) => setState(() => required = v),
            style: PickerStyle.dropdown,
            options: repeatOptions,
          ),
          const SizedBox(height: Space.fieldGap),
          const OptionPicker<String>(
            label: 'Split method',
            value: 'same',
            onChanged: null,
            disabledReason:
                'Only the person who added the bill can change this.',
            options: amountOptions,
          ),
        ],
      ),
    ),
  );
}

class _Modals extends StatefulWidget {
  const _Modals();
  @override
  State<_Modals> createState() => _ModalsState();
}

class _ModalsState extends State<_Modals> {
  String result = 'None yet';
  void show(Object? value) =>
      setState(() => result = value?.toString() ?? 'Closed without choosing');
  @override
  Widget build(BuildContext context) => SurfaceCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            AppButton.secondary(
              'Confirmation',
              onPressed: () async => show(
                await showAdaptiveModal<String>(
                  context,
                  title: 'Archive this account?',
                  body: const Text(
                    'It stays in your history but leaves your account lists.',
                  ),
                  primary: const ModalAction(
                    'Archive account',
                    value: 'Archived',
                  ),
                ),
              ),
            ),
            AppButton.secondary(
              'Destructive confirmation',
              onPressed: () async => show(
                await showAdaptiveModal<String>(
                  context,
                  title: 'Delete this debt?',
                  body: const Text(
                    'Its schedule and logged payments are removed from this device.',
                  ),
                  primary: const ModalAction(
                    'Delete debt',
                    value: 'Deleted',
                    destructive: true,
                  ),
                ),
              ),
            ),
            AppButton.secondary(
              'Choice (adaptive)',
              onPressed: () async {
                var choice = 'same';
                show(
                  await showAdaptiveModal<String>(
                    context,
                    purpose: ModalPurpose.choice,
                    title: 'Payment amounts',
                    body: StatefulBuilder(
                      builder: (context, set) => OptionPicker<String>(
                        label: 'Amounts',
                        value: choice,
                        onChanged: (v) => set(() => choice = v),
                        options: _PickersState.amountOptions,
                      ),
                    ),
                    primary: ModalAction(
                      'Use this',
                      onPressed: () {
                        Navigator.of(context).pop(choice);
                        return false;
                      },
                    ),
                  ),
                );
              },
            ),
            AppButton.secondary(
              'Bottom sheet',
              onPressed: () async => show(
                await showAppSheet<String>(
                  context,
                  title: 'Log a transfer',
                  body: const HelpTextField(
                    label: 'Amount',
                    amount: true,
                    helper: 'Between your own accounts.',
                  ),
                  primary: const ModalAction('Log transfer', value: 'Logged'),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.md),
        Text(
          'Last result: $result',
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: CraftTheme.of(context).secondary),
        ),
      ],
    ),
  );
}

class _Cards extends StatelessWidget {
  const _Cards();
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _grid(context, [
        MetricTile(
          label: 'Spent this month',
          value: MoneyAmount(
            _php(1845075),
            kind: MoneyKind.spent,
            size: MoneySize.card,
            textAlign: TextAlign.start,
          ),
          context: '1–29 Oct · refunds subtracted',
        ),
        MetricTile(
          label: 'What you owe',
          value: MoneyAmount(
            _php(12500000),
            kind: MoneyKind.owed,
            size: MoneySize.card,
            textAlign: TextAlign.start,
          ),
          context: '3 debts · next due 5 Nov',
          trend: const StatusPill.dueSoon(),
        ),
        MetricTile(
          label: 'Owed to you',
          value: MoneyAmount(
            _php(80000),
            kind: MoneyKind.owedToYou,
            size: MoneySize.card,
            textAlign: TextAlign.start,
          ),
          context: 'Across 2 groups',
          onTap: () {},
        ),
      ]),
      SizedBox(height: Space.cardGapOf(context)),
      _grid(context, [
        SurfaceCard(
          title: 'Accounts',
          caption: 'Cash and bank',
          trailing: AppButton.tertiary('View all', onPressed: () {}),
          child: const Text('A card has one job and a title that names it.'),
        ),
        SurfaceCard(
          onTap: () {},
          title: 'Tappable card',
          child: const Text(
            'The whole card is one target, with hover and focus.',
          ),
        ),
      ]),
    ],
  );
}

class _Rows extends StatelessWidget {
  const _Rows();
  @override
  Widget build(BuildContext context) => SurfaceCard(
    child: ListGroup(
      leading: true,
      children: [
        ListRow(
          leading: Icons.account_balance_wallet_outlined,
          title: 'Cash wallet',
          trailing: MoneyAmount(_php(125000)),
        ),
        ListRow(
          leading: Icons.shopping_basket_outlined,
          title: 'Groceries',
          subtitle: 'Today · Everyday bank',
          trailing: MoneyAmount(_php(-245050), kind: MoneyKind.spent),
        ),
        ListRow(
          leading: Icons.directions_car_outlined,
          title: 'Car loan',
          subtitle: 'Next due 5 Nov',
          trailing: const StatusPill.dueSoon(),
          onTap: () {},
        ),
        ListRow(
          leading: Icons.group_outlined,
          title: 'Dinner with Tala',
          subtitle: 'Shared expenses',
          trailing: MoneyAmount(_php(40000), kind: MoneyKind.owedToYou),
          onTap: () {},
        ),
      ],
    ),
  );
}

class _Ticks extends StatefulWidget {
  const _Ticks();
  @override
  State<_Ticks> createState() => _TicksState();
}

class _TicksState extends State<_Ticks> {
  final ticked = <String>{'Eggs'};
  final amount = TextEditingController(text: '1.5');
  final unit = TextEditingController(text: 'kg');

  @override
  void dispose() {
    amount.dispose();
    unit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SurfaceCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (name, line, price) in [
          ('Chicken thighs', '1.5 kg', 33000),
          ('Eggs', '1 dozen', 9500),
        ])
          CheckRow(
            title: name,
            subtitle: line,
            checked: ticked.contains(name),
            trailing: MoneyAmount(_php(price)),
            onChanged: (on) =>
                setState(() => on ? ticked.add(name) : ticked.remove(name)),
            onTap: () {},
          ),
        const SizedBox(height: Space.md),
        CompactForm(
          child: QuantityField(
            amount: amount,
            unit: unit,
            units: const [
              ('pc', 'Piece (pc)'),
              ('kg', 'Kilogram (kg)'),
              ('L', 'Litre (L)'),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Status extends StatelessWidget {
  const _Status();
  @override
  Widget build(BuildContext context) => SurfaceCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            StatusPill.overdue(),
            StatusPill.dueToday(),
            StatusPill.dueSoon(),
            StatusPill.upcoming(),
            StatusPill.scheduleNotSet(),
            StatusPill.paidOff(),
            StatusPill.settled(),
            StatusPill(
              'Synced',
              icon: Icons.cloud_done_outlined,
              tone: PillTone.information,
            ),
          ],
        ),
        const SizedBox(height: Space.groupGap),
        for (final (tone, title, text) in const [
          (NoticeTone.information, null, 'Card credit is not money you have.'),
          (
            NoticeTone.success,
            'Saved on this device',
            'It syncs when you are online.',
          ),
          (
            NoticeTone.warning,
            'Needs review',
            'Two records changed on another device.',
          ),
          (
            NoticeTone.error,
            null,
            "Couldn't save. Your earlier records are unchanged.",
          ),
          (NoticeTone.neutral, null, 'Borrowed money is not income.'),
        ]) ...[
          InlineNotice(text, title: title, tone: tone),
          const SizedBox(height: Space.sm),
        ],
      ],
    ),
  );
}

class _Amounts extends StatelessWidget {
  const _Amounts();
  @override
  Widget build(BuildContext context) {
    final rows = <(String, Widget)>[
      ('Neutral', MoneyAmount(_php(2485050))),
      ('Spent', MoneyAmount(_php(-245050), kind: MoneyKind.spent)),
      ('You owe', MoneyAmount(_php(12500000), kind: MoneyKind.owed)),
      (
        'Owed to you',
        MoneyAmount(
          _php(80000),
          kind: MoneyKind.owedToYou,
          caption: 'Owed to you',
        ),
      ),
      ('Hidden', const MoneyAmount('Amount hidden')),
      ('Unknown', const MoneyAmount(null)),
    ];
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListGroup(
            children: [
              for (final (label, amount) in rows)
                ListRow(title: label, trailing: amount),
            ],
          ),
          const SizedBox(height: Space.groupGap),
          _labelled(
            context,
            'FOCAL (STEPS DOWN TO FIT)',
            MoneyAmount(
              _php(123456789012),
              size: MoneySize.focal,
              textAlign: TextAlign.start,
            ),
          ),
        ],
      ),
    );
  }
}

class _Google extends StatelessWidget {
  const _Google();

  /// Whether the official artwork is bundled; checked once for both panes.
  static final Future<bool> _bundled =
      AssetManifest.loadFromAssetBundle(rootBundle).then(
        (m) => m.listAssets().contains(
          ProviderBrands.google.asset(
            ProviderButtonTheme.light,
            ProviderButtonShape.rectangular,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _bundled,
    builder: (context, snapshot) {
      if (!snapshot.hasData) {
        return const LoadingSkeleton.lines(label: 'Google button', lines: 1);
      }
      if (!snapshot.data!) {
        return const InlineNotice(
          "Google's official button artwork is not bundled. "
          'No approximation is drawn.',
          title: 'Blocked: official asset missing',
          tone: NoticeTone.warning,
        );
      }
      Widget labelled(String label, Widget button) =>
          _labelled(context, label, button);
      return SurfaceCard(
        child: Wrap(
          spacing: Space.xl,
          runSpacing: Space.lg,
          children: [
            labelled('FOLLOWS APP THEME', GoogleSignInButton(onPressed: () {})),
            for (final theme in ProviderButtonTheme.values)
              for (final shape in ProviderButtonShape.values)
                labelled(
                  '${theme.name} · ${shape.name}'.toUpperCase(),
                  GoogleSignInButton(
                    theme: theme,
                    shape: shape,
                    onPressed: () {},
                  ),
                ),
            labelled('BUSY', GoogleSignInButton(busy: true, onPressed: () {})),
            labelled('DISABLED', const GoogleSignInButton(onPressed: null)),
          ],
        ),
      );
    },
  );
}

class _States extends StatelessWidget {
  const _States();
  @override
  Widget build(BuildContext context) => _grid(context, [
    SurfaceCard(
      child: EmptyState(
        icon: Icons.receipt_long_outlined,
        title: 'No debts yet',
        message: 'Add a debt you already have to track its schedule.',
        action: AppButton('Add a debt', icon: Icons.add, onPressed: () {}),
      ),
    ),
    const SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LoadingSkeleton.lines(label: 'activity'),
          SizedBox(height: Space.lg),
          LoadingSkeleton.row(label: 'accounts'),
        ],
      ),
    ),
    const LoadingSkeleton.card(label: 'this month'),
    SurfaceCard(
      child: ErrorState(
        title: "Couldn't load your accounts",
        message: 'Your records on this device are unchanged.',
        onRetry: () {},
        details: 'SqliteException(5): database is locked',
      ),
    ),
  ]);
}

/// The compact form scale on the real fields, in the order of Log a debt
/// payment (`NativeFinanceEditor`). Nothing here saves.
class _SampleForm extends StatefulWidget {
  const _SampleForm();
  @override
  State<_SampleForm> createState() => _SampleFormState();
}

class _SampleFormState extends State<_SampleForm> {
  final amount = TextEditingController(text: '2000.00');
  final reference = TextEditingController();
  String debt = 'phone', row = 'three', account = 'bank', cover = 'all';
  DateTime date = DateTime(2026, 10, 30);
  bool showError = false;

  @override
  void dispose() {
    amount.dispose();
    reference.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fieldGap = CompactForm.fieldGap;
    return CompactForm(
      child: Builder(
        builder: (context) => Align(
          alignment: AlignmentDirectional.topStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Space.formMaxWidth),
            child: SurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Step 1 of 2 · Details',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: CraftTheme.of(context).secondary),
                  ),
                  SizedBox(height: fieldGap(context)),
                  OptionPicker<String>(
                    label: 'Debt',
                    required: true,
                    style: PickerStyle.dropdown,
                    value: debt,
                    options: const [
                      PickerOption(value: 'phone', label: 'Phone installment'),
                      PickerOption(
                        value: 'family',
                        label: 'Loan from Tita Rosa',
                      ),
                    ],
                    onChanged: (v) => setState(() => debt = v),
                  ),
                  SizedBox(height: fieldGap(context)),
                  OptionPicker<String>(
                    label: 'Which payment?',
                    style: PickerStyle.dropdown,
                    helper: 'Only a payment logged against a due date counts toward it.',
                    value: row,
                    options: const [
                      PickerOption(value: '', label: 'Not tied to a due date'),
                      PickerOption(
                        value: 'three',
                        label: 'Installment 3 · Sun, 1 Nov · ₱2,000.00 left',
                      ),
                    ],
                    onChanged: (v) => setState(() => row = v),
                  ),
                  SizedBox(height: fieldGap(context)),
                  AmountField(
                    label: 'Amount',
                    required: true,
                    controller: amount,
                    errorText: showError ? 'Enter an amount above zero.' : null,
                  ),
                  SizedBox(height: fieldGap(context)),
                  OptionPicker<String>(
                    label: 'Paid from',
                    required: true,
                    style: PickerStyle.dropdown,
                    value: account,
                    options: const [
                      PickerOption(value: 'bank', label: 'Everyday bank'),
                      PickerOption(value: 'wallet', label: 'Mobile wallet'),
                    ],
                    onChanged: (v) => setState(() => account = v),
                  ),
                  SizedBox(height: fieldGap(context)),
                  DateField(
                    label: 'Date',
                    required: true,
                    value: date,
                    onChanged: (d) {
                      if (d != null) setState(() => date = d);
                    },
                  ),
                  OptionPicker<String>(
                    label: 'What does this payment cover?',
                    style: PickerStyle.radio,
                    info: 'Only choose the first if your lender confirmed it. If you are not sure, log it now and break it down later.',
                    value: cover,
                    options: const [
                      PickerOption(
                        value: 'all',
                        label: 'All of it lowers what I owe',
                        description: 'Your lender confirmed the whole amount goes to your debt.',
                      ),
                      PickerOption(
                        value: 'unknown',
                        label: "I don't know the breakdown yet",
                        description: 'Logs the payment now. You can break it down later.',
                      ),
                      PickerOption(
                        value: 'exact',
                        label: 'I have the exact breakdown',
                        description:
                            'Enter what went to your debt, interest and fees.',
                      ),
                    ],
                    onChanged: (v) => setState(() => cover = v),
                  ),
                  SizedBox(height: fieldGap(context)),
                  FormMoreDetails(
                    children: [
                      SizedBox(height: fieldGap(context)),
                      HelpTextField(
                        label: 'Lender reference',
                        controller: reference,
                      ),
                    ],
                  ),
                  SizedBox(height: CompactForm.groupGap(context)),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: Space.sm,
                    children: [
                      AppButton.secondary(
                        showError ? 'Hide the error' : 'Show an error',
                        onPressed: () => setState(() => showError = !showError),
                      ),
                      AppButton('Review', onPressed: () {}),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The tour kit on a small frame (1.0): a title, a sidebar on wide panes,
/// tabs and New that tap through, and the tab's content. The words are a
/// sample; each real tour's words are approved with it.
class _TourSample extends StatefulWidget {
  const _TourSample({required this.pane});
  final String pane;
  @override
  State<_TourSample> createState() => _TourSampleState();
}

class _TourSampleState extends State<_TourSample> {
  final marks = MemoryTourMarks();
  final menu = MenuController();
  String tab = 'accounts';
  TourEnd? last;

  String id(String part) => '${widget.pane}.$part';

  GuidedTour get tour => GuidedTour(
    id: 'sample',
    label: 'Sample data',
    steps: [
      TourStep(
        target: id('title'),
        title: 'Where you are',
        body: 'The section’s name. Each section keeps one kind of record.',
      ),
      TourStep(
        target: id('sidebar'),
        title: 'Every section',
        body: 'Go to any section from here. On a phone, the dock does this.',
      ),
      TourStep.tapThrough(
        target: id('tabs'),
        title: 'Tabs',
        body: 'Each tab is one view of this section. Tap Activity to open it.',
        action: 'Open Activity',
      ),
      TourStep(
        target: id('content'),
        title: 'What the tab shows',
        body: 'Activity lists what you logged, newest first.',
      ),
      TourStep.tapThrough(
        target: id('new'),
        title: 'New',
        body:
            'New logs something that happened, or adds something to track. '
            'Tap New to see the list.',
        action: 'Open New',
        opens: true,
        chapter: 'New',
      ),
      TourStep(
        target: id('inside'),
        title: 'Everything you can log',
        body: 'Each one opens its form. Nothing is saved until you save it.',
        chapter: 'New',
      ),
    ],
  );

  void openNew(BuildContext context) {
    if (isDesktop(context)) {
      menu.isOpen ? menu.close() : menu.open();
      return;
    }
    showAppSheet<void>(
      context,
      title: 'New',
      primary: null,
      body: TourTarget(
        id: id('inside'),
        child: ListGroup(
          children: [
            ListRow(
              title: 'Log expense',
              chevron: false,
              onTap: () => Navigator.of(context).pop(),
            ),
            ListRow(
              title: 'Log income',
              chevron: false,
              onTap: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final newButton = AppMenuAnchor(
      controller: menu,
      menuChildren: [
        TourTarget(
          id: id('inside'),
          child: MenuItemButton(
            onPressed: () {},
            child: const Text('Log expense'),
          ),
        ),
        MenuItemButton(onPressed: () {}, child: const Text('Log income')),
      ],
      builder: (context, _, _) => TourTarget(
        id: id('new'),
        onActivate: () => openNew(context),
        child: AppButton(
          'New',
          icon: Icons.add,
          onPressed: () => openNew(context),
        ),
      ),
    );
    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: TourTarget(
                  id: id('title'),
                  child: Text('Money', style: text.titleLarge),
                ),
              ),
            ),
            newButton,
          ],
        ),
        const SizedBox(height: Space.md),
        TourTarget(
          id: id('tabs'),
          onActivate: () => setState(() => tab = 'activity'),
          child: AppTabs(
            tabs: const [('accounts', 'Accounts'), ('activity', 'Activity')],
            selected: tab,
            onSelected: (v) => setState(() => tab = v),
          ),
        ),
        const SizedBox(height: Space.md),
        TourTarget(
          id: id('content'),
          child: SurfaceCard(
            title: tab == 'accounts' ? 'Accounts' : 'Activity',
            child: ListGroup(
              children: tab == 'accounts'
                  ? [
                      ListRow(
                        title: 'Cash wallet',
                        trailing: Text(_php(250000)),
                      ),
                      ListRow(
                        title: 'Everyday bank',
                        trailing: Text(_php(1834050)),
                      ),
                    ]
                  : [
                      ListRow(
                        title: 'Groceries',
                        subtitle: 'Today · Everyday bank',
                        trailing: Text(_php(124575)),
                      ),
                      ListRow(
                        title: 'Salary',
                        subtitle: 'Yesterday · Everyday bank',
                        trailing: Text(_php(3500000)),
                      ),
                    ],
            ),
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) => box.maxWidth < 600
              ? main
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TourTarget(
                      id: id('sidebar'),
                      child: Container(
                        width: Space.sidebarWidth,
                        padding: const EdgeInsets.all(Space.md),
                        decoration: BoxDecoration(
                          color: c.surface,
                          border: Border.all(color: c.divider),
                          borderRadius: BorderRadius.circular(
                            Radii.cardOf(context),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final name in ['Money', 'Debts', 'Groups'])
                              SizedBox(
                                height: Space.navItem,
                                child: Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Text(name, style: text.bodyMedium),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: Space.lg),
                    Expanded(child: main),
                  ],
                ),
        ),
        const SizedBox(height: Space.lg),
        Wrap(
          spacing: Space.md,
          runSpacing: Space.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AppButton(
              'Start the sample tour',
              icon: Icons.play_arrow,
              onPressed: () async {
                final end = await startTour(context, tour, marks: marks);
                if (mounted) setState(() => last = end);
              },
            ),
            Text(
              'Last: ${last?.name ?? 'not started'} · '
              'Seen: ${marks.tourSeen('sample') ? 'yes' : 'no'}',
              style: text.bodySmall?.copyWith(color: c.secondary),
            ),
          ],
        ),
      ],
    );
  }
}
