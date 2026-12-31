import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/transaction_provider.dart';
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
/// * Release-only by default so debug widget tests keep direct routing;
///   [forceShow] enables deterministic testing and evidence capture.
class AppLaunchGate extends StatefulWidget {
  final Widget child;
  final bool? forceShow;
  final Duration minimumDuration;

  const AppLaunchGate({
    super.key,
    required this.child,
    this.forceShow,
    this.minimumDuration = const Duration(milliseconds: 1650),
  });

  @override
  State<AppLaunchGate> createState() => _AppLaunchGateState();
}

class _AppLaunchGateState extends State<AppLaunchGate> {
  bool _started = false;
  bool _ready = false;

  bool get _enabled => widget.forceShow ?? kReleaseMode;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_enabled || _started) return;
    _started = true;
    unawaited(_hold());
  }

  Future<void> _hold() async {
    final started = DateTime.now();

    TransactionProvider? transactions;
    try {
      transactions = context.read<TransactionProvider>();
    } catch (_) {
      // Embedded previews may not publish TransactionProvider.
    }

    try {
      await transactions?.ready.timeout(const Duration(seconds: 8));
    } catch (_) {
      // A failed ledger still opens the app; Home surfaces the error state.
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

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 320),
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
  /// and animation tests. When null, plays the real 2.9 s choreography once.
  final double? fixedTimeMs;

  const SpendSenseLaunchScreen({super.key, this.fixedTimeMs});

  @override
  State<SpendSenseLaunchScreen> createState() => _SpendSenseLaunchScreenState();
}

class _SpendSenseLaunchScreenState extends State<SpendSenseLaunchScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: PocketBurstMark.totalDuration,
  );

  bool _played = false;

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
      _controller.stop();
      _controller.value = 1.0;
      _played = true;
    } else if (!_played) {
      _played = true;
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
                          _controller.value *
                              PocketBurstMark.totalDuration.inMilliseconds;
                      return Semantics(
                        label: 'SpendSense',
                        image: true,
                        excludeSemantics: true,
                        child: PocketBurstMark(
                          timeMs: ms,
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
