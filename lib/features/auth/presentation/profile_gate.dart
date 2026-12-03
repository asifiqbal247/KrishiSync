import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ks_app_bar.dart';
import '../../../shared/widgets/ks_states.dart';
import '../data/user_repository.dart';
import '../domain/app_user.dart';

/// A new user may look around the whole app right after login. The main
/// actions (sell a crop, offer / order / post a demand, take a load) need a
/// complete profile first: name + address, and for a transporter a vehicle.
/// (Owner's request, 2026-12-03; not in Figma, built from the 41 Empty State.)
bool profileReady(AppUser? me) =>
    me != null &&
    me.profileComplete &&
    (me.role != UserRole.transporter || me.vehicle != null);

/// Use before an action button does its work: returns true when the profile
/// is complete, otherwise opens [CompleteProfileScreen] and returns false.
bool ensureProfile(BuildContext context, AppUser? me) {
  if (profileReady(me)) return true;
  context.push(Routes.completeProfile);
  return false;
}

/// The message + button shown instead of an action that needs a profile.
class CompleteProfileScreen extends ConsumerWidget {
  const CompleteProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final me = ref.watch(currentUserProvider).value;
    // Name / address first; a transporter's vehicle comes after that.
    final vehicleOnly = me != null && me.profileComplete;
    return Scaffold(
      backgroundColor: AppColors.bgPage,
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
