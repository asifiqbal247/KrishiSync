import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_assets.dart';
import '../../core/theme/app_colors.dart';
import '../../l10n/app_localizations.dart';
import 'app_icon.dart';

/// Small "verified" tick: brand circle, white check, white ring.
/// Shown on a person's picture once a moderator has verified their NID /
/// business papers (users/{uid}.verification == verified).
/// (No Figma for this; asked for by the owner, styled with the brand tokens.)
class KsVerifiedTick extends StatelessWidget {
  const KsVerifiedTick({super.key});

  static const size = 16.0;
  static const _icon = 9.0;
  static const _ring = 1.5;

  @override
  Widget build(BuildContext context) => Semantics(
        label: AppLocalizations.of(context).verifiedBadge,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.bgBrand,
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.textOnBrand, width: _ring),
          ),
          child: const AppIcon(
            AppIcons.check,
            size: _icon,
            color: AppColors.textOnBrand,
          ),
        ),
      );
}

/// A profile picture with the verified tick in its top-right corner.
/// With [verified] false it is just [child].
class KsVerifiedPhoto extends StatelessWidget {
  const KsVerifiedPhoto({
    super.key,
    required this.verified,
    required this.child,
  });

  final bool verified;
  final Widget child;

  static const _inset = 2.0;

  @override
  Widget build(BuildContext context) {
    if (!verified) return child;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        const Positioned(
          top: _inset,
          right: _inset,
          child: KsVerifiedTick(),
        ),
      ],
    );
  }
}
