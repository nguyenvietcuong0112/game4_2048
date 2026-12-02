import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../services/iap_service.dart';
import '../services/player_progress_service.dart';
import '../services/remote_config_service.dart';
import 'unity_ui_kit.dart';

enum ShopScrollSection {
  top,
  coins,
  bundles,
}

String formatShopNumber(int value) {
  final str = value.toString();
  final buf = StringBuffer();
  for (int i = 0; i < str.length; i++) {
    final revIdx = str.length - i;
    if (i > 0 && revIdx % 3 == 0) {
      buf.write(',');
    }
    buf.write(str[i]);
  }
  return buf.toString();
}

const List<({BoosterType type, String asset, String label})> _kGameBoosters = [
  (
    type: BoosterType.levelUp,
    asset: 'assets/images/Shop/PowerUp_LevelUp_Front.png',
    label: 'Level Up',
  ),
  (
    type: BoosterType.timeFreeze,
    asset: 'assets/images/Shop/PowerUp_TimeFreeze.png',
    label: 'Freeze',
  ),
  (
    type: BoosterType.shuffle,
    asset: 'assets/images/Shop/PowerUp_Shuffer.png',
    label: 'Shuffle',
  ),
  (
    type: BoosterType.hammer,
    asset: 'assets/images/Shop/PowerUp_Hammer.png',
    label: 'Hammer',
  ),
];

/// Main Shop screen matching the Shop UI mockups while displaying Block Order
/// boosters and crown-coin artwork with pricing from the Shop IAP catalog.
class ShopView extends StatefulWidget {
  final PlayerProgressService progress;
  final ShopScrollSection initialSection;
  final double bottomClearance;
  final double bannerClearance;
  final VoidCallback? onClose;

  const ShopView({
    super.key,
    required this.progress,
    this.initialSection = ShopScrollSection.top,
    this.bottomClearance = 0,
    this.bannerClearance = 0,
    this.onClose,
  });

  @override
  State<ShopView> createState() => ShopViewState();
}

