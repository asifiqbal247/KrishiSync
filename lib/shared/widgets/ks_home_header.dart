import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_assets.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/l10n/formatters.dart';
import '../../features/trade/data/trade_repository.dart';
import '../../l10n/app_localizations.dart';
import 'app_icon.dart';
import 'ks_verified.dart';

/// HF/Home Header (292:37): h 76, px 16, gap 10. Greeting Regular 14, name
/// Bold 20, 20px brand bell / chat in 40px tap areas, 40px avatar.
/// Farmer Home (292:2171, owner's Figma edit 2026-12-07): the header sits on
/// the page colour and the bell / chat have no circle behind them. Used for
/// every role's home so the headers stay alike.
class KsHomeHeader extends StatelessWidget implements PreferredSizeWidget {
  const KsHomeHeader({
    super.key,
    required this.name,
    this.photoUrl,
    this.fallbackAvatar = AppUi.avatarFarmer,
    this.verified = false,
    required this.onBell,
    required this.onChat,
    required this.onAvatar,
  });

  final String name;
  final String? photoUrl;
  final String fallbackAvatar;

  /// Shows the verified tick on the avatar.
  final bool verified;
  final VoidCallback onBell;
  final VoidCallback onChat;
  final VoidCallback onAvatar;

  static const _height = 76.0;
  static const _circle = 40.0;
  static const _icon = 20.0;
  static const _gap = 10.0;
  static const _tickOffset = -2.0;

  /// Unread count badge on the bell: min 18 round, 2px ring, "9+" max.
  static const _badge = 18.0;
  static const _badgeRing = 2.0;
  static const _badgeOffset = -4.0;
  static const _badgeMax = 9;

  @override
  Size get preferredSize => const Size.fromHeight(_height);

  static String greeting(AppLocalizations l, DateTime now) {
    final h = now.hour;
    if (h >= 5 && h < 12) return l.greetingMorning;
    if (h >= 12 && h < 17) return l.greetingAfternoon;
    return l.greetingEvening;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Material(
      color: AppColors.bgPage,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: _height,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(greeting(l, DateTime.now()),
                          style: AppTypography.bodyMedium.normal),
                      const SizedBox(height: AppSpacing.s2xs),
                      Text(name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.headingBold20.normal),
                    ],
                  ),
                ),
                const SizedBox(width: _gap),
                Consumer(
                  builder: (context, ref, _) => _bell(
                    context,
                    ref.watch(unreadNotificationCountProvider),
                  ),
                ),
                const SizedBox(width: _gap),
                _circleIcon(AppIcons.chat, onChat),
                const SizedBox(width: _gap),
                GestureDetector(
                  onTap: onAvatar,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      ClipOval(
                        child: SizedBox.square(
                          dimension: _circle,
                          child: photoUrl == null
                              ? Image.asset(fallbackAvatar, fit: BoxFit.cover)
                              : CachedNetworkImage(
                                  imageUrl: photoUrl!,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, _, _) =>
                                      Image.asset(fallbackAvatar),
                                ),
                        ),
                      ),
                      if (verified)
                        const Positioned(
                          right: _tickOffset,
                          bottom: _tickOffset,
                          child: KsVerifiedTick(
                            size: KsVerifiedTick.photoSize,
                            ring: true,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Bell with the unread count (hidden at 0).
  Widget _bell(BuildContext context, int unread) => Semantics(
        label: unread > 0
            ? AppLocalizations.of(context).unreadNotifications(unread)
            : null,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            _circleIcon(AppIcons.bell, onBell),
            if (unread > 0)
              Positioned(
                top: _badgeOffset,
                right: _badgeOffset,
                child: IgnorePointer(
                  child: Container(
                    constraints: const BoxConstraints(
                      minWidth: _badge + _badgeRing * 2,
                      minHeight: _badge + _badgeRing * 2,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs + _badgeRing,
                    ),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.countBadge,
                      borderRadius: BorderRadius.circular(AppRadius.full),
                      border: Border.all(
                        color: AppColors.bgPage,
                        width: _badgeRing,
                      ),
                    ),
                    child: Text(
                      unread > _badgeMax
                          ? Fmt.digits(context, '$_badgeMax+')
                          : Fmt.digits(context, '$unread'),
                      style: AppTypography.labelSmall.normal
                          .withColor(AppColors.countBadgeText),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );

  Widget _circleIcon(String asset, VoidCallback onTap) => Material(
        type: MaterialType.transparency,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox.square(
            dimension: _circle,
            child: Center(
              child: AppIcon(asset, size: _icon, color: AppColors.iconBrand),
            ),
          ),
        ),
      );
}
