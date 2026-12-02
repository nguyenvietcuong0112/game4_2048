import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../services/player_progress_service.dart';
import 'mechanic_unlock_dialog.dart';
import 'unity_ui_kit.dart';

/// Fullscreen celebratory Chest reward overlay displayed when a Chest milestone completes:
/// - Dimmed fullscreen backdrop with colorful falling confetti
/// - Arched golden `"Congratulation!"` header at top-center
/// - Centered floating Chest reward items (Coins, Boosters, Infinity Hearts) with soft
///   sunburst rays and 4-point white sparkles (1..3 single row or 4+ balanced 2-row grid)
/// - Single centered `"Claim"` button (no Claim x2)
class FlowerBloomCongratsPopup extends StatefulWidget {
  final VaseMilestoneConfig config;
  final bool isBusy;
  final VoidCallback onClaim;

  const FlowerBloomCongratsPopup({
    super.key,
    required this.config,
    this.isBusy = false,
    required this.onClaim,
  });

  static String flowerPrefix(FlowerType type) => switch (type) {
        FlowerType.tulipPink => 'tulip',
        FlowerType.trioDaisy => 'daisy',
        FlowerType.sunflower => 'sunflower',
        FlowerType.scarletPoppy => 'poppy',
        FlowerType.crystalLotus => 'lotus',
      };

  static String flowerStage3Asset(FlowerType type) =>
      'assets/images/flowers/${flowerPrefix(type)}_stage_3.webp';

  static String flowerPetalAsset(FlowerType type) =>
      'assets/images/flowers/petal_${flowerPrefix(type)}.webp';

  @override
  State<FlowerBloomCongratsPopup> createState() =>
      _FlowerBloomCongratsPopupState();
}