class ShopViewState extends State<ShopView> {
  final ScrollController _scrollCtrl = ScrollController();
  final GlobalKey _coinsHeaderKey = GlobalKey();
  final GlobalKey _bundlesHeaderKey = GlobalKey();
  Timer? _cooldownTimer;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(UnitySpriteRegistry.loadOne('WidgetBase.png'));
    unawaited(IapService.refreshLocalizedPrices());
    IapService.logIapShow(
      level: widget.progress.currentLevel,
      location: 'shop',
      type: 'shop_open',
      productId: IapService.noAdsProductId,
    );
    _syncCooldownTimer();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      scrollToSection(widget.initialSection, animate: false);
    });
  }

  @override
  void didUpdateWidget(covariant ShopView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSection != widget.initialSection) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        scrollToSection(widget.initialSection, animate: true);
      });
    }
    _syncCooldownTimer();
  }

  void _syncCooldownTimer() {
    final onCooldown = !widget.progress.canClaimFreeShopCoins();
    if (onCooldown && _cooldownTimer == null) {
      _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() {});
        if (widget.progress.canClaimFreeShopCoins()) {
          _cooldownTimer?.cancel();
          _cooldownTimer = null;
        }
      });
    } else if (!onCooldown && _cooldownTimer != null) {
      _cooldownTimer?.cancel();
      _cooldownTimer = null;
    }
  }

  void scrollToSection(ShopScrollSection section, {bool animate = true}) {
    if (!mounted) return;
    if (section == ShopScrollSection.top) {
      if (_scrollCtrl.hasClients) {
        if (animate) {
          _scrollCtrl.animateTo(
            0,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
          );
        } else {
          _scrollCtrl.jumpTo(0);
        }
      }
      return;
    }

    final targetKey =
        section == ShopScrollSection.coins ? _coinsHeaderKey : _bundlesHeaderKey;
    final targetCtx = targetKey.currentContext;
    if (targetCtx != null) {
      Scrollable.ensureVisible(
        targetCtx,
        alignment: 0.16,
        duration: animate ? const Duration(milliseconds: 300) : Duration.zero,
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _scrollCtrl.dispose();
    super.dispose();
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

  Future<void> _buyBundle(ShopBundlePack pack) async {
    if (_busy) return;
    if ((pack.isNonConsumable || pack.removesAds) &&
        widget.progress.noAdsPurchased) {
      _showToast('No Ads is already active!');
      return;
    }
    setState(() => _busy = true);
    try {
      final ok = await IapService.buyBundlePack(
        pack: pack,
        progress: widget.progress,
        location: 'shop',
      );
      if (ok) {
        _showToast('Purchased ${pack.title}!');
      } else {
        _showToast('Purchase could not be completed.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _tapCoinPack(ShopCoinPack pack) async {
    if (_busy) return;
    if (pack.isFreeDaily) {
      final claimed = widget.progress.claimFreeShopCoins(coins: pack.coins);
      if (claimed) {
        _syncCooldownTimer();
        _showToast('+${pack.coins} Coins!');
      } else {
        final countdown = widget.progress.formattedFreeShopCoinsCountdown();
        _showToast(
          countdown.isNotEmpty
              ? 'Next free coins in $countdown'
              : 'Already claimed today!',
        );
      }
      return;
    }

    setState(() => _busy = true);
    try {
      final ok = await IapService.buyCoinPack(
        pack: pack,
        progress: widget.progress,
        location: 'shop',
      );
      if (ok) {
        _showToast('+${formatShopNumber(pack.coins)} Coins!');
      } else {
        _showToast('Purchase could not be completed.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    final awningH = math.max(ux(context, 292), topPad + ux(context, 232));

    return AnimatedBuilder(
      animation: Listenable.merge([widget.progress, IapService.pricesRevision]),
      builder: (context, _) {
        final noAdsOwned = widget.progress.noAdsPurchased;
        final freeCoinsAvailable = widget.progress.canClaimFreeShopCoins();
        final freeCoinsCountdown =
            widget.progress.formattedFreeShopCoinsCountdown();
        final innerBottomClearance = math.max(
          0.0,
          widget.bottomClearance - widget.bannerClearance,
        );
        return Material(
          color: const Color(0xFF142A68),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final availW = constraints.maxWidth;
              final contentW =
                  math.min(availW - ux(context, 36), ux(context, 991));
              final sidePad = math.max(0.0, (availW - contentW) * 0.5);

              return Stack(
                children: [
                  Positioned.fill(
                    child: Image.asset(
                      'assets/images/Shop/BG.png',
                      fit: BoxFit.cover,
                    ),
                  ),

                  // Main scrollable shop shelf (clipped strictly above the bottom banner strip)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    bottom: widget.bannerClearance,
                    child: CustomScrollView(
                      key: const ValueKey('shop_scroll_view'),
                      controller: _scrollCtrl,
                      physics: const BouncingScrollPhysics(),
                      slivers: [
                        SliverToBoxAdapter(
                          child: SizedBox(height: awningH + ux(context, 46)),
                        ),
                        SliverPadding(
                          padding: EdgeInsets.symmetric(horizontal: sidePad),
                          sliver: SliverList(
                            delegate: SliverChildListDelegate([
                              _NoAdsCompactCard(
                                owned: noAdsOwned,
                                priceLabel: IapService.priceLabelFor(
                                  IapService.noAdsPack.productId,
                                  IapService.noAdsPack.fallbackPrice,
                                ),
                                onTap: () => _buyBundle(IapService.noAdsPack),
                              ),
                              if (!noAdsOwned) ...[
                                SizedBox(height: ux(context, 40)),
                                _BundleCard(
                                  key: const ValueKey('shop_pack_no_ads_bundle'),
                                  pack: IapService.noAdsBundlePack,
                                  noAdsAlreadyOwned: noAdsOwned,
                                  includeNoAdsIcon: true,
                                  onTap: () =>
                                      _buyBundle(IapService.noAdsBundlePack),
                                ),
                              ],
                              SizedBox(height: ux(context, 56)),
                              Center(
                                child: _SectionBanner(
                                  key: _coinsHeaderKey,
                                  assetPath:
                                      'assets/images/Shop/tittle_coins.png',
                                  title: 'Coins',
                                ),
                              ),
                              SizedBox(height: ux(context, 40)),
                              Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: ux(context, 6.5),
                                ),
                                child: GridView.builder(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: IapService.coinPacks.length,
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 3,
                                    mainAxisSpacing: ux(context, 30),
                                    crossAxisSpacing: ux(context, 36),
                                    childAspectRatio: 302.0 / 375.0,
                                  ),
                                  itemBuilder: (context, index) {
                                    final pack = IapService.coinPacks[index];
                                    return _CoinGridCard(
                                      pack: pack,
                                      freeAvailable: freeCoinsAvailable,
                                      freeCooldownLabel: freeCoinsCountdown,
                                      onTap: () => _tapCoinPack(pack),
                                    );
                                  },
                                ),
                              ),
                              SizedBox(height: ux(context, 60)),
                              Center(
                                child: _SectionBanner(
                                  key: _bundlesHeaderKey,
                                  assetPath:
                                      'assets/images/Shop/tittle_bundles.png',
                                  title: 'Bundles',
                                ),
                              ),
                              SizedBox(height: ux(context, 42)),
                              for (int i = 0;
                                  i < IapService.shopBundles.length;
                                  i++) ...[
                                if (i > 0) SizedBox(height: ux(context, 42)),
                                _BundleCard(
                                  key: ValueKey(
                                    'shop_pack_${IapService.shopBundles[i].enumKey}',
                                  ),
                                  pack: IapService.shopBundles[i],
                                  noAdsAlreadyOwned: false,
                                  includeNoAdsIcon: false,
                                  onTap: () =>
                                      _buyBundle(IapService.shopBundles[i]),
                                ),
                              ],
                              SizedBox(
                                height: innerBottomClearance + ux(context, 46),
                              ),
                            ]),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Top striped awning (`hud_shop.png`) + Coin counter HUD + optional close button
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: awningH,
                    child: IgnorePointer(
                      ignoring: widget.onClose == null,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Image.asset(
                              'assets/images/Shop/hud_shop.png',
                              fit: BoxFit.fill,
                            ),
                          ),
                          if (widget.onClose != null)
                            Positioned(
                              top: math.max(topPad + 6, ux(context, 28)),
                              left: ux(context, 28),
                              child: _ShopCloseButton(onTap: widget.onClose!),
                            ),
                          Positioned(
                            top: math.max(
                                topPad + ux(context, 8), ux(context, 32)),
                            right: ux(context, 42),
                            child: GestureDetector(
                              onTap: () =>
                                  scrollToSection(ShopScrollSection.coins),
                              child: UnityCoinsWidget(
                                coins: widget.progress.coins,
                                showPlusBadge: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

              if (_busy)
                Positioned.fill(
                  child: Container(
                    color: Colors.black26,
                    alignment: Alignment.center,
                    child: const CircularProgressIndicator(
                      color: Color(0xFFFFD84D),
                    ),
                  ),
                ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class _ShopCloseButton extends StatelessWidget {
  final VoidCallback onTap;

  const _ShopCloseButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final sz = ux(context, 92).clamp(40.0, 52.0);
    return GestureDetector(
      key: const ValueKey('shop_close_btn'),
      onTap: onTap,
      child: SizedBox(
        width: sz,
        height: sz,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Image.asset('assets/images/Button_Red.png', fit: BoxFit.contain),
            const UnitySdfText(
              'X',
              unityFontSize: 46,
              material: UnityTextMaterial.ctaRed,
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionBanner extends StatelessWidget {
  final String assetPath;
  final String title;

  const _SectionBanner({
    super.key,
    required this.assetPath,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: ux(context, 964),
      height: ux(context, 120),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: Image.asset(
              assetPath,
              fit: BoxFit.fill,
            ),
          ),
          UnitySdfText(
            title,
            unityFontSize: 58,
            material: UnityTextMaterial.darkStroke,
          ),
        ],
      ),
    );
  }
}

class _ShopPriceButton extends StatelessWidget {
  final String label;
  final bool isYellow;
  final bool longGreen;
  final bool disabled;
  final VoidCallback onTap;
  final double width;
  final double height;
  final double unityFontSize;

  const _ShopPriceButton({
    super.key,
    required this.label,
    required this.onTap,
    this.isYellow = false,
    this.longGreen = false,
    this.disabled = false,
    this.width = 271,
    this.height = 107,
    this.unityFontSize = 46,
  });

  @override
  Widget build(BuildContext context) {
    final asset = isYellow
        ? 'assets/images/Shop/btn_yellow.png'
        : longGreen
            ? 'assets/images/Shop/btn_green_long.png'
            : 'assets/images/Shop/btn_green_shirt.png';
    final btnW = ux(context, width);
    final btnH = ux(context, height);
    return GestureDetector(
      onTap: disabled ? null : onTap,
      child: Opacity(
        opacity: disabled ? 0.65 : 1.0,
        child: SizedBox(
          width: btnW,
          height: btnH,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: Image.asset(asset, fit: BoxFit.fill),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: ux(context, 14)),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: UnitySdfText(
                    label,
                    unityFontSize: unityFontSize,
                    material: isYellow
                        ? UnityTextMaterial.ctaYellowButton
                        : UnityTextMaterial.ctaGreen,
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

class _NoAdsCompactCard extends StatelessWidget {
  final bool owned;
  final String priceLabel;
  final VoidCallback onTap;

  const _NoAdsCompactCard({
    required this.owned,
    required this.priceLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cardH = ux(context, 281);
    return SizedBox(
      key: const ValueKey('shop_pack_no_ads'),
      height: cardH,
      width: double.infinity,
      child: Stack(
        children: [
          Positioned.fill(
            child: Image.asset(
              'assets/images/Shop/frame_noads.png',
              fit: BoxFit.fill,
            ),
          ),
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                ux(context, 42),
                ux(context, 24),
                ux(context, 42),
                ux(context, 34),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Image.asset(
                    'assets/images/Shop/icon_ads.png',
                    width: ux(context, 156),
                    height: ux(context, 159),
                    fit: BoxFit.contain,
                  ),
                  SizedBox(width: ux(context, 28)),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'No Ads',
                        style: TextStyle(
                          fontFamily: 'Baloo2',
                          fontWeight: FontWeight.w800,
                          fontVariations: const [FontVariation('wght', 800)],
                          fontSize: ux(context, 56),
                          color: const Color(0xFF5D2D09),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: ux(context, 16)),
                  _ShopPriceButton(
                    key: const ValueKey('shop_buy_no_ads_btn'),
                    label: owned ? 'Owned' : priceLabel,
                    longGreen: true,
                    disabled: owned,
                    width: 320,
                    height: 130,
                    unityFontSize: 54,
                    onTap: onTap,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BundleCard extends StatelessWidget {
  final ShopBundlePack pack;
  final bool includeNoAdsIcon;
  final bool noAdsAlreadyOwned;
  final VoidCallback onTap;

  const _BundleCard({
    super.key,
    required this.pack,
    required this.includeNoAdsIcon,
    required this.noAdsAlreadyOwned,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cardH = ux(context, 493);
    final frameAsset =
        pack.frameAsset ?? 'assets/images/Shop/frame_starter+noads.png';
    final priceText =
        IapService.priceLabelFor(pack.productId, pack.fallbackPrice);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        SizedBox(
          height: cardH,
          width: double.infinity,
          child: Stack(
            children: [
              Positioned.fill(
                child: Image.asset(frameAsset, fit: BoxFit.fill),
              ),
              Column(
                children: [
                  // Upper rewards band (`~310 / 493` = 63% matching frame art seam)
                  Expanded(
                    flex: 63,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        ux(context, 34),
                        ux(context, 18),
                        ux(context, 34),
                        ux(context, 10),
                      ),
                      child: Row(
                        children: [
                          _CoinPileReward(
                            asset: pack.coinAsset ??
                                'assets/images/Shop/asset_coin_4.png',
                            coins: pack.coins,
                          ),
                          if (includeNoAdsIcon)
                            Expanded(
                              child: Center(
                                child: Image.asset(
                                  'assets/images/Shop/icon_ads.png',
                                  width: ux(context, 152),
                                  height: ux(context, 152),
                                  fit: BoxFit.contain,
                                ),
                              ),
                            )
                          else if (pack.infinityHours > 0)
                            Expanded(
                              child: Center(
                                child: _InfinityHeartReward(
                                  hours: pack.infinityHours,
                                ),
                              ),
                            )
                          else
                            const Spacer(),
                          _BoostersCluster(
                            countEach: pack.boosterEachCount,
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Bottom title + CTA band (`~183 / 493` = 37%)
                  Expanded(
                    flex: 37,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        ux(context, 44),
                        ux(context, 4),
                        ux(context, 32),
                        ux(context, 14),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: UnitySdfText(
                                  pack.title,
                                  unityFontSize: 54,
                                  material: UnityTextMaterial.darkStroke,
                                  textAlign: TextAlign.left,
                                ),
                              ),
                            ),
                          ),
                          SizedBox(width: ux(context, 16)),
                          _ShopPriceButton(
                            key: ValueKey('shop_buy_${pack.enumKey}_btn'),
                            label: noAdsAlreadyOwned && pack.isNonConsumable
                                ? 'Owned'
                                : priceText,
                            longGreen: true,
                            disabled:
                                noAdsAlreadyOwned && pack.isNonConsumable,
                            width: 320,
                            height: 130,
                            unityFontSize: 54,
                            onTap: onTap,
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
        if (pack.badgeText != null)
          Positioned(
            top: -ux(context, 36),
            left: -ux(context, 26),
            child: _ScallopedDiscountBadge(text: pack.badgeText!),
          ),
      ],
    );
  }
}

class _CoinPileReward extends StatelessWidget {
  final String asset;
  final int coins;

  const _CoinPileReward({required this.asset, required this.coins});

  @override
  Widget build(BuildContext context) {
    final w = ux(context, 286);
    return SizedBox(
      width: w,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Padding(
            padding: EdgeInsets.only(bottom: ux(context, 20)),
            child: Image.asset(asset, fit: BoxFit.contain),
          ),
          Positioned(
            bottom: 0,
            child: UnitySdfText(
              formatShopNumber(coins),
              unityFontSize: 48,
              material: UnityTextMaterial.darkStroke,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfinityHeartReward extends StatelessWidget {
  final int hours;

  const _InfinityHeartReward({required this.hours});

  @override
  Widget build(BuildContext context) {
    final w = ux(context, 152);
    final h = ux(context, 134);
    return SizedBox(
      width: w,
      height: h,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Image.asset(
            'assets/images/Shop/Icon_Life_infinity.png',
            width: ux(context, 131),
            height: ux(context, 112),
            fit: BoxFit.contain,
          ),
          Positioned(
            bottom: 0,
            right: ux(context, 2),
            child: UnitySdfText(
              '${hours}h',
              unityFontSize: 42,
              material: UnityTextMaterial.darkStroke,
            ),
          ),
        ],
      ),
    );
  }
}

class _BoostersCluster extends StatelessWidget {
  final int countEach;

  const _BoostersCluster({required this.countEach});

  Widget _buildBoosterItem(
    BuildContext context,
    ({BoosterType type, String asset, String label}) booster,
    double size,
  ) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Padding(
            padding: EdgeInsets.all(ux(context, 4)),
            child: Image.asset(booster.asset, fit: BoxFit.contain),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: UnitySdfText(
              'x$countEach',
              unityFontSize: 40,
              material: UnityTextMaterial.darkStroke,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final preferredItem = ux(context, 122);
    final spacing = ux(context, 20);
    final runSpacing = ux(context, 8);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxItemW = constraints.hasBoundedWidth
            ? ((constraints.maxWidth - spacing) * 0.5).clamp(28.0, preferredItem)
            : preferredItem;
        final maxItemH = constraints.hasBoundedHeight
            ? ((constraints.maxHeight - runSpacing) * 0.5)
                .clamp(28.0, preferredItem)
            : preferredItem;
        final itemSize = math.min(maxItemW, maxItemH);

        return Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _buildBoosterItem(context, _kGameBoosters[0], itemSize),
                SizedBox(width: spacing),
                _buildBoosterItem(context, _kGameBoosters[1], itemSize),
              ],
            ),
            SizedBox(height: runSpacing),
            Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _buildBoosterItem(context, _kGameBoosters[2], itemSize),
                SizedBox(width: spacing),
                _buildBoosterItem(context, _kGameBoosters[3], itemSize),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _CoinGridCard extends StatelessWidget {
  final ShopCoinPack pack;
  final bool freeAvailable;
  final String freeCooldownLabel;
  final VoidCallback onTap;

  const _CoinGridCard({
    required this.pack,
    required this.freeAvailable,
    required this.freeCooldownLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isFreeOnCooldown = pack.isFreeDaily && !freeAvailable;
    final String priceLabel;
    if (pack.isFreeDaily) {
      priceLabel = isFreeOnCooldown && freeCooldownLabel.isNotEmpty
          ? freeCooldownLabel
          : pack.fallbackPrice;
    } else {
      priceLabel = IapService.priceLabelFor(pack.productId!, pack.fallbackPrice);
    }

    return GestureDetector(
      key: ValueKey('shop_coin_${pack.enumKey ?? "free"}'),
      onTap: onTap,
      child: Stack(
        children: [
          Positioned.fill(
            child: Image.asset(
              'assets/images/Shop/frame_coin.png',
              fit: BoxFit.fill,
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              ux(context, 14),
              ux(context, 18),
              ux(context, 14),
              ux(context, 20),
            ),
            child: Column(
              children: [
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.all(ux(context, 6)),
                    child: Image.asset(
                      pack.coinAsset,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                SizedBox(height: ux(context, 4)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    formatShopNumber(pack.coins),
                    style: TextStyle(
                      fontFamily: 'Baloo2',
                      fontWeight: FontWeight.w800,
                      fontVariations: const [FontVariation('wght', 800)],
                      fontSize: ux(context, 42),
                      color: const Color(0xFF5D2D09),
                      height: 1.0,
                    ),
                  ),
                ),
                SizedBox(height: ux(context, 10)),
                _ShopPriceButton(
                  key: ValueKey('shop_coin_btn_${pack.enumKey ?? "free"}'),
                  label: priceLabel,
                  isYellow: pack.isFreeDaily,
                  disabled: isFreeOnCooldown,
                  width: 244,
                  height: 96,
                  unityFontSize: 42,
                  onTap: onTap,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ScallopedDiscountBadge extends StatelessWidget {
  final String text;

  const _ScallopedDiscountBadge({required this.text});

  @override
  Widget build(BuildContext context) {
    final sz = ux(context, 176);
    return SizedBox(
      width: sz,
      height: sz,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Image.asset(
            'assets/images/Shop/Icon_tag.png',
            width: sz,
            height: sz,
            fit: BoxFit.contain,
          ),
          Transform.rotate(
            angle: -0.14,
            child: UnitySdfText(
              text,
              unityFontSize: 38,
              material: UnityTextMaterial.ctaRed,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}

/// Modal popup offering `Fail Offer` ($3.99: 1,500 Coins + 4 Boosters) when stuck or after losing.
class FailOfferDialog extends StatefulWidget {
  final PlayerProgressService progress;

  const FailOfferDialog({super.key, required this.progress});

  @override
  State<FailOfferDialog> createState() => _FailOfferDialogState();
}

class _FailOfferDialogState extends State<FailOfferDialog> {
  bool _buying = false;

  @override
  void initState() {
    super.initState();
    unawaited(UnitySpriteRegistry.loadOne('WidgetBase.png'));
    unawaited(IapService.refreshLocalizedPrices());
    IapService.logIapShow(
      level: widget.progress.currentLevel,
      location: 'fail_offer',
      type: IapService.failOfferPack.enumKey,
      productId: IapService.failOfferPack.productId,
    );
  }

  Future<void> _buy() async {
    if (_buying) return;
    setState(() => _buying = true);
    final ok = await IapService.buyBundlePack(
      pack: IapService.failOfferPack,
      progress: widget.progress,
      location: 'fail_offer',
    );
    if (!mounted) return;
    setState(() => _buying = false);
    Navigator.of(context).pop(ok);
  }

  @override
  Widget build(BuildContext context) {
    final pack = IapService.failOfferPack;
    final cardW = ux(context, 880).clamp(310.0, 420.0);

    return ValueListenableBuilder<int>(
      valueListenable: IapService.pricesRevision,
      builder: (context, _, _) {
        final price =
            IapService.priceLabelFor(pack.productId, pack.fallbackPrice);
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: SizedBox(
            width: cardW,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  padding: EdgeInsets.fromLTRB(
                    ux(context, 36),
                    ux(context, 48),
                    ux(context, 36),
                    ux(context, 38),
                  ),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFFFF6DE), Color(0xFFF3D299)],
                    ),
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(
                      color: const Color(0xFFFFC12A),
                      width: 4,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x88000000),
                        blurRadius: 18,
                        offset: Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const UnitySdfText(
                        'Fail Offer!',
                        unityFontSize: 56,
                        material: UnityTextMaterial.ctaYellow,
                      ),
                      SizedBox(height: ux(context, 18)),
                      SizedBox(
                        height: ux(context, 250).clamp(100.0, 136.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _CoinPileReward(
                              asset: pack.coinAsset!,
                              coins: pack.coins,
                            ),
                            SizedBox(width: ux(context, 14)),
                            Expanded(
                              child: _BoostersCluster(
                                countEach: pack.boosterEachCount,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: ux(context, 28)),
                      _ShopPriceButton(
                        key: const ValueKey('fail_offer_buy_btn'),
                        label: _buying ? '...' : price,
                        disabled: _buying,
                        width: 340,
                        height: 112,
                        unityFontSize: 48,
                        onTap: _buy,
                      ),
                    ],
                  ),
                ),
                Positioned(
                  top: -12,
                  right: -12,
                  child: GestureDetector(
                    key: const ValueKey('fail_offer_close_btn'),
                    onTap: () => Navigator.of(context).pop(false),
                    child: SizedBox(
                      width: 40,
                      height: 40,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Image.asset('assets/images/Button_Red.png'),
                          const UnitySdfText(
                            'X',
                            unityFontSize: 34,
                            material: UnityTextMaterial.ctaRed,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

Future<bool> showFailOfferDialog(
  BuildContext context, {
  required PlayerProgressService progress,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (_) => FailOfferDialog(progress: progress),
  );
  return result == true;
}
