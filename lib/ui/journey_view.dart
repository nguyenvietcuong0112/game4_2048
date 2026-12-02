import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../services/analytics_service.dart';
import '../services/audio_haptics_service.dart';
import '../services/player_progress_service.dart';
import '../services/remote_config_service.dart';
import 'unity_ui_kit.dart';

/// Vertical bottom-to-top Journey & Background Gallery progression screen
/// matching Unity `JourneyScreenView` + `JourneyDatabase` flow.
class JourneyView extends StatefulWidget {
  final PlayerProgressService progress;
  final AudioHapticsService? audio;
  final int? pendingWinClaimLevel;
  final VoidCallback? onWinClaimShowcaseFinished;
  final double topClearance;
  final double bottomClearance;
  final double bannerClearance;

  const JourneyView({
    super.key,
    required this.progress,
    this.audio,
    this.pendingWinClaimLevel,
    this.onWinClaimShowcaseFinished,
    this.topClearance = 0,
    this.bottomClearance = 0,
    this.bannerClearance = 0,
  });

  @override
  State<JourneyView> createState() => _JourneyViewState();
}

class _JourneyViewState extends State<JourneyView>
    with TickerProviderStateMixin {
  final ScrollController _scrollCtrl = ScrollController();
  late final AnimationController _revealCtrl;
  late final AnimationController _burstCtrl;
  late final AnimationController _pulseCtrl;

  int? _activeWinClaimLevel;
  bool _winClaimVisualRevealed = false;
  int? _burstLevel;
  bool _didAutoScroll = false;

  @override
  void initState() {
    super.initState();
    unawaited(UnitySpriteRegistry.loadOne('Button_CTA.png'));
    unawaited(UnitySpriteRegistry.loadOne('Background_Popup.png'));
    unawaited(UnitySpriteRegistry.loadOne('Panel_Popup.png'));
    unawaited(UnitySpriteRegistry.loadOne('Frame_Popup_Title.png'));

    _revealCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    _burstCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _burstLevel = null);
          widget.onWinClaimShowcaseFinished?.call();
        }
      });
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _activeWinClaimLevel = widget.pendingWinClaimLevel;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _runInitialScrollOrWinReveal();
    });
  }

  @override
  void didUpdateWidget(covariant JourneyView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pendingWinClaimLevel != null &&
        widget.pendingWinClaimLevel != oldWidget.pendingWinClaimLevel) {
      _activeWinClaimLevel = widget.pendingWinClaimLevel;
      _winClaimVisualRevealed = false;
      _burstLevel = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _runInitialScrollOrWinReveal(forceWinSequence: true);
      });
    }
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _revealCtrl.dispose();
    _burstCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  int _findCurrentProcessingIndex(int completedLevel, {int? targetLevel}) {
    const items = JourneyMilestoneConfig.schedule;
    if (targetLevel != null) {
      final idx = items.indexWhere((m) => m.levelUnlock == targetLevel);
      if (idx >= 0) return idx;
    }
    int activeIdx = 0;
    for (int i = 0; i < items.length; i++) {
      final m = items[i];
      if (completedLevel >= m.levelUnlock) {
        activeIdx = i;
      }
    }
    return activeIdx;
  }

  double _computeTargetScrollOffset(int targetIdx) {
    if (!_scrollCtrl.hasClients) return 0.0;
    const items = JourneyMilestoneConfig.schedule;
    final clampedIdx = targetIdx.clamp(0, items.length - 1);
    double beforeH = 0.0;
    for (int i = 0; i < clampedIdx; i++) {
      beforeH += items[i].isBgMilestone
          ? ux(context, 650)
          : ux(context, 286);
    }
    final nodeH = items[clampedIdx].isBgMilestone
        ? ux(context, 650)
        : ux(context, 286);
    final viewportH = _scrollCtrl.position.viewportDimension;
    final maxScroll = _scrollCtrl.position.maxScrollExtent;
    final nodeCenter = beforeH + nodeH * 0.5;
    return (nodeCenter - viewportH * 0.45).clamp(0.0, maxScroll);
  }

  Future<void> _runInitialScrollOrWinReveal({bool forceWinSequence = false}) async {
    if (!mounted) return;
    widget.progress.markJourneyUnlockedSeen();
    if (!_scrollCtrl.hasClients) return;

    final winLv = _activeWinClaimLevel;
    final completedLevel =
        (widget.progress.highestLevel - 1).clamp(1, 99999).toInt();

    if (winLv != null && (!_didAutoScroll || forceWinSequence)) {
      _didAutoScroll = true;
      final targetIdx = _findCurrentProcessingIndex(
        completedLevel,
        targetLevel: winLv,
      );
      final targetOffset = _computeTargetScrollOffset(targetIdx);
      final preOffset = _computeTargetScrollOffset(math.max(0, targetIdx - 1));
      if ((_scrollCtrl.offset - preOffset).abs() > 24) {
        _scrollCtrl.jumpTo(preOffset);
      }

      _revealCtrl.value = 0.0;
      await Future.wait([
        _scrollCtrl.animateTo(
          targetOffset,
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
        ),
        _revealCtrl.forward(from: 0.0),
      ]);
      if (!mounted) return;
      _triggerClaimBurstForLevel(winLv);
      return;
    }

    if (!_didAutoScroll) {
      _didAutoScroll = true;
      final targetIdx = _findCurrentProcessingIndex(completedLevel);
      if (targetIdx > 0) {
        final targetOffset = _computeTargetScrollOffset(targetIdx);
        await _scrollCtrl.animateTo(
          targetOffset,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
        );
      }
    }
  }

  void _triggerClaimBurstForLevel(int levelUnlock) {
    final milestone = JourneyMilestoneConfig.schedule.firstWhere(
      (m) => m.levelUnlock == levelUnlock,
      orElse: () => JourneyMilestoneConfig.schedule.first,
    );
    setState(() {
      _winClaimVisualRevealed = true;
      _burstLevel = levelUnlock;
    });
    _burstCtrl.forward(from: 0.0);

    if (milestone.isBgMilestone) {
      widget.audio?.playWinAmazing();
    } else if (milestone.coins > 0) {
      widget.audio?.playCoinCollect();
    } else {
      widget.audio?.playWinAmazing();
    }
    _showRewardToast(milestone);
  }

  void _showRewardToast(JourneyMilestoneConfig m) {
    if (m.bgTheme != null) {
      _showToast('${m.bgTheme!.title} Background unlocked & equipped!');
    } else if (m.coins > 0) {
      _showToast('+${m.coins} Coins claimed!');
    } else if (m.infinityMinutes > 0) {
      _showToast('+${m.infinityMinutes}m Unlimited Lives claimed!');
    } else if (m.boosterType != null) {
      _showToast('+${m.boosterCount} ${m.boosterType!.displayTitle} claimed!');
    }
  }

  void _showToast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Baloo2',
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: Colors.white,
            ),
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xF2150A38),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFFFC126), width: 1.8),
          ),
          margin: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            math.max(16.0, widget.bottomClearance + 8),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  void _handleMilestoneTap(JourneyMilestoneConfig m) {
    final unlocked = widget.progress.isJourneyMilestoneUnlocked(m.levelUnlock);
    if (!unlocked) {
      _showToast('Unlock at Level ${m.levelUnlock}!');
      return;
    }

    final claimed = widget.progress.hasClaimedJourneyMilestone(m.levelUnlock);
    if (!claimed) {
      final didClaim = widget.progress.claimJourneyMilestone(m);
      if (didClaim) {
        if (m.coins > 0) {
          AnalyticsService.logEarnResource(
            level: widget.progress.currentLevel,
            type: 'currency',
            name: 'coins',
            amount: m.coins.toDouble(),
            reason: 'journey',
            balance: widget.progress.coins.toDouble(),
          );
        } else if (m.boosterType != null && m.boosterCount > 0) {
          AnalyticsService.logEarnResource(
            level: widget.progress.currentLevel,
            type: 'booster',
            name: m.boosterType!.analyticsName,
            amount: m.boosterCount.toDouble(),
            reason: 'journey',
            balance: widget.progress.boosterCount(m.boosterType!).toDouble(),
          );
        }
        _triggerClaimBurstForLevel(m.levelUnlock);
      }
      return;
    }

    if (m.bgTheme != null) {
      _openGalleryPreview(m.bgTheme!);
    }
  }

  Future<void> _openGalleryPreview(JourneyBgTheme theme) async {
    await showDialog<void>(
      context: context,
      barrierColor: const Color(0xCC0A0520),
      builder: (dialogCtx) {
        return AnimatedBuilder(
          animation: widget.progress,
          builder: (ctx, _) {
            final isEquipped =
                widget.progress.selectedJourneyBgId == theme.id;
            return Dialog(
              backgroundColor: Colors.transparent,
              elevation: 0,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 16,
              ),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: UnityPopupCard(
                    title: '${theme.title} World',
                    localTitleFontSize: 104,
                    onClose: () => Navigator.of(dialogCtx).pop(),
                    panelChild: Padding(
                      padding: EdgeInsets.fromLTRB(
                        ppx(ctx, 44),
                        ppx(ctx, 42),
                        ppx(ctx, 44),
                        ppx(ctx, 36),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(ppx(ctx, 30)),
                              child: AspectRatio(
                                aspectRatio: 740 / 420,
                                child: Image.asset(
                                  theme.galleryCardAsset,
                                  fit: BoxFit.cover,
                                  alignment: Alignment.center,
                                ),
                              ),
                            ),
                          ),
                          SizedBox(height: ppx(ctx, 26)),
                          Text(
                            isEquipped
                                ? 'Active on your Home screen'
                                : 'Equip to set as your Home background',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'Baloo2',
                              fontSize: ppx(ctx, 50),
                              fontWeight: FontWeight.w800,
                              fontVariations: const [
                                FontVariation('wght', 800),
                              ],
                              color: const Color(0xFF123696),
                              height: 1.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                    footerChild: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        UnityPopupCtaButton(
                          label: 'Close',
                          skin: UnityButtonSkin.blue,
                          localWidth: 430,
                          localHeight: 204,
                          localFontSize: 84,
                          onTap: () => Navigator.of(dialogCtx).pop(),
                        ),
                        SizedBox(width: ppx(ctx, 36)),
                        UnityPopupCtaButton(
                          key: ValueKey('journey_equip_bg_${theme.id}'),
                          label: isEquipped ? 'Equipped' : 'Equip',
                          skin: UnityButtonSkin.green,
                          localWidth: 450,
                          localHeight: 204,
                          localFontSize: 84,
                          onTap: isEquipped
                              ? null
                              : () {
                                  widget.progress.selectJourneyBg(theme.id);
                                  Navigator.of(dialogCtx).pop();
                                  _showToast(
                                    'Equipped ${theme.title} Background!',
                                  );
                                },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    const items = JourneyMilestoneConfig.schedule;
    final screenW = MediaQuery.sizeOf(context).width;
    final hudSpriteH = screenW * (283.0 / 1080.0);
    final showTopHud = widget.topClearance > 0;
    final hudTotalH = showTopHud
        ? math.max(widget.topClearance + ux(context, 12), hudSpriteH)
        : 0.0;

    return AnimatedBuilder(
      animation: Listenable.merge([widget.progress, _revealCtrl]),
      builder: (context, _) {
        final innerBottomClearance = math.max(
          0.0,
          widget.bottomClearance - widget.bannerClearance,
        );
        final realCompleted =
            (widget.progress.highestLevel - 1).clamp(1, 99999).toDouble();
        final animatedCompleted = (_activeWinClaimLevel != null &&
                !_winClaimVisualRevealed)
            ? (realCompleted - 1.0 + _revealCtrl.value)
                .clamp(0.0, realCompleted)
            : realCompleted;

        return Material(
          color: const Color(0xFF1579C6),
          child: Stack(
            children: [
              Positioned.fill(
                child: Image.asset(
                  'assets/images/Journey/BG_Journey.png',
                  fit: BoxFit.cover,
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                bottom: widget.bannerClearance,
                child: ListView.builder(
                  key: const ValueKey('journey_list_view'),
                  controller: _scrollCtrl,
                  reverse: true,
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.only(
                    top: hudTotalH + ux(context, 16),
                    bottom: innerBottomClearance + ux(context, 36),
                  ),
                  itemCount: items.length + 1,
                  itemBuilder: (context, index) {
                    if (index == items.length) {
                      return const _ComingSoonCloudNode();
                    }
                    final milestone = items[index];
                    final bottomHalfFill = index == 0
                        ? 1.0
                        : _segmentFillRatio(
                            completedLevel: animatedCompleted,
                            fromLevel: items[index - 1].levelUnlock,
                            toLevel: items[index - 1].nextLevelUnlock > 0
                                ? items[index - 1].nextLevelUnlock
                                : milestone.levelUnlock,
                          );
                    final nextLv = milestone.nextLevelUnlock > 0
                        ? milestone.nextLevelUnlock
                        : (index + 1 < items.length
                            ? items[index + 1].levelUnlock
                            : milestone.levelUnlock);
                    final topHalfFill = index == items.length - 1
                        ? (animatedCompleted >= milestone.levelUnlock ? 1.0 : 0.0)
                        : _segmentFillRatio(
                            completedLevel: animatedCompleted,
                            fromLevel: milestone.levelUnlock,
                            toLevel: nextLv,
                          );

                    final isAwaitingWinReveal =
                        _activeWinClaimLevel == milestone.levelUnlock &&
                            !_winClaimVisualRevealed;
                    final unlocked = widget.progress
                            .isJourneyMilestoneUnlocked(milestone.levelUnlock) &&
                        !isAwaitingWinReveal;
                    final claimed = widget.progress
                            .hasClaimedJourneyMilestone(milestone.levelUnlock) &&
                        !isAwaitingWinReveal;
                    final isBursting = _burstLevel == milestone.levelUnlock;

                    return _JourneyMilestoneNode(
                      milestone: milestone,
                      unlocked: unlocked,
                      claimed: claimed,
                      isEquippedBg: milestone.bgId != null &&
                          widget.progress.selectedJourneyBgId ==
                              milestone.bgId &&
                          !isAwaitingWinReveal,
                      bottomHalfFill: bottomHalfFill,
                      topHalfFill: topHalfFill,
                      isBottomMost: index == 0,
                      pulseAnimation: _pulseCtrl,
                      burstAnimation: isBursting ? _burstCtrl : null,
                      onTap: () => _handleMilestoneTap(milestone),
                    );
                  },
                ),
              ),
              if (showTopHud)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: hudTotalH,
                  child: IgnorePointer(
                    child: _JourneyTopHudBanner(
                      hudSpriteH: hudSpriteH,
                      totalH: hudTotalH,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  double _segmentFillRatio({
    required double completedLevel,
    required int fromLevel,
    required int toLevel,
  }) {
    if (toLevel <= fromLevel) {
      return completedLevel >= fromLevel ? 1.0 : 0.0;
    }
    if (completedLevel <= fromLevel) return 0.0;
    if (completedLevel >= toLevel) return 1.0;
    return ((completedLevel - fromLevel) / (toLevel - fromLevel))
        .clamp(0.0, 1.0);
  }
}

class _JourneyTopHudBanner extends StatelessWidget {
  final double hudSpriteH;
  final double totalH;

  const _JourneyTopHudBanner({
    required this.hudSpriteH,
    required this.totalH,
  });

  @override
  Widget build(BuildContext context) {
    final extraTop = math.max(0.0, totalH - hudSpriteH);
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        if (extraTop > 0)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: extraTop + 4,
            child: const ColoredBox(color: Color(0xFF4F46CA)),
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: hudSpriteH,
          child: Image.asset(
            'assets/images/Journey/HUD.png',
            fit: BoxFit.fill,
          ),
        ),
      ],
    );
  }
}

class _ComingSoonCloudNode extends StatelessWidget {
  const _ComingSoonCloudNode();

  @override
  Widget build(BuildContext context) {
    final nodeH = ux(context, 410);
    final spineW = ux(context, 102);
    return SizedBox(
      height: nodeH,
      width: double.infinity,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            bottom: 0,
            top: ux(context, 160),
            child: SizedBox(
              width: spineW,
              child: Image.asset(
                'assets/images/Journey/Exp_Bar.png',
                fit: BoxFit.fill,
              ),
            ),
          ),
          SizedBox(
            width: ux(context, 954),
            height: ux(context, 373),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: Image.asset(
                    'assets/images/Journey/Cloud.png',
                    fit: BoxFit.contain,
                  ),
                ),
                Padding(
                  padding: EdgeInsets.only(top: ux(context, 18)),
                  child: Text(
                    'Coming Soon',
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      fontFamily: 'Baloo2',
                      fontWeight: FontWeight.w800,
                      fontVariations: const [FontVariation('wght', 800)],
                      fontSize: ux(context, 64),
                      color: const Color(0xFF6334A4),
                      height: 1.0,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _JourneyMilestoneNode extends StatelessWidget {
  final JourneyMilestoneConfig milestone;
  final bool unlocked;
  final bool claimed;
  final bool isEquippedBg;
  final double bottomHalfFill;
  final double topHalfFill;
  final bool isBottomMost;
  final Animation<double> pulseAnimation;
  final Animation<double>? burstAnimation;
  final VoidCallback onTap;

  const _JourneyMilestoneNode({
    required this.milestone,
    required this.unlocked,
    required this.claimed,
    required this.isEquippedBg,
    required this.bottomHalfFill,
    required this.topHalfFill,
    required this.isBottomMost,
    required this.pulseAnimation,
    this.burstAnimation,
    required this.onTap,
  });

  Widget _buildSpine(BuildContext context, double nodeH) {
    final spineW = ux(context, 102);
    final fillW = spineW * (56.0 / 102.0);
    return Positioned(
      top: 0,
      bottom: 0,
      child: SizedBox(
        width: spineW,
        height: nodeH,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: Image.asset(
                'assets/images/Journey/Exp_Bar.png',
                fit: BoxFit.fill,
              ),
            ),
            // Top half (`levelUnlock -> nextLevelUnlock`), fills upward from node center
            Positioned(
              top: 0,
              height: nodeH * 0.5,
              width: fillW,
              child: topHalfFill > 0
                  ? Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        heightFactor: topHalfFill.clamp(0.0, 1.0),
                        widthFactor: 1.0,
                        child: Image.asset(
                          'assets/images/Journey/Proges_bar.png',
                          fit: BoxFit.fill,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            // Bottom half (`prev -> levelUnlock`), fills upward into node center
            Positioned(
              bottom: 0,
              height: nodeH * 0.5,
              width: fillW,
              child: bottomHalfFill > 0
                  ? Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        heightFactor: bottomHalfFill.clamp(0.0, 1.0),
                        widthFactor: 1.0,
                        child: Image.asset(
                          'assets/images/Journey/Proges_bar.png',
                          fit: BoxFit.fill,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nodeH = milestone.isBgMilestone ? ux(context, 650) : ux(context, 286);

    // Gallery cards sit in front of the central progress spine; reward pills
    // span behind the central spine so the progress bar runs down their middle
    // (`Gallery_View.png` / `Gallery_Viewunlock.png`).
    if (milestone.isBgMilestone) {
      return SizedBox(
        height: nodeH,
        width: double.infinity,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            _buildSpine(context, nodeH),
            _GalleryBgMilestoneCard(
              milestone: milestone,
              unlocked: unlocked,
              claimed: claimed,
              isEquipped: isEquippedBg,
              pulseAnimation: pulseAnimation,
              onTap: onTap,
            ),
            if (burstAnimation != null)
              IgnorePointer(
                child: _MilestoneClaimBurstOverlay(
                  animation: burstAnimation!,
                  radius: ux(context, 310),
                ),
              ),
          ],
        ),
      );
    }

    return SizedBox(
      height: nodeH,
      width: double.infinity,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          // 1. Background wide horizontal pill (`Frame_reward.png`, 673x191)
          IgnorePointer(
            child: Image.asset(
              'assets/images/Journey/Frame_reward.png',
              width: ux(context, 673),
              height: ux(context, 191),
              fit: BoxFit.fill,
            ),
          ),
          // 2. Central vertical progress spine passing over the middle of the pill
          IgnorePointer(
            child: Stack(
              fit: StackFit.expand,
              alignment: Alignment.center,
              children: [_buildSpine(context, nodeH)],
            ),
          ),
          // 3. Interactive Left (Level) & Right (Reward) pill content
          _RewardMilestonePillContent(
            milestone: milestone,
            unlocked: unlocked,
            claimed: claimed,
            pulseAnimation: pulseAnimation,
            onTap: onTap,
          ),
          if (burstAnimation != null)
            IgnorePointer(
              child: _MilestoneClaimBurstOverlay(
                animation: burstAnimation!,
                radius: ux(context, 210),
              ),
            ),
        ],
      ),
    );
  }
}

class _RewardMilestonePillContent extends StatefulWidget {
  final JourneyMilestoneConfig milestone;
  final bool unlocked;
  final bool claimed;
  final Animation<double> pulseAnimation;
  final VoidCallback onTap;

  const _RewardMilestonePillContent({
    required this.milestone,
    required this.unlocked,
    required this.claimed,
    required this.pulseAnimation,
    required this.onTap,
  });

  @override
  State<_RewardMilestonePillContent> createState() =>
      _RewardMilestonePillContentState();
}

class _RewardMilestonePillContentState
    extends State<_RewardMilestonePillContent> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final pillW = ux(context, 673);
    final pillH = ux(context, 191);
    final centerSpineW = ux(context, 102);
    final wingW = (pillW - centerSpineW) * 0.5;
    final levelStr = widget.milestone.levelUnlock.toString().padLeft(2, '0');
    final readyToClaim = widget.unlocked && !widget.claimed;

    return GestureDetector(
      key: ValueKey('journey_milestone_${widget.milestone.levelUnlock}'),
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 85),
        curve: Curves.easeOutCubic,
        child: SizedBox(
          width: pillW,
          height: pillH,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Row(
                children: [
                  // Left wing: "Level\n01"
                  SizedBox(
                    width: wingW,
                    height: pillH,
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: ux(context, 16)),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: UnitySdfText(
                            'Level\n$levelStr',
                            unityFontSize: 42,
                            material: UnityTextMaterial.darkStroke,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: centerSpineW),
                  // Right wing: Reward icon + value + Unity claimed darken/tick or lock
                  ClipRRect(
                    borderRadius: BorderRadius.horizontal(
                      right: Radius.circular(ux(context, 42)),
                    ),
                    child: SizedBox(
                      width: wingW,
                      height: pillH - ux(context, 14),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (widget.claimed)
                            Positioned.fill(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: const Color(0x45090422),
                                  borderRadius: BorderRadius.horizontal(
                                    right: Radius.circular(ux(context, 38)),
                                  ),
                                ),
                              ),
                            )
                          else if (readyToClaim)
                            Positioned.fill(
                              child: AnimatedBuilder(
                                animation: widget.pulseAnimation,
                                builder: (context, _) {
                                  final glow =
                                      0.12 + 0.16 * widget.pulseAnimation.value;
                                  return DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: Colors.amber
                                          .withValues(alpha: glow),
                                      borderRadius: BorderRadius.horizontal(
                                        right:
                                            Radius.circular(ux(context, 38)),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: ux(context, 14),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _RewardBadgeWithAmount(
                                  milestone: widget.milestone,
                                ),
                                if (widget.claimed) ...[
                                  SizedBox(width: ux(context, 10)),
                                  Image.asset(
                                    'assets/images/Journey/asset_tick.png',
                                    width: ux(context, 68),
                                    height: ux(context, 62),
                                    fit: BoxFit.contain,
                                  ),
                                ] else if (!widget.unlocked) ...[
                                  SizedBox(width: ux(context, 10)),
                                  Opacity(
                                    opacity: 0.92,
                                    child: Image.asset(
                                      'assets/images/Journey/lock.png',
                                      width: ux(context, 44),
                                      height: ux(context, 48),
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RewardBadgeWithAmount extends StatelessWidget {
  final JourneyMilestoneConfig milestone;

  const _RewardBadgeWithAmount({required this.milestone});

  @override
  Widget build(BuildContext context) {
    final Widget iconWidget;
    if (milestone.coins > 0) {
      iconWidget = Image.asset(
        'assets/images/Shop/asset_coin_1.png',
        width: ux(context, 104),
        height: ux(context, 108),
        fit: BoxFit.contain,
      );
    } else if (milestone.infinityMinutes > 0) {
      iconWidget = Image.asset(
        'assets/images/Journey/icon_heart.png',
        width: ux(context, 118),
        height: ux(context, 100),
        fit: BoxFit.contain,
      );
    } else {
      final asset = switch (milestone.boosterType) {
        BoosterType.shuffle => 'assets/images/Shop/PowerUp_Shuffer.png',
        BoosterType.timeFreeze => 'assets/images/Shop/PowerUp_TimeFreeze.png',
        BoosterType.hammer => 'assets/images/Shop/PowerUp_Hammer.png',
        BoosterType.levelUp || null =>
          'assets/images/Shop/PowerUp_LevelUp_Front.png',
      };
      iconWidget = Image.asset(
        asset,
        width: ux(context, 106),
        height: ux(context, 106),
        fit: BoxFit.contain,
      );
    }

    return SizedBox(
      width: ux(context, 128),
      height: ux(context, 130),
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: EdgeInsets.only(bottom: ux(context, 10)),
            child: iconWidget,
          ),
          Positioned(
            bottom: 0,
            child: UnitySdfText(
              milestone.rewardLabel,
              unityFontSize: 34,
              material: UnityTextMaterial.darkStroke,
            ),
          ),
        ],
      ),
    );
  }
}

class _GalleryBgMilestoneCard extends StatefulWidget {
  final JourneyMilestoneConfig milestone;
  final bool unlocked;
  final bool claimed;
  final bool isEquipped;
  final Animation<double> pulseAnimation;
  final VoidCallback onTap;

  const _GalleryBgMilestoneCard({
    required this.milestone,
    required this.unlocked,
    required this.claimed,
    required this.isEquipped,
    required this.pulseAnimation,
    required this.onTap,
  });

  @override
  State<_GalleryBgMilestoneCard> createState() =>
      _GalleryBgMilestoneCardState();
}

class _GalleryBgMilestoneCardState extends State<_GalleryBgMilestoneCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = widget.milestone.bgTheme!;
    final cardW = ux(context, 831);
    final cardH = ux(context, 510);
    final innerW = ux(context, 739);
    final innerH = ux(context, 420);
    final titleW = ux(context, 558);
    final titleH = ux(context, 159);
    final cardTopOffset = ux(context, 62);
    final readyToClaim = widget.unlocked && !widget.claimed;

    return GestureDetector(
      key: ValueKey('journey_milestone_${widget.milestone.levelUnlock}'),
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 85),
        curve: Curves.easeOutCubic,
        child: SizedBox(
          width: cardW,
          height: cardH + cardTopOffset,
          child: Stack(
            alignment: Alignment.topCenter,
            clipBehavior: Clip.none,
            children: [
              // Golden Gallery frame (`Frame_Gallery.png`, 831x510) + inner artwork (`739x420`)
              Positioned(
                top: cardTopOffset,
                child: SizedBox(
                  width: cardW,
                  height: cardH,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: Image.asset(
                          'assets/images/Journey/Frame_Gallery.png',
                          fit: BoxFit.fill,
                        ),
                      ),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(ux(context, 28)),
                        child: SizedBox(
                          width: innerW,
                          height: innerH,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.asset(
                                theme.galleryCardAsset,
                                fit: BoxFit.cover,
                                alignment: Alignment.center,
                              ),
                              if (!widget.unlocked)
                                Container(
                                  color: Colors.black38,
                                  alignment: Alignment.center,
                                  child: Image.asset(
                                    'assets/images/Journey/lock.png',
                                    width: ux(context, 130),
                                    height: ux(context, 130),
                                    fit: BoxFit.contain,
                                  ),
                                ),
                              if (readyToClaim)
                                AnimatedBuilder(
                                  animation: widget.pulseAnimation,
                                  builder: (context, _) {
                                    final a = 0.25 +
                                        0.35 * widget.pulseAnimation.value;
                                    return Container(
                                      decoration: BoxDecoration(
                                        border: Border.all(
                                          color: const Color(0xFFFFD84A)
                                              .withValues(alpha: a),
                                          width: ux(context, 8),
                                        ),
                                        borderRadius: BorderRadius.circular(
                                          ux(context, 28),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              if (widget.claimed && widget.isEquipped)
                                Positioned(
                                  right: ux(context, 16),
                                  bottom: ux(context, 14),
                                  child: Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: ux(context, 18),
                                      vertical: ux(context, 8),
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xD8156D24),
                                      borderRadius: BorderRadius.circular(
                                        ux(context, 28),
                                      ),
                                      border: Border.all(
                                        color: const Color(0xFFFFDF6B),
                                        width: ux(context, 3),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Image.asset(
                                          'assets/images/Journey/asset_tick.png',
                                          width: ux(context, 36),
                                          height: ux(context, 34),
                                          fit: BoxFit.contain,
                                        ),
                                        SizedBox(width: ux(context, 8)),
                                        UnitySdfText(
                                          'Equipped',
                                          unityFontSize: 28,
                                          material: UnityTextMaterial.ctaGreen,
                                          singleTextNode: true,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Blue title ribbon (`Frame_tittle.png`, 558x159) overlapping top center
              Positioned(
                top: 0,
                child: SizedBox(
                  width: titleW,
                  height: titleH,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: Image.asset(
                          'assets/images/Journey/Frame_tittle.png',
                          fit: BoxFit.fill,
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          ux(context, 34),
                          ux(context, 8),
                          ux(context, 34),
                          ux(context, 16),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              UnitySdfText(
                                theme.title,
                                unityFontSize: 52,
                                material: UnityTextMaterial.darkStroke,
                              ),
                              UnitySdfText(
                                'Level ${widget.milestone.levelUnlock}',
                                unityFontSize: 32,
                                material: UnityTextMaterial.darkStroke,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Golden shockwave ring + starburst glints played when a Journey milestone reward claims/unlocks.
class _MilestoneClaimBurstOverlay extends StatelessWidget {
  final Animation<double> animation;
  final double radius;

  const _MilestoneClaimBurstOverlay({
    required this.animation,
    required this.radius,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: radius * 2,
      height: radius * 2,
      child: CustomPaint(
        painter: _MilestoneClaimBurstPainter(progress: animation),
      ),
    );
  }
}

class _MilestoneClaimBurstPainter extends CustomPainter {
  final Animation<double> progress;

  const _MilestoneClaimBurstPainter({required this.progress})
      : super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value.clamp(0.0, 1.0);
    if (t <= 0.01 || t >= 0.99) return;

    final center = Offset(size.width * 0.5, size.height * 0.5);
    final maxR = math.min(size.width, size.height) * 0.5;
    final fade = Curves.easeOut.transform(1.0 - t);

    final ringR = maxR * Curves.easeOutCubic.transform(t);
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = (10.0 * fade).clamp(1.5, 10.0)
      ..color = const Color(0xFFFFE57F).withValues(alpha: 0.85 * fade);
    canvas.drawCircle(center, ringR, ringPaint);

    final glowPaint = Paint()
      ..blendMode = BlendMode.plus
      ..shader = RadialGradient(
        colors: [
          Color.fromRGBO(255, 245, 175, 0.55 * fade),
          const Color(0x00FFE082),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: maxR * 0.85));
    canvas.drawCircle(center, maxR * 0.85, glowPaint);

    final sparkPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = Colors.white.withValues(alpha: 0.95 * fade);
    const count = 10;
    for (int i = 0; i < count; i++) {
      final a = (i / count) * math.pi * 2.0 + 0.2;
      final d = maxR * (0.28 + 0.64 * Curves.easeOutCubic.transform(t));
      final sr = (8.0 - 4.0 * t).clamp(2.0, 8.0);
      canvas.drawCircle(
        Offset(center.dx + math.cos(a) * d, center.dy + math.sin(a) * d),
        sr,
        sparkPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MilestoneClaimBurstPainter oldDelegate) =>
      false;
}

