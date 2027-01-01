import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Approved SpendSense brand identity — **Pocket Burst 5E** (UI-009).
///
/// Faithfully reproduced in pure native Flutter from `SpendSense-5E-Burst-Final.mp4`
/// (360 × 780 logical design canvas, 2.9 s total duration, 60 fps). Zero video,
/// GIF, WebView, or third-party animation dependencies.
///
/// Layer order (back → front):
/// 1. Wallet rear lip (`#C75963`) & dark interior (`#7F3B55`)
/// 2. Emerging Mint (`#8CDDD3`) and Lavender (`#C5ADFF`) cards (clipped behind lip)
/// 3. Bursting golden ₹ coins (two `r=14` side coins, one `r=23` center coin)
///    with horizontal spin compression (`cos`) and readable `₹` glyphs
/// 4. Wallet front coral body (`#FFA18E`), lower shadow (`#DB626D`), cream
///    dashed stitching (`#FFE0B8`), right capsule clasp (`#9C4159`), and gold
///    clasp button (`#FFDF94`)
/// 5. Three staggered four-pointed golden sparkles (`#FFE69C`)
/// 6. Wordmark (`SpendSense`, bold white Inter) + tagline (`SMART MONEY PILOT`)
class PocketBurstPalette {
  PocketBurstPalette._();

  static const Color background = Color(0xFF000000);
  static const Color coralBody = Color(0xFFFFA18E);
  static const Color lowerShadow = Color(0xFFDB626D);
  static const Color rearWallet = Color(0xFFC75963);
  static const Color walletInterior = Color(0xFF7F3B55);
  static const Color stitching = Color(0xFFFFE0B8);
  static const Color clasp = Color(0xFF9C4159);
  static const Color claspButton = Color(0xFFFFDF94);

  static const Color mintCard = Color(0xFF8CDDD3);
  static const Color lavenderCard = Color(0xFFC5ADFF);
  static const Color cardDetail = Color(0xFFFFFFFF);

  static const Color coinEdge = Color(0xFFD98732);
  static const Color coinHighlight = Color(0xFFFFE8A5);
  static const Color coinInnerRing = Color(0xFFF4B447);
  static const Color coinFace = Color(0xFFFFDC7A);
  static const Color rupeeInk = Color(0xFF974F1C);

  static const Color sparkle = Color(0xFFFFE69C);
  static const Color wordmark = Color(0xFFFFFFFF);
  static const Color tagline = Color(0xFFA1A1AA);
}

/// Evaluates the Pocket Burst 5E choreography at [tMs] ∈ [0, 2900].
class PocketBurstMark extends StatelessWidget {
  /// Animation elapsed time in milliseconds (`0`..`2900`).
  final double timeMs;
  final double coinPhase;

  /// When true, renders `SpendSense` and `SMART MONEY PILOT` beneath the wallet.
  final bool showWordmark;

  /// Logical width scale relative to the 360dp reference canvas.
  final double designScale;

  /// Total choreography duration including resting hold.
  static const Duration totalDuration = Duration(milliseconds: 2900);

  /// Active motion finishes here; remaining time is resting hold.
  static const int activeMotionEndMs = 1640;

  const PocketBurstMark({
    super.key,
    required this.timeMs,
    this.coinPhase = 0,
    this.showWordmark = true,
    this.designScale = 1.0,
  });

  /// Static settled resting pose (used for icons, reduced motion, and tests).
  const PocketBurstMark.settled({
    super.key,
    this.showWordmark = true,
    this.designScale = 1.0,
  })  : timeMs = 2900,
        coinPhase = 0;

