import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/transaction_provider.dart';
import '../providers/period_provider.dart';
import '../providers/planner_provider.dart';
import '../widgets/pocket_burst_mark.dart';

/// Branded pure-black launch gate using **Pocket Burst 5E** (UI-009).
///
/// * Starts local encrypted-ledger initialization concurrently with the
///   animation — never blocks on artificial extra waiting beyond
///   [minimumDuration].
/// * Plays strictly once per cold launch (`_completed`), never replaying on
///   resume, navigation, or palette rebuilds.
/// * Respects `MediaQuery.maybeDisableAnimationsOf(context)` by showing the
///   settled resting mark immediately and handing off as soon as data is ready.
/// * Enabled on real launches. Standalone debug previews keep direct routing;
///   [forceShow] enables deterministic testing and evidence capture.
class AppLaunchGate extends StatefulWidget {
  final Widget child;
  final bool? forceShow;
  final Duration minimumDuration;
  final Future<void>? authReady;

  const AppLaunchGate({
    super.key,
    required this.child,
    this.forceShow,
    this.authReady,
    this.minimumDuration = Duration.zero,
  });

  @override
  State<AppLaunchGate> createState() => _AppLaunchGateState();
}

class _AppLaunchGateState extends State<AppLaunchGate> {
  bool _started = false;
  bool _ready = false;
  bool _failed = false;

  bool get _enabled =>
      widget.forceShow ?? (widget.authReady != null || !kDebugMode);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_enabled || _started) return;
    _started = true;
    unawaited(_hold());
  }

  Future<void> _hold() async {
    final started = DateTime.now();

    final transactions = context.read<TransactionProvider?>();
    final period = context.read<PeriodProvider?>();
    final planner = context.read<PlannerProvider?>();
    try {
      await Future.wait<void>([
        if (widget.authReady case final ready?) ready,
        if (transactions != null) transactions.ready,
        if (period != null) period.ready,
        if (planner != null) planner.ready,
      ]);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
      return;
    }

    final reduced =
        mounted && MediaQuery.maybeDisableAnimationsOf(context) == true;
    final floor = reduced ? Duration.zero : widget.minimumDuration;
    final elapsed = DateTime.now().difference(started);
    final remaining = floor - elapsed;
    if (remaining > Duration.zero) await Future<void>.delayed(remaining);

    if (mounted) setState(() => _ready = true);
  }

  @override
  Widget build(BuildContext context) {
    if (!_enabled) return widget.child;

    if (_failed) {
      return Scaffold(
          body: Center(
              child: TextButton(
                  onPressed: () {
                    setState(() => _failed = false);
                    context.read<PeriodProvider?>()?.init();
                    unawaited(_hold());
                  },
                  child: const Text('Unable to load saved settings. Retry'))));
    }
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 240),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: _ready
          ? KeyedSubtree(key: const ValueKey('app'), child: widget.child)
          : const SpendSenseLaunchScreen(key: ValueKey('launch')),
    );
  }
}

/// Pure-black edge-to-edge Pocket Burst 5E launch screen.
///
/// Always renders on `#000000` regardless of the selected application palette
/// so the hand-off from the native Android splash has zero white or tinted
/// flash, no ring, and no icon container.
class SpendSenseLaunchScreen extends StatefulWidget {
  /// Optional pinned timestamp in milliseconds for deterministic frame capture
  /// and animation tests. When null, plays the entrance once and loops only coins.
  final double? fixedTimeMs;

  const SpendSenseLaunchScreen({super.key, this.fixedTimeMs});

  @override
  State<SpendSenseLaunchScreen> createState() => _SpendSenseLaunchScreenState();
}

class _SpendSenseLaunchScreenState extends State<SpendSenseLaunchScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1720),
  );

  bool _played = false;
  bool _loop = false;
  void _repeat(AnimationStatus status) {
    if (status != AnimationStatus.completed ||
        _loop ||
        widget.fixedTimeMs != null) {
      return;
    }
    _loop = true;
    _controller.repeat(period: const Duration(milliseconds: 1440));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.fixedTimeMs != null) {
      _controller.value =
          (widget.fixedTimeMs! / PocketBurstMark.totalDuration.inMilliseconds)
              .clamp(0.0, 1.0);
      return;
    }
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) == true;
    if (reduced) {
      _controller.removeStatusListener(_repeat);
      _loop = false;
      _controller.stop();
      _controller.value = 1.0;
      _played = true;
    } else if (!_played) {
      _played = true;
      _controller.addStatusListener(_repeat);
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(covariant SpendSenseLaunchScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.fixedTimeMs != null &&
        widget.fixedTimeMs != oldWidget.fixedTimeMs) {
      _controller.value =
          (widget.fixedTimeMs! / PocketBurstMark.totalDuration.inMilliseconds)
              .clamp(0.0, 1.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: PocketBurstPalette.background,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: PocketBurstPalette.background,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: PocketBurstPalette.background,
        body: SizedBox.expand(
          child: ColoredBox(
            color: PocketBurstPalette.background,
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Scale proportionally from the 360 × 780 logical design canvas.
                final scale = (constraints.maxWidth / 360.0).clamp(0.72, 1.35);
                return Center(
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, _) {
                      final ms = widget.fixedTimeMs ??
                          (_loop ? 1720.0 : _controller.value * 1720.0);
                      return Semantics(
                        label: 'SpendSense',
                        image: true,
                        excludeSemantics: true,
                        child: PocketBurstMark(
                          timeMs: ms,
                          coinPhase: _loop && widget.fixedTimeMs == null
                              ? _controller.value
                              : 0,
                          showWordmark: true,
                          designScale: scale,
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
