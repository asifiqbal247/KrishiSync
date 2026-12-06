import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_assets.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/app_icon.dart';
import '../../../shared/widgets/ks_app_bar.dart';
import '../../../shared/widgets/ks_button.dart';
import '../../../shared/widgets/ks_states.dart';
import '../data/user_repository.dart';
import '../domain/app_user.dart';

/// A new user may look around the whole app right after login. The main
/// actions (sell a crop, offer / order / post a demand, take a load) need a
/// complete profile first: name + address, and for a transporter a vehicle.
/// (Owner's request, 2026-12-03; not in Figma.)
bool profileReady(AppUser? me) =>
    me != null &&
    me.profileComplete &&
    (me.role != UserRole.transporter || me.vehicle != null);

/// What the user was about to do: picks the sentence in the prompt.
enum ProfileNeed { sell, commit, offer, order, demand, contract, load }

String _needText(AppLocalizations l, ProfileNeed n) => switch (n) {
      ProfileNeed.sell => l.gateSell,
      ProfileNeed.commit => l.gateCommit,
      ProfileNeed.offer => l.gateOffer,
      ProfileNeed.order => l.gateOrder,
      ProfileNeed.demand => l.gateDemand,
      ProfileNeed.contract => l.gateContract,
      ProfileNeed.load => l.gateLoad,
    };

/// Use before an action does its work: true when the profile is complete.
/// Otherwise a prompt slides up over the current page ("complete your
/// profile to …" + a button that opens Edit Profile) and this returns false.
bool ensureProfile(BuildContext context, AppUser? me, ProfileNeed need) {
  if (profileReady(me)) return true;
  showProfilePrompt(context, me, need);
  return false;
}

/// Opens [route] only when the signed-in user's profile is complete.
void pushGated(BuildContext context, String route, ProfileNeed need) {
  final me = ProviderScope.containerOf(context, listen: false)
      .read(currentUserProvider)
      .value;
  if (ensureProfile(context, me, need)) context.push(route);
}

/// The in-page prompt: icon, title, one sentence for this action, a primary
/// button to the profile (or the vehicle form when only the truck is
/// missing) and "later".
Future<void> showProfilePrompt(
  BuildContext context,
  AppUser? me,
  ProfileNeed need,
) {
  // Name / address first; a transporter's vehicle comes after that.
  final vehicleOnly = me != null && me.profileComplete;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.bgCard,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.x2l)),
    ),
    builder: (ctx) {
      final l = AppLocalizations.of(ctx);
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screen,
            AppSpacing.s2xl,
            AppSpacing.screen,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: _iconWrap,
                height: _iconWrap,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: AppColors.bgSubtle,
                  shape: BoxShape.circle,
                ),
                child: AppIcon(
                  vehicleOnly ? AppIcons.truck : AppIcons.profile,
                  size: _icon,
                  color: AppColors.iconBrand,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                vehicleOnly ? l.vehicleGateTitle : l.profileGateTitle,
                textAlign: TextAlign.center,
                style: AppTypography.headingBold20.normal,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                vehicleOnly ? l.vehicleNeeded : _needText(l, need),
                textAlign: TextAlign.center,
                style: AppTypography.bodyMedium.normal
                    .withColor(AppColors.textSecondary),
              ),
              const SizedBox(height: AppSpacing.s2xl),
              KsButton(
                label: vehicleOnly ? l.vehicleGateCta : l.profileGateCta,
                onPressed: () {
                  Navigator.pop(ctx);
                  context.push(
                    vehicleOnly ? Routes.trVehicle : Routes.editProfile,
                  );
                },
              ),
              const SizedBox(height: AppSpacing.sm),
              KsButton.text(
                label: l.updateLater,
                onPressed: () => Navigator.pop(ctx),
              ),
            ],
          ),
        ),
      );
    },
  );
}

const _iconWrap = 64.0;
const _icon = 30.0;

/// Fallback page for a gated screen opened without its button (e.g. from a
/// link): the same message as the prompt, as a full page.
class CompleteProfileScreen extends ConsumerWidget {
  const CompleteProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final me = ref.watch(currentUserProvider).value;
    final vehicleOnly = me != null && me.profileComplete;
    return Scaffold(
      backgroundColor: AppColors.bgCard,
      appBar: KsAppBar(
        title: vehicleOnly ? l.vehicleTitle : l.profileGateCta,
      ),
      body: KsEmptyState(
        title: vehicleOnly ? l.vehicleGateTitle : l.profileGateTitle,
        body: vehicleOnly ? l.vehicleNeeded : l.profileGateBody,
        ctaLabel: vehicleOnly ? l.vehicleGateCta : l.profileGateCta,
        onCta: () => context.pushReplacement(
          vehicleOnly ? Routes.trVehicle : Routes.editProfile,
        ),
      ),
    );
  }
}
