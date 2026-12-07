import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/l10n/formatters.dart';
import '../../../core/theme/app_assets.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/data/market_price_repository.dart';
import '../../../shared/widgets/ks_blocks.dart';
import '../../../shared/widgets/ks_cards.dart';
import '../../../shared/widgets/ks_home_header.dart';
import '../../../shared/widgets/ks_search_bar.dart';
import '../../auth/data/user_repository.dart';
import '../../../shared/widgets/ks_list_item.dart';
import '../../auth/presentation/profile_gate.dart';
import '../../trade/data/trade_repository.dart';
import '../../trade/domain/trade_models.dart';
import '../data/listing_repository.dart';
import '../domain/listing.dart';

/// 15 Farmer Home (Figma 292:2169). Sections without data yet (offers,
/// orders, demands, payments) appear in later Parts when their data exists.
class FarmerHomeScreen extends ConsumerWidget {
  const FarmerHomeScreen({super.key, this.onOpenProfile});

  /// Avatar tap: open the Profile tab.
  final VoidCallback? onOpenProfile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final me = ref.watch(currentUserProvider).value;
    final listings = ref.watch(myListingsProvider).value ?? const <Listing>[];
    final running = listings
        .where(
          (x) =>
              x.status == ListingStatus.active ||
              x.status == ListingStatus.pending,
        )
        .length;
    final prices = ref.watch(marketPricesProvider).value ?? const [];
    final newOffers = (ref.watch(myOffersProvider).value ?? const [])
        .where((o) => o.status == OfferStatus.pending && o.lastBy == 'buyer')
        .toList();

