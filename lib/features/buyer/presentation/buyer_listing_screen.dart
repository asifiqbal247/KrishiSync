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
import '../../../shared/domain/crop_catalog.dart';
import '../../../shared/utils/geo.dart';
import '../../../shared/widgets/ks_app_bar.dart';
import '../../../shared/widgets/ks_hero.dart';
import '../../../shared/widgets/ks_blocks.dart';
import '../../../shared/widgets/ks_button.dart';
import '../../../shared/widgets/ks_cards.dart';
import '../../../shared/widgets/ks_list_item.dart';
import '../../../shared/widgets/ks_net_image.dart';
import '../../../shared/widgets/ks_photo_gallery.dart';
import '../../auth/presentation/profile_gate.dart';
import '../../farmer/presentation/listing_widgets.dart';
import '../../../shared/widgets/ks_pill.dart';
import '../../auth/data/user_repository.dart';
import '../../auth/domain/app_user.dart';
import '../../farmer/data/listing_repository.dart';
import 'buyer_common.dart';
import '../../../shared/data/trade_stats_repository.dart';

/// 75 Crop Details for buyers (Figma 292:2483), with sticky CTA bar.
/// Rows shown only when backed by real data.
class BuyerListingScreen extends ConsumerWidget {
  const BuyerListingScreen({super.key, required this.listingId});
  final String listingId;

  /// Figma hero photo height (full-bleed, square corners).
  static const _heroH = 312.0;
  static const _ctaBarH = 72.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final async = ref.watch(listingProvider(listingId));
    final me = ref.watch(currentUserProvider).value;