  @override
  Widget build(BuildContext context) {
    final t = timeMs.clamp(0.0, 2900.0);
    // Wordmark entrance: SpendSense 1190–1580ms, tagline 1340–1720ms (aligned
    // with approved MP4 where 1260ms shows SpendSense fading in softly).
    final nameP = _easeOutCubic(_seg(t, 1190, 1580));
    final tagP = _easeOutCubic(_seg(t, 1340, 1720));

    final markW = 200.0 * designScale;
    final markH = 168.0 * designScale;

    return RepaintBoundary(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: markW,
            height: markH,
            child: CustomPaint(
              size: Size(markW, markH),
              painter: PocketBurstPainter(timeMs: t, coinPhase: coinPhase),
            ),
          ),
          if (showWordmark) ...[
            SizedBox(height: 0 * designScale),
            Transform.translate(
              offset: Offset(0, (1.0 - nameP) * 10.0 * designScale),
              child: Opacity(
                opacity: nameP,
                child: Text(
                  'SpendSense',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 30.0 * designScale,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8 * designScale,
                    height: 1.08,
                    color: PocketBurstPalette.wordmark,
                  ),
                ),
              ),
            ),
            SizedBox(height: 7.0 * designScale),
            Transform.translate(
              offset: Offset(0, (1.0 - tagP) * 6.0 * designScale),
              child: Opacity(
                opacity: tagP,
                child: Text(
                  'SMART MONEY PILOT',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 9.8 * designScale,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 3.3 * designScale,
                    height: 1.2,
                    color: PocketBurstPalette.tagline,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Pure vector `CustomPainter` implementing the exact Pocket Burst 5E motion.
///
/// Internal coordinate space matches the 360×780 reference centered so the
/// wallet sits at local `(100, 114)` within a `200 × 168` box (wallet height
/// 56, centered vertically at `y=114`, so coins burst cleanly into `y=10..86`
/// without clipping).
class PocketBurstPainter extends CustomPainter {
  final double timeMs;
  final double coinPhase;

  const PocketBurstPainter({required this.timeMs, this.coinPhase = 0});

  static const double _walletW = 104.0;
  static const double _walletH = 54.0;
  static const double _walletR = 14.0;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width / 200.0, size.height / 168.0);
    canvas.save();
    canvas.scale(s, s);
    // Reference wallet center is at (100, 130) inside 200×168 design box.
    const cx = 100.0;
    const cy = 130.0;
    final t = timeMs.clamp(0.0, 2900.0);

    // Stage 1: Wallet materialization (0–440ms) — starts gently so 200ms sits
    // around ~0.55x scale before subtle elastic overshoot into rest.
    final matP = _seg(t, 60, 460);
    final matScale =
        matP <= 0 ? 0.0 : _easeOutBack(matP * matP, overshoot: 1.25);

    // Stage 4: Impact squash/expand when returning coins hit (1210–1450ms)
    double impactSx = 1.0;
    double impactSy = 1.0;
    if (t >= 1200 && t <= 1480) {
      final ip = _seg(t, 1200, 1480);
      final wave = math.sin(ip * math.pi);
      impactSx = 1.0 + 0.062 * wave;
      impactSy = 1.0 - 0.056 * wave;
    }

    final wScaleX = matScale * impactSx;
    final wScaleY = matScale * impactSy;
    if (matScale <= 0.002) {
      canvas.restore();
      return;
    }

    canvas.save();
    canvas.translate(cx, cy);
    canvas.scale(wScaleX, wScaleY);

    final wl = -_walletW / 2;
    final wt = -_walletH / 2;
    final wr = _walletW / 2;
    final wb = _walletH / 2;

    // 1. Rear wallet lip & dark interior pocket
    final rearRect = RRect.fromRectAndCorners(
      Rect.fromLTRB(wl + 1, wt - 2.5, wr - 1, wb),
      topLeft: const Radius.circular(_walletR + 1),
      topRight: const Radius.circular(_walletR + 1),
      bottomLeft: const Radius.circular(_walletR),
      bottomRight: const Radius.circular(_walletR),
    );
    canvas.drawRRect(
      rearRect,
      Paint()..color = PocketBurstPalette.rearWallet,
    );
    final interiorRect = RRect.fromRectAndCorners(
      Rect.fromLTRB(wl + 4, wt - 0.5, wr - 4, wt + 18),
      topLeft: const Radius.circular(11),
      topRight: const Radius.circular(11),
    );
    canvas.drawRRect(
      interiorRect,
      Paint()..color = PocketBurstPalette.walletInterior,
    );

    // Clip pocket contents strictly so emerging cards and coins vanish cleanly
    // behind the front coral lip of the wallet (no floating below wallet lip).
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(-110, -140, 110, wt + 8));

    // 2. Stage 2 — Emerging cards (360–820ms, slightly staggered)
    _paintCard(
      canvas,
      t: t,
      startMs: 360,
      peakMs: 560,
      settleMs: 820,
      peakLift: 34.0,
      settleLift: 17.5,
      baseAngle: -0.22,
      settleAngle: -0.17,
      offsetX: -12.0,
      color: PocketBurstPalette.mintCard,
      showDetailStripe: false,
    );
    _paintCard(
      canvas,
      t: t,
      startMs: 420,
      peakMs: 620,
      settleMs: 860,
      peakLift: 32.0,
      settleLift: 16.5,
      baseAngle: 0.14,
      settleAngle: 0.10,
      offsetX: 9.0,
      color: PocketBurstPalette.lavenderCard,
      showDetailStripe: true,
    );

    // 3. Stage 3 — Coin burst (540–1240ms) with ~4 half-turns horizontal spin
    // Side small coins first, large central coin on top.
    _paintCoin(
      canvas,
      t: t,
      startMs: 575,
      peakMs: 930,
      landMs: 1245,
      radius: 14.0,
      restX: -24.5,
      peakX: -32.0,
      restY: wt + 3.5,
      peakY: wt - 32.0,
      spinHalfTurns: 4,
      phaseOffset: 0.15,
    );
    _paintCoin(
      canvas,
      t: t,
      startMs: 600,
      peakMs: 950,
      landMs: 1255,
      radius: 14.0,
      restX: 24.5,
      peakX: 33.5,
      restY: wt + 3.5,
      peakY: wt - 30.0,
      spinHalfTurns: 4,
      phaseOffset: -0.15,
    );
    _paintCoin(
      canvas,
      t: t,
      startMs: 560,
      peakMs: 990,
      landMs: 1245,
      radius: 23.0,
      restX: 0.0,
      peakX: 0.0,
      restY: wt - 4.0,
      peakY: wt - 70.0,
      spinHalfTurns: 4,
      phaseOffset: 0.0,
    );

    canvas.restore(); // end pocket clip

    // 4. Front wallet coral body + lower shadow lip
    final bodyRRect = RRect.fromRectAndCorners(
      Rect.fromLTRB(wl, wt, wr, wb),
      topLeft: const Radius.circular(_walletR * 0.65),
      topRight: const Radius.circular(_walletR * 0.65),
      bottomLeft: const Radius.circular(_walletR),
      bottomRight: const Radius.circular(_walletR),
    );
    canvas.save();
    canvas.clipRRect(bodyRRect);
    canvas.drawRect(
      Rect.fromLTRB(wl, wt, wr, wb),
      Paint()..color = PocketBurstPalette.coralBody,
    );
    // Lower darker lip band matching `#DB626D`
    canvas.drawRect(
      Rect.fromLTRB(wl, wb - 5.5, wr, wb + 1),
      Paint()..color = PocketBurstPalette.lowerShadow,
    );
    canvas.restore();

    // Dashed cream stitching along top and bottom seams
    final stitchPaint = Paint()
      ..color = PocketBurstPalette.stitching
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    _drawDashedLine(canvas, Offset(wl + 9, wt + 6.2), Offset(wr - 9, wt + 6.2),
        stitchPaint, 4.0, 3.8);
    _drawDashedLine(canvas, Offset(wl + 9, wb - 9.2), Offset(wr - 9, wb - 9.2),
        stitchPaint, 4.0, 3.8);

    // Right-side horizontal capsule clasp + golden button
    final claspRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(wr - 30.0, -12.5, 34.0, 25.0),
      const Radius.circular(12.5),
    );
    canvas.drawRRect(
      claspRect,
      Paint()..color = PocketBurstPalette.clasp,
    );
    canvas.drawCircle(
      Offset(wr - 18.0, 0),
      5.2,
      Paint()..color = PocketBurstPalette.claspButton,
    );

    canvas.restore(); // end wallet transform

    // 5. Stage 5 — Three staggered golden four-pointed sparkles (910–1420ms)
    _paintSparkle(
      canvas,
      center: const Offset(cx - 65.0, cy - 36.0),
      maxRadius: 9.0,
      progress: _seg(t, 920, 1280),
    );
    _paintSparkle(
      canvas,
      center: const Offset(cx + 58.0, cy - 52.0),
      maxRadius: 8.4,
      progress: _seg(t, 1020, 1380),
    );
    _paintSparkle(
      canvas,
      center: const Offset(cx + 71.0, cy - 41.0),
      maxRadius: 4.4,
      progress: _seg(t, 1140, 1480),
    );

    canvas.restore();
  }

  void _paintCard(
    Canvas canvas, {
    required double t,
    required double startMs,
    required double peakMs,
    required double settleMs,
    required double peakLift,
    required double settleLift,
    required double baseAngle,
    required double settleAngle,
    required double offsetX,
    required Color color,
    required bool showDetailStripe,
  }) {
    if (t < startMs) return;
    double lift;
    double angle;
    if (t <= peakMs) {
      final p = _easeOutCubic(_seg(t, startMs, peakMs));
      lift = p * peakLift;
      angle = p * baseAngle;
    } else {
      final p = _easeInOutCubic(_seg(t, peakMs, settleMs));
      lift = _lerp(peakLift, settleLift, p);
      angle = _lerp(baseAngle, settleAngle, p);
    }

    const cardW = 72.0;
    const cardH = 44.0;
    canvas.save();
    canvas.translate(offsetX, -_walletH / 2 + 22.0 - lift);
    canvas.rotate(angle);
    final rrect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: cardW, height: cardH),
      const Radius.circular(6.5),
    );
    canvas.drawRRect(rrect, Paint()..color = color);
    if (showDetailStripe) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-cardW / 2 + 9, -cardH / 2 + 8, 16, 4.2),
          const Radius.circular(2.1),
        ),
        Paint()..color = PocketBurstPalette.cardDetail,
      );
    }
    canvas.restore();
  }

  void _paintCoin(
    Canvas canvas, {
    required double t,
    required double startMs,
    required double peakMs,
    required double landMs,
    required double radius,
    required double restX,
    required double peakX,
    required double restY,
    required double peakY,
    required int spinHalfTurns,
    required double phaseOffset,
  }) {
    if (t < startMs) return;
    const launchY = 4.0;
    double x;
    double y;
    double spinAngle;

    if (t <= peakMs) {
      final p = _seg(t, startMs, peakMs);
      final easeY = 1.0 - math.pow(1.0 - p, 2.3).toDouble();
      final easeX = _easeOutCubic(p);
      x = _lerp(restX * 0.25, peakX, easeX);
      y = _lerp(launchY, peakY, easeY);
      spinAngle = (p * spinHalfTurns * 0.65 + phaseOffset) * math.pi;
    } else if (t <= landMs) {
      final p = _seg(t, peakMs, landMs);
      final easeY = math.pow(p, 1.9).toDouble();
      final easeX = _easeInOutCubic(p);
      x = _lerp(peakX, restX, easeX);
      y = _lerp(peakY, restY, easeY);
      spinAngle =
          (spinHalfTurns * 0.65 + p * spinHalfTurns * 0.35 + phaseOffset) *
              math.pi;
    } else {
      x = restX;
      // Stationary at both loop boundaries, with staggered takeoff.
      final progress = ((coinPhase -
                  (restX < 0
                      ? 0.0
                      : restX > 0
                          ? 0.32
                          : 0.16)) /
              0.56)
          .clamp(0.0, 1.0);
      final lift = math.sin(math.pi * progress);
      y = restY - lift * lift * (restX == 0 ? 8 : 6);
      // Settle cleanly face-forward (0 rad) so ₹ is razor sharp at rest.
      spinAngle = 0.0;
    }

    // Perspective-like horizontal compression for coin rotation
    final cosVal = math.cos(spinAngle);
    final sx = (t > landMs) ? 1.0 : cosVal.abs().clamp(0.14, 1.0);
    // Subtle slight tilt during flight
    final inFlight = t <= landMs ? (1.0 - _seg(t, peakMs, landMs)) : 0.0;

    canvas.save();
    canvas.translate(x, y);
    if (inFlight > 0 && restX != 0) {
      canvas.rotate(restX.sign * 0.08 * inFlight);
    }

    // Extruded coin edge visible as coin turns
    if (sx < 0.92 && t <= landMs) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cosVal >= 0 ? -1.4 : 1.4, 0),
          width: (radius * 2) * sx + 3.0,
          height: radius * 2,
        ),
        Paint()..color = PocketBurstPalette.coinEdge,
      );
    }

    canvas.scale(sx, 1.0);
    // Outer edge ring
    canvas.drawCircle(
      Offset.zero,
      radius,
      Paint()..color = PocketBurstPalette.coinEdge,
    );
    // Inner gold ring
    canvas.drawCircle(
      Offset.zero,
      radius * 0.87,
      Paint()..color = PocketBurstPalette.coinInnerRing,
    );
    // Bright gold face
    canvas.drawCircle(
      Offset.zero,
      radius * 0.78,
      Paint()..color = PocketBurstPalette.coinFace,
    );
    // Upper-left crescent specular highlight
    canvas.drawArc(
      Rect.fromCircle(center: Offset.zero, radius: radius * 0.86),
      math.pi * 1.05,
      math.pi * 0.52,
      false,
      Paint()
        ..color = PocketBurstPalette.coinHighlight
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * 0.14
        ..strokeCap = StrokeCap.round,
    );

    // Crisp Indian Rupee glyph `₹`
    if (sx > 0.24) {
      final tp = TextPainter(
        text: TextSpan(
          text: '₹',
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: radius * 1.18,
            fontWeight: FontWeight.w800,
            color: PocketBurstPalette.rupeeInk,
            height: 1.0,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2 + radius * 0.04));
    }

    canvas.restore();
  }

  void _paintSparkle(
    Canvas canvas, {
    required Offset center,
    required double maxRadius,
    required double progress,
  }) {
    if (progress <= 0) return;
    final scale = _easeOutBack(progress, overshoot: 1.8);
    final r = maxRadius * scale;
    final inner = r * 0.28;
    final path = Path()
      ..moveTo(center.dx, center.dy - r)
      ..quadraticBezierTo(
          center.dx + inner, center.dy - inner, center.dx + r, center.dy)
      ..quadraticBezierTo(
          center.dx + inner, center.dy + inner, center.dx, center.dy + r)
      ..quadraticBezierTo(
          center.dx - inner, center.dy + inner, center.dx - r, center.dy)
      ..quadraticBezierTo(
          center.dx - inner, center.dy - inner, center.dx, center.dy - r)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color =
            PocketBurstPalette.sparkle.withValues(alpha: progress.clamp(0, 1)),
    );
  }

  void _drawDashedLine(
    Canvas canvas,
    Offset start,
    Offset end,
    Paint paint,
    double dash,
    double gap,
  ) {
    final len = end.dx - start.dx;
    var x = start.dx;
    while (x < start.dx + len) {
      final ex = math.min(x + dash, start.dx + len);
      canvas.drawLine(Offset(x, start.dy), Offset(ex, start.dy), paint);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant PocketBurstPainter oldDelegate) =>
      oldDelegate.timeMs != timeMs || oldDelegate.coinPhase != coinPhase;
}

double _seg(double t, double a, double b) =>
    ((t - a) / (b - a)).clamp(0.0, 1.0);

double _lerp(double a, double b, double t) => a + (b - a) * t;

double _easeOutCubic(double t) => 1.0 - math.pow(1.0 - t, 3).toDouble();

double _easeInOutCubic(double t) => t < 0.5
    ? 4.0 * t * t * t
    : 1.0 - math.pow(-2.0 * t + 2.0, 3).toDouble() / 2.0;

double _easeOutBack(double t, {double overshoot = 1.70158}) {
  final c3 = overshoot + 1.0;
  return 1.0 +
      c3 * math.pow(t - 1.0, 3).toDouble() +
      overshoot * math.pow(t - 1.0, 2).toDouble();
}