    return Scaffold(
      backgroundColor: AppColors.bgPage,
      appBar: KsHomeHeader(
        name: me?.name ?? '',
        photoUrl: me?.photoUrl,
        verified: me?.isVerified ?? false,
        onBell: () => context.push(Routes.notifications),
        onChat: () => context.push(Routes.messages),
        onAvatar: () => onOpenProfile?.call(),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.contentTop,
          AppSpacing.screen,
          AppSpacing.s2xl,
        ),
        children: [
          KsSearchBar(
            hint: l.farmerSearchHint,
            readOnly: true,
            onTap: () => context.push(Routes.buyerSearch),
            onVoice: (w) => context.push(Routes.buyerSearch, extra: w),
          ),
          if (newOffers.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.block),
            KsListItem(
              highlighted: true,
              thumb: Image.asset(AppUi.tileBell, fit: BoxFit.cover),
              title: l.homeNewOffers(
                Fmt.digits(context, '${newOffers.length}'),
              ),
              subtitle: l.homeOffersSub(
                newOffers.first.cropName(
                  Localizations.localeOf(context).languageCode,
                ),
                Fmt.number(
                  context,
                  newOffers
                      .map((o) => o.pricePerKg)
                      .reduce((a, b) => a > b ? a : b),
                ),
              ),
              trailingText: l.homeSee,
              onTap: () =>
                  context.push(Routes.listingOffers(newOffers.first.listingId)),
            ),
          ],
          if (prices.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.block),
            KsSectionHeader(
              title: l.homeTodayPrices,
              actionLabel: l.commonSeeAll,
              onAction: () => context.push(Routes.marketPrices),
            ),
            const SizedBox(height: AppSpacing.block),
            KsCarousel(
              children: [
                for (final p in prices)
                  KsPriceCard(
                    price: p,
                    onTap: () => context.push(Routes.priceTrend(p.cropKey)),
                  ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.block),
          KsSectionHeader(title: l.homeWhatToDo),
          const SizedBox(height: AppSpacing.block),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: KsActionTile(
                  icon: AppIcons.actSell,
                  title: l.homeSellCrop,
                  hint: l.homeSellCropSub,
                  onTap: () =>
            pushGated(context, Routes.farmerSell, ProfileNeed.sell),
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: KsActionTile(
                  icon: AppIcons.actListings,
                  title: l.homeMyListings,
                  hint: l.homeMyListingsSub(Fmt.digits(context, '$running')),
                  onTap: () => context.push(Routes.farmerListings),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.block),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: KsActionTile(
                  icon: AppIcons.actDemand,
                  title: l.homeBuyerDemand,
                  hint: l.homeBuyerDemandSub,
                  onTap: () => context.push(Routes.buyerDemands),
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: KsActionTile(
                  icon: AppIcons.actPayments,
                  title: l.homePayments,
                  hint: l.homePaymentsSub(
                    Fmt.taka(context, () {
                      final now = DateTime.now();
                      return (ref.watch(myOrdersProvider).value ??
                              const <TradeOrder>[])
                          .where(
                            (o) =>
                                o.status != OrderStatus.cancelled &&
                                o.createdAt != null &&
                                o.createdAt!.year == now.year &&
                                o.createdAt!.month == now.month,
                          )
                          .fold<num>(0, (a, o) => a + o.cropTotal);
                    }()),
                  ),
                  onTap: () => context.push(Routes.payments),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.block),
          _BannerSlider(
            slides: [
              (
                l.homeBannerExportTitle,
                l.homeBannerExportSub,
                AppImages.port,
                Routes.globalBuyers,
              ),
              (
                l.bannerOppTitle,
                l.bannerOppSub,
                AppImages.chili,
                Routes.opportunities,
              ),
              (
                l.bannerPlanTitle,
                l.bannerPlanSub,
                AppImages.farmerField,
                Routes.planning,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.block),
          KsSectionHeader(
            title: l.homeTips,
            actionLabel: l.commonSeeAll,
            onAction: () => context.push(Routes.tips),
          ),
          const SizedBox(height: AppSpacing.block),
          SizedBox(
            height: _TipCard.height,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _TipCard(
                  image: AppUi.glyphTrendUp,
                  title: l.tipBetterPrice,
                  time: '1:05',
                  done: true,
                  onTap: () => context.push(Routes.tip(0)),
                ),
                const SizedBox(width: AppSpacing.md),
                _TipCard(
                  image: AppUi.tipClipboard,
                  title: l.tipPackaging,
                  time: '0:50',
                  onTap: () => context.push(Routes.tip(1)),
                ),
                const SizedBox(width: AppSpacing.md),
                _TipCard(
                  image: AppUi.tipStar,
                  title: l.tipGrading,
                  time: '1:20',
                  onTap: () => context.push(Routes.tip(2)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Banner Slider (292:108): muted fill, radius 12, h 140, p 16, Bold 17
/// title, Regular 13 sub, brand CTA pill, 96px image radius 14, then 3 dots
/// (active 18×6 brand, others 6×6 subtle). Slides: export (36), market
/// opportunities (34), production planning (35).
class _BannerSlider extends StatefulWidget {
  const _BannerSlider({required this.slides});

  /// (title, subtitle, image, route)
  final List<(String, String, String, String)> slides;

  @override
  State<_BannerSlider> createState() => _BannerSliderState();
}

class _BannerSliderState extends State<_BannerSlider> {
  /// Endless pager: starts far from 0 so it can always slide forward;
  /// the slide shown is page % slides.
  static const _start = 3000;
  int _page = 0;
  final _ctrl = PageController(initialPage: _start);
  int _abs = _start;
  Timer? _timer;

  /// Figma: "each slide changes to the next after 3s".
  static const _every = Duration(seconds: 3);
  static const _slide = Duration(milliseconds: 450);

  @override
  void initState() {
    super.initState();
    _restart();
  }

  /// (Re)starts the auto-slide; called again after a manual swipe so the
  /// new slide also stays 3 s.
  void _restart() {
    _timer?.cancel();
    _timer = Timer.periodic(_every, (_) {
      if (!mounted || !_ctrl.hasClients || widget.slides.length < 2) return;
      _ctrl.animateToPage(_abs + 1, duration: _slide, curve: Curves.easeInOut);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  static const _h = 140.0;
  static const _img = 96.0;
  static const _imgLeft = 216.0;
  static const _imgTop = 22.0;
  static const _imgRadius = 14.0;
  static const _ctaPx = 14.0;
  static const _ctaPy = 6.0;
  static const _dotH = 6.0;
  static const _dotW = 18.0;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Column(
      children: [
        SizedBox(
          height: _h,
          child: PageView.builder(
            controller: _ctrl,
            onPageChanged: (i) {
              _abs = i;
              setState(() => _page = i % widget.slides.length);
              _restart();
            },
            itemBuilder: (_, i) {
              final (title, sub, image, route) =
                  widget.slides[i % widget.slides.length];
              return GestureDetector(
                onTap: () => context.push(route),
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: AppColors.bgMuted,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                  child: Stack(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: _imgLeft - AppSpacing.lg * 2,
                              child: Text(
                                title,
                                style: AppTypography.bold17.normal,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            SizedBox(
                              width: _imgLeft - AppSpacing.lg * 2,
                              child: Text(
                                sub,
                                style: AppTypography.bodySmall.normal.withColor(
                                  AppColors.textSecondary,
                                ),
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: _ctaPx,
                                vertical: _ctaPy,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.bgBrand,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.xl,
                                ),
                              ),
                              child: Text(
                                l.homeSee,
                                style: AppTypography.caption.normal.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textOnBrand,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        left: _imgLeft,
                        top: _imgTop,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(_imgRadius),
                          child: Image.asset(
                            image,
                            width: _img,
                            height: _img,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < widget.slides.length; i++) ...[
              if (i > 0) const SizedBox(width: AppSpacing.label),
              Container(
                width: i == _page ? _dotW : _dotH,
                height: _dotH,
                decoration: BoxDecoration(
                  color: i == _page ? AppColors.bgBrand : AppColors.bgSubtle,
                  borderRadius: BorderRadius.circular(_dotH / 2),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// HF/Tip Cards (345:6251): 140 wide, white, #E0E0E0 border, radius 12,
/// p 12, gap 6; 116×64 thumb (radius 8, subtle or #F3F3F3 bg); SemiBold 14
/// title; Regular 12 "শুনুন · m:ss"; 20px check on the first (listened).
class _TipCard extends StatelessWidget {
  const _TipCard({
    required this.image,
    required this.title,
    required this.time,
    required this.onTap,
    this.done = false,
  });

  final String image;
  final String title;
  final String time;
  final VoidCallback onTap;
  final bool done;

  static const height = 168.0;
  static const _w = 140.0;
  static const _thumbH = 64.0;
  static const _check = 20.0;
  static const _checkInset = 7.0;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: _w,
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: AppColors.bgCard,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.cardBorder),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: _thumbH,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: done ? AppColors.bgSubtle : AppColors.tipThumbBg,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Image.asset(image, fit: BoxFit.contain),
                ),
                const SizedBox(height: AppSpacing.label),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyMediumStrong.normal,
                ),
                const SizedBox(height: AppSpacing.label),
                Text(
                  l.tipListen(Fmt.digits(context, time)),
                  style: AppTypography.caption.normal.withColor(
                    AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            if (done)
              Positioned(
                right: _checkInset - AppSpacing.md,
                top: _checkInset - AppSpacing.md,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(_check / 2),
                  child: Image.asset(
                    AppImages.dotActive,
                    width: _check,
                    height: _check,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
