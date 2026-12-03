import 'package:flutter_test/flutter_test.dart';
import 'package:krishisync/app/router.dart';
import 'package:krishisync/features/auth/domain/app_user.dart';
import 'package:krishisync/features/auth/presentation/profile_gate.dart';
import 'package:krishisync/features/transport/domain/delivery.dart';
import 'package:krishisync/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// A new user may look around; the main actions need a complete profile.
void main() {
  const place = UserLocation(divisionId: '1', districtId: '2', upazilaId: '3');

  AppUser user(UserRole role, {String name = '', bool located = false}) =>
      AppUser(
        uid: 'u',
        phone: '+8801700000000',
        role: role,
        name: name,
        location: located ? place : const UserLocation(),
      );

  group('profileReady', () {
    test('fresh accounts are not ready', () {
      expect(profileReady(null), isFalse);
      for (final r in UserRole.selfSelectable) {
        expect(profileReady(user(r)), isFalse);
        expect(profileReady(user(r, name: 'Sakib')), isFalse);
        expect(profileReady(user(r, located: true)), isFalse);
      }
    });

    test('farmer and buyer need name + address', () {
      expect(
        profileReady(user(UserRole.farmer, name: 'Sakib', located: true)),
        isTrue,
      );
      expect(
        profileReady(user(UserRole.buyer, name: 'Asad', located: true)),
        isTrue,
      );
    });

    test('a transporter also needs a vehicle', () {
      final noTruck = user(UserRole.transporter, name: 'Kamal', located: true);
      expect(profileReady(noTruck), isFalse);
      final withTruck = AppUser(
        uid: noTruck.uid,
        phone: noTruck.phone,
        role: noTruck.role,
        name: noTruck.name,
        location: noTruck.location,
        vehicle: Vehicle.fromMap(const {
          'type': 'truck',
          'plateNo': 'DHAKA-11',
          'capacityKg': 3000,
        }),
      );
      expect(profileReady(withTruck), isTrue);
    });
  });

  testWidgets('an incomplete profile gets the prompt on the same page', (
    t,
  ) async {
    late bool allowed;
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: const [Locale('en')],
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () => allowed = ensureProfile(
              c,
              user(UserRole.farmer),
              ProfileNeed.sell,
            ),
            child: const Text('sell'),
          ),
        ),
      ),
    );
    await t.tap(find.text('sell'));
    await t.pumpAndSettle();
    expect(allowed, isFalse);
    // Still on the page: the prompt sits on top of it.
    expect(find.text('sell'), findsOneWidget);
    expect(find.text('Complete your profile first'), findsOneWidget);
    expect(
      find.text('Add your name and address to list a crop for sale.'),
      findsOneWidget,
    );
    expect(find.text('Complete profile'), findsOneWidget);
    await t.tap(find.text('Later'));
    await t.pumpAndSettle();
    expect(find.text('Complete your profile first'), findsNothing);
  });

  group('Routes.needsProfile', () {
    test('main actions are gated', () {
      for (final loc in [
        Routes.farmerSell,
        Routes.makeOffer('abc'),
        '/buyer/order/abc',
        Routes.postDemand,
        Routes.newContract,
        Routes.trFareOffer('abc'),
      ]) {
        expect(Routes.needsProfile(loc), isTrue, reason: loc);
      }
    });

    test('looking around is not gated', () {
      for (final loc in [
        Routes.farmerHome,
        Routes.buyerHome,
        Routes.transporterHome,
        Routes.farmerListings,
        Routes.buyerSearch,
        Routes.buyerListing('abc'),
        Routes.marketPrices,
        Routes.trLoads,
        Routes.trLoad('abc'),
        Routes.notifications,
        Routes.editProfile,
        Routes.trVehicle,
        Routes.completeProfile,
        Routes.contracts,
        Routes.buyerDemands,
      ]) {
        expect(Routes.needsProfile(loc), isFalse, reason: loc);
      }
    });
  });
}