class _FlowerBloomCongratsPopupState extends State<FlowerBloomCongratsPopup>
    with TickerProviderStateMixin {
  late final AnimationController _entranceCtrl;
  late final AnimationController _ambientCtrl;
  bool _confettiFinished = false;

  @override
  void initState() {
    super.initState();
    _entranceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    )..forward();
    _ambientCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4200),
    )
      ..addStatusListener(_handleConfettiStatus)
      ..forward();
  }

  void _handleConfettiStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted && !_confettiFinished) {
      setState(() => _confettiFinished = true);
    }
  }

  @override
  void reassemble() {
    super.reassemble();
    // Kill any leftover repeating simulation from prior hot-reload sessions.
    _ambientCtrl.stop();
    _ambientCtrl.duration = const Duration(milliseconds: 4200);
    _confettiFinished = false;
    _ambientCtrl.forward(from: 0.0);
  }

  @override
  void dispose() {
    _ambientCtrl.removeStatusListener(_handleConfettiStatus);
    _entranceCtrl.dispose();
    _ambientCtrl.dispose();
    super.dispose();
  }

  List<Widget> _buildFloatingRewardItems(
    BuildContext context,
    VaseMilestoneConfig cfg,
  ) {
    final items = <Widget>[];
    final boosters = cfg.rewardBoosters;
    final totalSlots = (cfg.rewardCoins > 0 ? 1 : 0) +
        boosters.length +
        (cfg.rewardInfinityMinutes > 0 ? 1 : 0);
    final boxSize = ux(
      context,
      switch (totalSlots) {
        <= 1 => 370,
        2 => 336,
        3 => 282,
        4 => 268,
        _ => 242,
      },
    );
    final iconScale = switch (totalSlots) {
      <= 1 => 1.28,
      2 => 1.15,
      3 => 0.96,
      4 => 0.92,
      _ => 0.84,
    };

    if (cfg.rewardCoins > 0) {
      items.add(
        _FloatingCongratsRewardItem(
          key: const ValueKey('congrats_reward_coin'),
          boxSize: boxSize,
          ambient: _ambientCtrl,
          phaseOffset: 0.0,
          icon: Image.asset(
            'assets/images/Reward_Coin.png',
            width: ux(context, 224 * iconScale),
            height: ux(context, 168 * iconScale),
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
          ),
          amountText: '+${cfg.rewardCoins}',
          material: UnityTextMaterial.winCoinAmount,
          unityFontSize: 60 * iconScale,
        ),
      );
    }

    for (int i = 0; i < boosters.length; i++) {
      final booster = boosters[i];
      items.add(
        _FloatingCongratsRewardItem(
          key: ValueKey('congrats_reward_booster_${booster.type.analyticsName}'),
          boxSize: boxSize,
          ambient: _ambientCtrl,
          phaseOffset: 0.23 * (i + 1),
          icon: BoosterIconWidget(
            type: booster.type,
            size: ux(context, 186 * iconScale),
          ),
          amountText: 'x${booster.count}',
          material: UnityTextMaterial.tutorialText,
          unityFontSize: 54 * iconScale,
        ),
      );
    }

    if (cfg.rewardInfinityMinutes > 0) {
      items.add(
        _FloatingCongratsRewardItem(
          key: const ValueKey('congrats_reward_heart'),
          boxSize: boxSize,
          ambient: _ambientCtrl,
          phaseOffset: 0.47,
          icon: Image.asset(
            'assets/images/Shop/Icon_Life_infinity.png',
            width: ux(context, 198 * iconScale),
            height: ux(context, 162 * iconScale),
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
          ),
          amountText: '${cfg.rewardInfinityMinutes}m',
          material: UnityTextMaterial.tutorialText,
          unityFontSize: 54 * iconScale,
        ),
      );
    }

    return items;
  }

  Widget _buildRewardRow(List<Widget> rowItems, double hGap) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < rowItems.length; i++) ...[
          if (i > 0) SizedBox(width: hGap),
          rowItems[i],
        ],
      ],
    );
  }

  Widget _buildRewardsGrid(BuildContext context, List<Widget> items) {
    if (items.isEmpty) return const SizedBox.shrink();
    if (items.length <= 3) {
      final gap = ux(context, items.length == 2 ? 44 : 22);
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: KeyedSubtree(
          key: const ValueKey('congrats_chest_rewards_row'),
          child: _buildRewardRow(items, gap),
        ),
      );
    }

    // 4+ items (e.g. Lv 180+ multi-reward Chests): balanced 2-row centered layout (2+2, 3+2, 3+3)
    final splitIdx = (items.length + 1) ~/ 2;
    final topRow = items.sublist(0, splitIdx);
    final bottomRow = items.sublist(splitIdx);
    final hGap = ux(context, items.length == 4 ? 48 : 24);
    final vGap = ux(context, 14);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        key: const ValueKey('congrats_chest_rewards_row'),
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildRewardRow(topRow, hGap),
          SizedBox(height: vGap),
          _buildRewardRow(bottomRow, hGap),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cfg = widget.config;
    final rewardItems = _buildFloatingRewardItems(context, cfg);

    return AnimatedBuilder(
      animation: _entranceCtrl,
      builder: (context, contentChild) {
        final raw = _entranceCtrl.value.clamp(0.0, 1.0);
        final scrimAlpha = 0.86 * Curves.easeOut.transform(raw);
        final pop = Curves.easeOutBack.transform(raw);

        return Stack(
          fit: StackFit.expand,
          children: [
            // 1. Fullscreen dark translucent backdrop absorbing background taps
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {},
              child: ColoredBox(
                color: Color.fromRGBO(6, 5, 18, scrimAlpha),
              ),
            ),

            // 2. Dense 3D tumbling confetti (one-shot shower, unmounted automatically once finished)
            if (!_confettiFinished)
              IgnorePointer(
                key: const ValueKey('congrats_confetti_fx'),
                child: Opacity(
                  opacity: raw,
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _CongratsConfettiPainter(
                        progress: _ambientCtrl,
                        scale1080: uxScale(context),
                      ),
                    ),
                  ),
                ),
              ),

            // 3. Fullscreen foreground showcase: Arched Header + Bloomed Vase -> Larger Rewards -> Single Claim CTA
            SafeArea(
              child: Opacity(
                opacity: raw,
                child: Transform.scale(
                  scale: (0.88 + 0.12 * pop).clamp(0.6, 1.12),
                  child: contentChild,
                ),
              ),
            ),
          ],
        );
      },
      child: Padding(
        key: const ValueKey('flower_bloom_congrats_popup'),
        padding: EdgeInsets.fromLTRB(
          ux(context, 36),
          ux(context, 36),
          ux(context, 36),
          ux(context, 28),
        ),
        child: Builder(
          builder: (context) {
            final hasMultiRowRewards = rewardItems.length >= 4;
            return Column(
              children: [
                Spacer(flex: hasMultiRowRewards ? 1 : 2),

                // Arched golden cartoon `"Congratulation!"` header
                const _ArchedCongratulationTitle(
                  key: ValueKey<String>('Congratulations!'),
                ),

                // Centered floating Chest rewards with soft glowing sunburst & white sparkles
                Expanded(
                  flex: 5,
                  child: Center(
                    child: _buildRewardsGrid(context, rewardItems),
                  ),
                ),

                SizedBox(height: ux(context, 14)),

                // Single standard Unity green gold-rimmed `"Claim"` CTA (matches rest of game)
                UnityCtaButton(
                  key: const ValueKey('bloom_congrats_claim_btn'),
                  label: 'Claim',
                  unityWidth: 499,
                  unityHeight: 221,
                  unityFontSize: 68,
                  onTap: widget.isBusy ? null : widget.onClaim,
                ),

                Spacer(flex: hasMultiRowRewards ? 1 : 2),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Arched golden cartoon header text (`"Congratulation!"`) matching the reference layout.
class _ArchedCongratulationTitle extends StatelessWidget {
  const _ArchedCongratulationTitle({super.key});

  static const String _text = 'Congratulation!';

  @override
  Widget build(BuildContext context) {
    final chars = _text.split('');
    final mid = (chars.length - 1) * 0.5;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: ux(context, 12)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            for (int i = 0; i < chars.length; i++)
              Builder(
                builder: (context) {
                  final u = (i - mid) / math.max(1.0, mid); // -1.0 .. +1.0
                  final archDropY = ux(context, 30.0 * u * u);
                  final rotRad = u * 0.14;
                  return Transform.translate(
                    offset: Offset(0, archDropY),
                    child: Transform.rotate(
                      angle: rotRad,
                      child: UnitySdfText(
                        chars[i],
                        unityFontSize: 94,
                        material: UnityTextMaterial.ctaYellow,
                        singleTextNode: true,
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// Floating Chest reward item with soft radial sunburst rays & white 4-point sparkles behind it.
class _FloatingCongratsRewardItem extends StatelessWidget {
  final double boxSize;
  final AnimationController ambient;
  final double phaseOffset;
  final Widget icon;
  final String amountText;
  final UnityTextMaterial material;
  final double unityFontSize;

  const _FloatingCongratsRewardItem({
    super.key,
    required this.boxSize,
    required this.ambient,
    required this.phaseOffset,
    required this.icon,
    required this.amountText,
    required this.material,
    required this.unityFontSize,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: boxSize,
      height: boxSize,
      child: AnimatedBuilder(
        animation: ambient,
        builder: (context, iconChild) {
          final t = ambient.value.clamp(0.0, 1.0);
          final angle = (t * 2.0 + phaseOffset) * math.pi * 2.0;
          final settle = 1.0 - Curves.easeInOut.transform(t);
          final bobY = ux(context, 5.0 * math.sin(angle) * settle);
          final twinkle =
              (0.70 + 0.30 * math.sin(angle * 1.25) * settle).clamp(0.45, 1.0);
          final rotRad = Curves.easeOutCubic.transform(t) * 0.42;
          return Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              // 1. Soft glowing radial light + light rays directly behind the item
              IgnorePointer(
                child: SizedBox(
                  width: boxSize * 1.15,
                  height: boxSize * 1.15,
                  child: CustomPaint(
                    painter: _RewardSunburstPainter(
                      rotationRad: rotRad,
                      sparkleTwinkle: twinkle,
                    ),
                  ),
                ),
              ),
              // 2. Reward icon + crisp quantity badge floating in center
              Transform.translate(
                offset: Offset(0, bobY),
                child: iconChild,
              ),
            ],
          );
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            SizedBox(height: ux(context, 6)),
            UnitySdfText(
              amountText,
              unityFontSize: unityFontSize,
              material: material,
              singleTextNode: true,
            ),
          ],
        ),
      ),
    );
  }
}

/// Soft white-amber sunburst aura & 4-point stars behind each floating reward item.
class _RewardSunburstPainter extends CustomPainter {
  final double rotationRad;
  final double sparkleTwinkle;

  const _RewardSunburstPainter({
    required this.rotationRad,
    required this.sparkleTwinkle,
  });

  static final Path _unitRaysPath = _buildUnitRaysPath();
  static final Path _unitStarPath = _buildUnitStarPath();

  static Path _buildUnitRaysPath() {
    final p = Path();
    const count = 10;
    for (int i = 0; i < count; i++) {
      final a0 = (i / count) * math.pi * 2.0 - 0.14;
      final a1 = (i / count) * math.pi * 2.0 + 0.14;
      p
        ..moveTo(0, 0)
        ..lineTo(math.cos(a0), math.sin(a0))
        ..lineTo(math.cos(a1), math.sin(a1))
        ..close();
    }
    return p;
  }

  static Path _buildUnitStarPath() {
    return Path()
      ..moveTo(0.0, -1.0)
      ..quadraticBezierTo(0.24, -0.24, 1.0, 0.0)
      ..quadraticBezierTo(0.24, 0.24, 0.0, 1.0)
      ..quadraticBezierTo(-0.24, 0.24, -1.0, 0.0)
      ..quadraticBezierTo(-0.24, -0.24, 0.0, -1.0)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.48);
    final r = math.min(size.width, size.height) * 0.52;
    final paint = Paint();

    // Soft bright white-cream core glow fading seamlessly outward
    paint.shader = RadialGradient(
      colors: const [
        Color(0x88FFFFFF),
        Color(0x44FFF4CC),
        Color(0x00FFFFFF),
      ],
      stops: const [0.0, 0.42, 1.0],
    ).createShader(Rect.fromCircle(center: center, radius: r));
    canvas.drawCircle(center, r, paint);

    // Subtle rotating soft white rays
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotationRad);
    canvas.scale(r, r);
    paint.shader = RadialGradient(
      colors: const [
        Color(0x36FFFFFF),
        Color(0x00FFFFFF),
      ],
    ).createShader(Rect.fromCircle(center: Offset.zero, radius: 1.0));
    canvas.drawPath(_unitRaysPath, paint);
    canvas.restore();

    paint.shader = null;

    // 3 crisp white 4-point sparkles twinkling near the glow edge
    const sparks = <(double dx, double dy, double sz)>[
      (-0.62, -0.42, 0.115),
      (0.58, -0.52, 0.090),
      (0.54, 0.44, 0.125),
    ];
    for (int i = 0; i < sparks.length; i++) {
      final (dxF, dyF, szF) = sparks[i];
      final a = (i.isEven ? sparkleTwinkle : (1.2 - sparkleTwinkle * 0.5))
          .clamp(0.35, 1.0);
      final sr = r * szF * (0.85 + 0.15 * a);
      paint.color = Colors.white.withValues(alpha: a * 0.92);
      canvas.save();
      canvas.translate(center.dx + r * dxF, center.dy + r * dyF);
      canvas.scale(sr, sr);
      canvas.drawPath(_unitStarPath, paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _RewardSunburstPainter oldDelegate) =>
      oldDelegate.rotationRad != rotationRad ||
      oldDelegate.sparkleTwinkle != sparkleTwinkle;
}

class _CongratsConfettiSeed {
  final double xFrac;
  final double startYFrac;
  final double driftXFrac;
  final double fallDistFrac;
  final double delay;
  final double lifeSpan;
  final double sz1080;
  final double swayAmp1080;
  final double spinRate;
  final int colIdx;
  final int shapeKind;

  const _CongratsConfettiSeed({
    required this.xFrac,
    required this.startYFrac,
    required this.driftXFrac,
    required this.fallDistFrac,
    required this.delay,
    required this.lifeSpan,
    required this.sz1080,
    required this.swayAmp1080,
    required this.spinRate,
    required this.colIdx,
    required this.shapeKind,
  });
}

/// Lush one-shot 3D tumbling confetti shower (128 multi-shape pieces) that cascades down and fades out cleanly.
class _CongratsConfettiPainter extends CustomPainter {
  final Animation<double> progress;
  final double scale1080;

  static const _palette = <Color>[
    Color(0xFF00D4FF),
    Color(0xFF00F0C6),
    Color(0xFF6CE800),
    Color(0xFFFF2ED1),
    Color(0xFFF68EFF),
    Color(0xFFFF7B00),
    Color(0xFFFFE600),
    Color(0xFFFF4D97),
    Color(0xFF8B82FF),
    Color(0xFFFFFFFF),
  ];

  static final List<_CongratsConfettiSeed> _seeds = _buildSeeds();
  static final Paint _paint = Paint()..style = PaintingStyle.fill;

  static List<_CongratsConfettiSeed> _buildSeeds() {
    final rng = math.Random(772048);
    const total = 128;
    const bands = 16;
    return List<_CongratsConfettiSeed>.generate(total, (i) {
      final band = (i % bands) / bands;
      final xFrac = 0.03 + band * 0.94 + (rng.nextDouble() - 0.5) * 0.05;
      // Staggered top entry so the first wave fills the top immediately and trailing waves cascade behind.
      final wave = (i / total);
      final delay = wave * 0.30 + rng.nextDouble() * 0.025;
      final lifeSpan = 0.56 + rng.nextDouble() * 0.08;
      final startYFrac = -0.06 + rng.nextDouble() * 0.16;
      final fallDistFrac = 0.88 + rng.nextDouble() * 0.24;
      final driftXFrac = (rng.nextDouble() - 0.5) * 0.12;
      final sz1080 = 24.0 + rng.nextDouble() * 18.0;
      final swayAmp1080 = 20.0 + rng.nextDouble() * 24.0;
      final rawSpin = 9.0 + rng.nextDouble() * 7.0;
      final spinRate = i.isEven ? rawSpin : -rawSpin;
      final shapeRoll = i % 10;
      final shapeKind = shapeRoll < 5
          ? 0 // glossy oval disc (50%)
          : (shapeRoll < 8 ? 1 : 2); // streamer ribbon (30%) / foil diamond (20%)
      return _CongratsConfettiSeed(
        xFrac: xFrac,
        startYFrac: startYFrac,
        driftXFrac: driftXFrac,
        fallDistFrac: fallDistFrac,
        delay: delay,
        lifeSpan: lifeSpan,
        sz1080: sz1080,
        swayAmp1080: swayAmp1080,
        spinRate: spinRate,
        colIdx: (i * 3 + rng.nextInt(3)) % _palette.length,
        shapeKind: shapeKind,
      );
    });
  }

  const _CongratsConfettiPainter({
    required this.progress,
    required this.scale1080,
  }) : super(repaint: progress);

  double _u(double px1080) => px1080 * scale1080;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t <= 0.001 || t >= 0.999 || size.width <= 1 || size.height <= 1) return;

    final paint = _paint;
    for (final p in _seeds) {
      if (t <= p.delay) continue;
      final u = (t - p.delay) / p.lifeSpan;
      if (u <= 0.0 || u >= 1.0) continue;

      final fadeIn = (u / 0.08).clamp(0.0, 1.0);
      final fadeOut = u > 0.68
          ? Curves.easeInQuad.transform(((1.0 - u) / 0.32).clamp(0.0, 1.0))
          : 1.0;

      // 3D tumbling spin + subtle specular glint when catching light face-on
      final tumble = u * p.spinRate + p.colIdx * 0.45;
      final minorRatio = 0.20 + 0.80 * math.cos(tumble).abs();
      final glint = 0.86 + 0.14 * minorRatio;
      final alpha = (fadeIn * fadeOut * glint * 0.94).clamp(0.0, 1.0);
      if (alpha <= 0.015) continue;

      final sway = math.sin(u * math.pi * 3.4 + p.spinRate) *
          _u(p.swayAmp1080) *
          (u * 2.2).clamp(0.0, 1.0);
      final x = size.width * (p.xFrac + p.driftXFrac * u) + sway;
      final y = size.height *
          (p.startYFrac + p.fallDistFrac * math.pow(u, 1.15).toDouble());
      final yaw = 0.40 * math.sin(u * math.pi * 2.6 + p.colIdx) + tumble * 0.18;

      paint.color = _palette[p.colIdx].withValues(alpha: alpha);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(yaw);
      if (p.shapeKind == 1) {
        final rw = _u(p.sz1080) * 1.36;
        final rh = _u(p.sz1080) * 0.42 * minorRatio;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: rw, height: rh),
            Radius.circular(_u(5)),
          ),
          paint,
        );
      } else if (p.shapeKind == 2) {
        final pw = _u(p.sz1080) * 0.84;
        final ph = pw * minorRatio;
        canvas.rotate(math.pi * 0.25);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: pw, height: ph),
            Radius.circular(_u(4)),
          ),
          paint,
        );
      } else {
        final ow = _u(p.sz1080);
        final oh = ow * 0.65 * minorRatio;
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: ow, height: oh),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _CongratsConfettiPainter oldDelegate) =>
      oldDelegate.scale1080 != scale1080;
}
