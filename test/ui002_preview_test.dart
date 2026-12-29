import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendsense/main.dart';
import 'package:spendsense/utils/app_colors.dart';
import 'package:spendsense/utils/app_effects.dart';
import 'package:spendsense/utils/app_icons.dart';
import 'package:spendsense/utils/app_palette.dart';
import 'package:spendsense/utils/app_spacing.dart';
import 'package:spendsense/utils/app_text_styles.dart';
import 'package:spendsense/utils/app_typography.dart';
import 'package:spendsense/widgets/app_badge.dart';
import 'package:spendsense/widgets/app_sheet.dart';
import 'package:spendsense/widgets/app_svg_icon.dart';
import 'package:spendsense/widgets/cycle_hero.dart';
import 'package:spendsense/widgets/floating_nav_bar.dart';
import 'package:spendsense/widgets/glass_card.dart';
import 'package:spendsense/widgets/home_action_dock.dart';
import 'package:spendsense/widgets/icon_well.dart';
import 'package:spendsense/widgets/quick_action_tile.dart';

/// UI-002 visual component previews (gate-blocked rollout specimen).
///
/// This is NOT an app-wide implementation: it assembles existing widgets
/// plus two specimens — a fragment-shader lens card (feasibility spike)
/// and settings rows using the expanded registry — so the owner can judge
/// the proposed direction from screenshots. Screens migrate only after
/// the physical-device performance gate and owner approval.
///
/// Capture (skipped in normal runs):
///   UI002_CAPTURE=1 UI002_EVIDENCE_DIR=.../ui002-previews \
///     flutter test test/ui002_preview_test.dart

Future<void> _loadFonts() async {
  final inter = FontLoader('Inter')
    ..addFont(rootBundle.load('assets/fonts/Inter-Variable.ttf'));
  await inter.load();
  final poppins = FontLoader('Poppins');
  for (final f in const [
    'Poppins-Regular.ttf',
    'Poppins-Medium.ttf',
    'Poppins-SemiBold.ttf',
    'Poppins-Bold.ttf',
  ]) {
    poppins.addFont(rootBundle.load('assets/fonts/$f'));
  }
  await poppins.load();

  final roots = <String>[
    if (Platform.environment['FLUTTER_ROOT'] != null)
      Platform.environment['FLUTTER_ROOT']!,
    '/root/toolchains/flutter-3.47.8',
    'E:/tools/flutter-3.47.8/flutter',
  ];
  for (final root in roots) {
    File? file;
    for (final name in const [
      'MaterialIcons-Regular.otf',
      'materialicons-regular.otf',
    ]) {
      final candidate =
          File('$root/bin/cache/artifacts/material_fonts/$name');
      if (candidate.existsSync()) {
        file = candidate;
        break;
      }
    }
    if (file != null) {
      final icons = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
      await icons.load();
      break;
    }
  }
}

Future<ui.FragmentProgram?> _tryLoadProgram(WidgetTester tester) async {
  try {
    return await tester.runAsync<ui.FragmentProgram>(
      () => ui.FragmentProgram.fromAsset('assets/shaders/ui002_lens.frag'),
    );
  } catch (_) {
    return null;
  }
}

class _Harness {
  final GlobalKey boundary = GlobalKey();
}