    return Scaffold(
      backgroundColor: AppColors.bgPage,
      extendBodyBehindAppBar: true,
      appBar: KsAppBar(title: l.cropDetailsTitle, onImage: true),
      body: Stack(
        children: [
          async.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => Center(child: Text(l.errorGeneric)),
            data: (x) {
              if (x == null) return Center(child: Text(l.errorGeneric));
              final market = ref.watch(marketPriceProvider(x.cropKey)).value;
              final farmer = ref.watch(userByIdProvider(x.farmerId)).value;
              final similar =
                  (ref.watch(similarListingsProvider(x.cropKey)).value ??
                          const [])
                      .where((s) => s.id != x.id)
                      .toList();
              final km = distanceKm(me?.location.geo, x.pickup.geo);
              final place = placeOf(context, x);
              final fair =
                  market != null &&
                  x.pricePerKg >= market.min &&
                  x.pricePerKg <= market.max;

              return Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                      children: [
                        KsHeroPhoto(
                          figmaHeight: _heroH,
                          image: KsPhotoGallery(photos: listingPhotos(x)),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.screen,
                            KsHeroPhoto.gap,
                            AppSpacing.screen,
                            0,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                l.cropWithGrade(x.cropName(lang), x.grade),
                                style: AppTypography.headingBold22.normal,
                              ),
                              const SizedBox(height: AppSpacing.block),
                              Text(
                                l.priceLine(Fmt.number(context, x.pricePerKg)),
                                style: AppTypography.h1.normal,
                              ),
                              if (market != null) ...[
                                const SizedBox(height: AppSpacing.block),
                                Text(
                                  fair
                                      ? l.marketRangeFair(
                                          Fmt.number(context, market.min),
                                          Fmt.number(context, market.max),
                                        )
                                      : l.marketRangeOnly(
                                          Fmt.number(context, market.min),
                                          Fmt.number(context, market.max),
                                        ),
                                  style: AppTypography.bodySmallEmphasis.normal
                                      .withColor(AppColors.textSecondary),
                                ),
                              ],
                              const SizedBox(height: AppSpacing.block),
                              Wrap(
                                spacing: AppSpacing.sm,
                                runSpacing: AppSpacing.sm,
                                children: [
                                  KsPill(
                                    label: l.gradeLabel(x.grade),
                                    selected: false,
                                  ),
                                  KsPill(
                                    label: l.qtyAvailable(
                                      Fmt.number(context, x.availableKg),
                                    ),
                                    selected: false,
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.block),
                              KsInfoCard(
                                rows: [
                                  (
                                    l.fieldAvailable,
                                    qtyText(context, x.availableKg),
                                  ),
                                  (
                                    l.fieldAvailability,
                                    l.availableFromDate(
                                      Fmt.date(context, x.availableFrom),
                                    ),
                                  ),
                                  (
                                    l.fieldLocation,
                                    km == null
                                        ? place
                                        : l.placeWithKm(
                                            place,
                                            Fmt.number(context, km.round()),
                                          ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.block),
                              KsSectionHeader(title: l.sectionFarmer),
                              const SizedBox(height: AppSpacing.block),
                              KsListItem(
                                thumb: KsNetImage(
                                  url: farmer?.photoUrl ?? x.farmerPhotoUrl,
                                  fallbackAsset: AppUi.avatarFarmer,
                                  verified: farmer?.isVerified ?? false,
                                ),
                                title: x.farmerName,
                                subtitle: l.farmerCardSub(
                                  (farmer?.isVerified ?? false)
                                      ? l.verifiedDot
                                      : '',
                                  farmer == null || farmer.ratingCount == 0
                                      ? l.notAvailable
                                      : Fmt.number(
                                          context,
                                          farmer.ratingAvg,
                                          decimals: 1,
                                        ),
                                  Fmt.digits(
                                    context,
                                    '${ref.watch(tradeStatsProvider(x.farmerId)).value?.done ?? 0}',
                                  ),
                                ),
                                trailingText: l.profileLink,
                                onTap: () => context.push(
                                  Routes.buyerFarmer(x.farmerId),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.block),
                              KsSectionHeader(title: l.sectionDelivery),
                              const SizedBox(height: AppSpacing.block),
                              KsInfoCard(
                                rows: [(l.fieldPayment, l.safePayment)],
                              ),
                              if (similar.isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.block),
                                KsSectionHeader(title: l.similarCrops),
                                const SizedBox(height: AppSpacing.block),
                                KsCarousel(
                                  children: [
                                    for (final s in similar)
                                      KsMiniCard(
                                        image: KsNetImage(
                                          url: s.photo,
                                          fallbackAsset: CropCatalog.imageFor(
                                            s.cropKey,
                                          ),
                                        ),
                                        title: l.cropWithGrade(
                                          s.cropName(lang),
                                          s.grade,
                                        ),
                                        line2: l.pricePerKg(
                                          Fmt.taka(context, s.pricePerKg),
                                        ),
                                        line3: placeOf(context, s),
                                        onTap: () => context.pushReplacement(
                                          Routes.buyerListing(s.id),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Sticky CTA Bar (292:2563) — buyers only (farmers browse 28).
                  if (me?.role == UserRole.buyer)
                    Container(
                      height: _ctaBarH + MediaQuery.of(context).padding.bottom,
                      padding: EdgeInsets.fromLTRB(
                        AppSpacing.screen,
                        AppSpacing.md,
                        AppSpacing.screen,
                        AppSpacing.md + MediaQuery.of(context).padding.bottom,
                      ),
                      decoration: const BoxDecoration(
                        color: AppColors.bgCard,
                        border: Border(
                          top: BorderSide(color: AppColors.borderDefault),
                        ),
                      ),
                      child: Row(
                        children: [
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l.pricePerKg(Fmt.taka(context, x.pricePerKg)),
                                style: AppTypography.labelButton.normal
                                    .copyWith(fontWeight: FontWeight.w700),
                              ),
                              Text(
                                l.qtyAvailable(
                                  Fmt.number(context, x.availableKg),
                                ),
                                style: AppTypography.labelSmall.normal.copyWith(
                                  fontWeight: FontWeight.w400,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: KsButton.secondary(
                              label: l.makeOffer,
                              compact: true,
                              onPressed: () => pushGated(
                                context,
                                Routes.makeOffer(x.id),
                                ProfileNeed.offer,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: KsButton(
                              label: l.placeOrder,
                              compact: true,
                              onPressed: () => pushGated(
                                context,
                                Routes.placeOrder(x.id),
                                ProfileNeed.order,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
          const KsHeroShade(),
        ],
      ),
    );
  }
}