Future<_Harness> _pumpPreview(
  WidgetTester tester, {
  required bool dark,
  required bool reduced,
  required ui.FragmentProgram? program,
  Size logicalSize = const Size(390, 844),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = logicalSize * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  AppColors.applyPalette(AppPalette.premiumBlue);

  final harness = _Harness();
  await tester.pumpWidget(
    RepaintBoundary(
      key: harness.boundary,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: const SpendSenseApp().themeFor(
          dark ? Brightness.dark : Brightness.light,
          FontPreset.standard,
        ),
        home: MediaQuery(
          data: MediaQueryData(
            textScaler: TextScaler.linear(textScale),
          ),
          child: AppEffectsScope(
            reduceTransparency: reduced,
            child: _PreviewPage(program: program),
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
  return harness;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
  await tester.pump(const Duration(milliseconds: 900));
  // Let SVG/shader asset futures land before judging or capturing.
  await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)));
  await tester.pump();
}

Directory _outDir() {
  final dir = Directory(
    Platform.environment['UI002_EVIDENCE_DIR'] ??
        'docs/design-review/ui002-preview',
  );
  dir.createSync(recursive: true);
  return dir;
}

Future<void> _savePng(WidgetTester tester, _Harness h, String name) async {
  late ui.Image image;
  await tester.runAsync(() async {
    final object =
        h.boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    image = await object.toImage(pixelRatio: 2);
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    final file = File('${_outDir().path}/$name.png');
    await file.writeAsBytes(bytes.buffer.asUint8List());
  });
}

// ── Specimen page ─────────────────────────────────────────────────────────────

class _LensPainter extends CustomPainter {
  final ui.FragmentProgram program;
  final Color base;
  final Color edge;

  const _LensPainter({
    required this.program,
    required this.base,
    required this.edge,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final shader = program.fragmentShader();
    shader.setFloat(0, size.width);
    shader.setFloat(1, size.height);
    shader.setFloat(2, 20); // corner radius
    shader.setFloat(3, 0.85); // edge-light strength
    shader.setFloat(4, base.r * base.a);
    shader.setFloat(5, base.g * base.a);
    shader.setFloat(6, base.b * base.a);
    shader.setFloat(7, base.a);
    shader.setFloat(8, edge.r * edge.a);
    shader.setFloat(9, edge.g * edge.a);
    shader.setFloat(10, edge.b * edge.a);
    shader.setFloat(11, edge.a);
    final paint = Paint()..shader = shader;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset.zero & size,
        const Radius.circular(20),
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(_LensPainter old) =>
      old.program != program || old.base != base || old.edge != edge;
}

class _LensDemo extends StatelessWidget {
  final ui.FragmentProgram? program;
  const _LensDemo({required this.program});

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    return SizedBox(
      height: 110,
      child: Stack(
        children: [
          // Saturated stripes: the shader card must NOT refract these
          // (Flutter shaders cannot sample the backdrop) — that visible
          // non-effect is precisely the feasibility finding.
          Positioned.fill(
            child: Row(
              children: const [
                Expanded(child: ColoredBox(color: Color(0xFF7C3AED))),
                Expanded(child: ColoredBox(color: Color(0xFF2563EB))),
                Expanded(child: ColoredBox(color: Color(0xFF0EA5E9))),
              ],
            ),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: SizedBox(
                width: double.infinity,
                height: 76,
                child: program == null
                    ? DecoratedBox(
                        key: const Key('lens-card'),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceColor(context),
                          borderRadius:
                              BorderRadius.circular(AppRadius.xl),
                        ),
                        child: Center(
                          child: Text(
                            'Lens card — shader unavailable in this renderer',
                            style: AppText.label(context),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : CustomPaint(
                        key: const Key('lens-card'),
                        painter: _LensPainter(
                          program: program!,
                          base: dark
                              ? const Color(0xFF1B2A4A)
                              : const Color(0xFFDBEAFE),
                          edge: Colors.white,
                        ),
                        child: Center(
                          child: Text(
                            'Lens card — shader edge specular only',
                            style: AppText.label(context)
                                .copyWith(color: AppColors.textPrimary(context)),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(
          top: AppSpacing.lg,
          bottom: AppSpacing.sm,
        ),
        child: Text(text, style: AppText.title(context)),
      );
}

class _SpecimenRow extends StatelessWidget {
  final String svgAsset;
  final Color color;
  final String title;
  final String subtitle;

  const _SpecimenRow({
    required this.svgAsset,
    required this.color,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            IconWell(svgAsset: svgAsset, color: color),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.bodyStrong(context),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.caption(context),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            AppSvgIcon(
              AppIcons.cheveronRight,
              size: 18,
              color: AppColors.textTertiary(context),
            ),
          ],
        ),
      );
}

class _SheetSpecimen extends StatelessWidget {
  const _SheetSpecimen();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Add transaction', style: AppText.title(context)),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '₹420 · Blue Tokai',
              style: AppText.amount(context, size: 22),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Sheet chrome specimen — opaque themed surface (pilot recipe).',
              style: AppText.bodySmall(context),
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Save'),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
}

class _PreviewPage extends StatelessWidget {
  final ui.FragmentProgram? program;
  const _PreviewPage({required this.program});

  static const _navItems = [
    NavItem(Icons.home_rounded, 'HOME', svgAsset: AppIcons.home),
    NavItem(Icons.event_note_rounded, 'BILLS', svgAsset: AppIcons.calendar),
    NavItem(Icons.insights_rounded, 'INSIGHTS', svgAsset: AppIcons.chartBar),
    NavItem(Icons.credit_card_rounded, 'CARDS',
        svgAsset: AppIcons.creditCard),
    NavItem(Icons.settings_rounded, 'SETTINGS', svgAsset: AppIcons.cog),
  ];

  @override
  Widget build(BuildContext context) {
    final reduced = AppEffectsScope.reducedOf(context);
    return Scaffold(
      appBar: AppBar(title: const Text('UI-002 component preview')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.sm,
          AppSpacing.page,
          AppSpacing.fabClearance,
        ),
        children: [
          const _SectionTitle('Fragment-shader lens card (spike)'),
          _LensDemo(program: program),
          const _SectionTitle('Backdrop-blur glass (nav recipe)'),
          SizedBox(
            height: 88,
            child: Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          AppColors.brand,
                          AppColors.cyan,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.xl),
                    child: reduced
                        ? ColoredBox(
                            color: AppColors.surfaceColor(context),
                          )
                        : BackdropFilter(
                            filter: ui.ImageFilter.blur(
                              sigmaX: AppColors.glassBlurSigma,
                              sigmaY: AppColors.glassBlurSigma,
                            ),
                            child: ColoredBox(
                              color: AppColors.navFill(context),
                            ),
                          ),
                  ),
                ),
                Center(
                  child: Text(
                    reduced
                        ? 'Glass off — opaque fallback'
                        : 'Glass on — blurred backdrop',
                    style: AppText.label(context),
                  ),
                ),
              ],
            ),
          ),
          const _SectionTitle('Hero (existing CycleHero)'),
          CycleHero(
            spentMinor: 2443600,
            incomeMinor: 6500000,
            budgetMinor: 4000000,
            transactionCount: 10,
            topCategory: 'Bills',
            periodLabel: '1 Dec – 31 Dec',
            periodEnd: DateTime.now().add(const Duration(days: 2)),
            previousSpentMinor: 2100000,
            visible: true,
            onToggleVisibility: () {},
            onSetBudget: () {},
          ),
          const _SectionTitle('Dock (existing HomeActionDock)'),
          HomeActionDock(
            actions: [
              QuickAction(
                label: 'Add expense',
                icon: Icons.south_west_rounded,
                svgAsset: AppIcons.arrowThickDown,
                rotationDegrees: 45,
                onTap: () {},
              ),
              QuickAction(
                label: 'Add income',
                icon: Icons.north_east_rounded,
                svgAsset: AppIcons.arrowThickUp,
                rotationDegrees: 45,
                onTap: () {},
              ),
              QuickAction(
                label: 'Sync SMS',
                icon: Icons.sync_rounded,
                svgAsset: AppIcons.refresh,
                onTap: () {},
              ),
              QuickAction(
                label: 'Activity',
                icon: Icons.receipt_long_rounded,
                svgAsset: AppIcons.viewList,
                onTap: () {},
              ),
            ],
          ),
          const _SectionTitle('Controls & badges'),
          GlassCard(
            sheen: true,
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton(
                  onPressed: () {},
                  child: const Text('Filled'),
                ),
                OutlinedButton(
                  onPressed: () {},
                  child: const Text('Outlined'),
                ),
                TextButton(
                  onPressed: () {},
                  child: const Text('Text'),
                ),
                FilterChip(
                  label: const Text('This cycle'),
                  selected: true,
                  onSelected: (_) {},
                ),
                const Chip(label: Text('Bills')),
                AppBadge(
                  label: 'Due soon',
                  tone: AppColors.warning,
                  fontSize: 11,
                ),
                const TrendBadge(
                  label: '2.8% less than last cycle',
                  positive: true,
                ),
              ],
            ),
          ),
          const _SectionTitle('Settings rows (expanded registry)'),
          GlassCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _SpecimenRow(
                  svgAsset: AppIcons.lockClosed,
                  color: AppColors.brand,
                  title: 'Privacy & security',
                  subtitle: 'Encrypted ledger on this device',
                ),
                Divider(
                  height: 1,
                  indent: 68,
                  endIndent: AppSpacing.lg,
                  color: AppColors.border(context).withValues(alpha: 0.72),
                ),
                _SpecimenRow(
                  svgAsset: AppIcons.user,
                  color: AppColors.azure,
                  title: 'Account',
                  subtitle: 'Asha · asha@example.com',
                ),
                Divider(
                  height: 1,
                  indent: 68,
                  endIndent: AppSpacing.lg,
                  color: AppColors.border(context).withValues(alpha: 0.72),
                ),
                _SpecimenRow(
                  svgAsset: AppIcons.notification,
                  color: AppColors.warning,
                  title: 'Notifications',
                  subtitle: 'Bill due reminders',
                ),
                Divider(
                  height: 1,
                  indent: 68,
                  endIndent: AppSpacing.lg,
                  color: AppColors.border(context).withValues(alpha: 0.72),
                ),
                _SpecimenRow(
                  svgAsset: AppIcons.envelope,
                  color: AppColors.cyan,
                  title: 'Email import',
                  subtitle: 'Gmail transaction alerts',
                ),
              ],
            ),
          ),
          const _SectionTitle('Effects & sheet'),
          GlassCard(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                title: Text(
                  'Reduce transparency',
                  style: AppText.bodyStrong(context),
                ),
                subtitle: Text(
                  'Solid surfaces instead of translucent glass',
                  style: AppText.bodySmall(context),
                ),
                value: reduced,
                onChanged: (_) {},
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton.icon(
            onPressed: () => showAppSheet<void>(
              context: context,
              builder: (_) => const _SheetSpecimen(),
            ),
            icon: const Icon(Icons.open_in_new_rounded),
            label: const Text('Open sheet specimen'),
          ),
        ],
      ),
      bottomNavigationBar: FloatingNavBar(
        items: _navItems,
        currentIndex: 0,
        onTap: (_) {},
      ),
    );
  }
}

// ── Tests ─────────────────────────────────────────────────────────────────────

void main() {
  setUpAll(() async {
    await _loadFonts();
  });

  tearDown(() {
    AppColors.applyPalette(AppPalette.defaultPalette);
  });

  testWidgets('preview specimen pumps in light/dark/reduced', (tester) async {
    final program = await _tryLoadProgram(tester);
    for (final (dark, reduced) in [
      (false, false),
      (true, false),
      (true, true),
    ]) {
      await _pumpPreview(
        tester,
        dark: dark,
        reduced: reduced,
        program: program,
      );
      expect(
        tester.takeException(),
        isNull,
        reason: 'dark=$dark reduced=$reduced threw',
      );
      expect(
        find.textContaining('Lens card'),
        findsOneWidget,
        reason: 'lens specimen missing (dark=$dark reduced=$reduced)',
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }
  });

  testWidgets(
    'capture UI-002 preview evidence',
    (tester) async {
      final program = await _tryLoadProgram(tester);

      var h = await _pumpPreview(
        tester,
        dark: false,
        reduced: false,
        program: program,
      );
      expect(tester.takeException(), isNull, reason: 'light threw');
      await _savePng(tester, h, 'preview-light');

      // Modal sheet state (button sits below the fold in the specimen list).
      await tester.scrollUntilVisible(
        find.text('Open sheet specimen'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await _settle(tester);
      await tester.tap(find.text('Open sheet specimen'));
      await _settle(tester);
      expect(tester.takeException(), isNull, reason: 'modal threw');
      await _savePng(tester, h, 'preview-light-modal');
      await tester.tap(find.text('Save'));
      await _settle(tester);

      await tester.pumpWidget(const SizedBox());
      h = await _pumpPreview(
        tester,
        dark: true,
        reduced: false,
        program: program,
      );
      expect(tester.takeException(), isNull, reason: 'dark threw');
      await _savePng(tester, h, 'preview-dark');

      await tester.pumpWidget(const SizedBox());
      h = await _pumpPreview(
        tester,
        dark: true,
        reduced: true,
        program: program,
      );
      expect(tester.takeException(), isNull, reason: 'reduced threw');
      await _savePng(tester, h, 'preview-dark-reduced');

      await tester.pumpWidget(const SizedBox());
      h = await _pumpPreview(
        tester,
        dark: false,
        reduced: false,
        program: program,
        textScale: 1.3,
      );
      expect(tester.takeException(), isNull, reason: 'text13 threw');
      await _savePng(tester, h, 'preview-light-text13');

      await tester.pumpWidget(const SizedBox());
      h = await _pumpPreview(
        tester,
        dark: false,
        reduced: false,
        program: program,
        logicalSize: const Size(320, 568),
      );
      expect(tester.takeException(), isNull, reason: 'small threw');
      await _savePng(tester, h, 'preview-light-small');

      final info = File('${_outDir().path}/shader-program.txt');
      info.writeAsStringSync(
        program == null
            ? 'FragmentProgram.fromAsset FAILED in this harness (fallback shown)\n'
            : 'FragmentProgram.fromAsset OK in this harness\n',
      );
    },
    skip: Platform.environment['UI002_CAPTURE'] != '1',
  );
}
