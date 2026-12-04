import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:krishisync/app/router.dart';
import 'package:krishisync/core/l10n/formatters.dart';
import 'package:krishisync/features/auth/domain/app_user.dart';
import 'package:krishisync/features/auth/presentation/phone_auth_controller.dart';
import 'package:krishisync/features/chat/data/chat_repository.dart';
import 'package:krishisync/features/trade/data/trade_repository.dart';
import 'package:krishisync/features/trade/domain/trade_models.dart';
import 'package:krishisync/features/trade/presentation/notifications_screen.dart';
import 'package:krishisync/shared/utils/geo.dart';

/// Unit tests for the app's small rules: prices, distance, phone numbers,
/// digits, chat ids, notification links and profile checks.
void main() {
  group('truck fare estimate', () {
    test('no map pin: flat 1500', () {
      expect(TradeRepository.estimateFare(null), 1500);
    });

    test('1500 + 20 per km, rounded to 100', () {
      expect(TradeRepository.estimateFare(0), 1500);
      expect(TradeRepository.estimateFare(10), 1700);
      expect(TradeRepository.estimateFare(52), 2500); // 2540 -> 2500
      expect(TradeRepository.estimateFare(53), 2600); // 2560 -> 2600
      expect(TradeRepository.estimateFare(250), 6500);
    });

    test('platform fee is 1%', () {
      expect(TradeRepository.platformFeePct, 1);
    });
  });

  group('distance (haversine)', () {
    const dhaka = GeoPoint(23.8103, 90.4125);
    const bogura = GeoPoint(24.8465, 89.3773);

    test('missing point gives no distance', () {
      expect(distanceKm(null, dhaka), isNull);
      expect(distanceKm(dhaka, null), isNull);
    });

    test('same point is 0 km', () {
      expect(distanceKm(dhaka, dhaka), closeTo(0, 0.001));
    });

    test('Dhaka to Bogura is about 156 km in a straight line', () {
      expect(distanceKm(dhaka, bogura), closeTo(156, 4));
      // Same both ways.
      expect(distanceKm(bogura, dhaka), closeTo(distanceKm(dhaka, bogura)!, 0.001));
    });
  });

  group('Bangladesh phone numbers', () {
    test('accepted forms become 01XXXXXXXXX', () {
      for (final s in [
        '01712345678',
        '+8801712345678',
        '8801712345678',
        '01712-345678',
        '017 1234 5678',
        '০১৭১২৩৪৫৬৭৮',
      ]) {
        expect(BdPhone.normalizeLocal(s), '01712345678', reason: s);
      }
    });

    test('wrong numbers are refused', () {
      for (final s in ['', '0171234567', '017123456789', '01212345678', '+14155550100', 'abc']) {
        expect(BdPhone.normalizeLocal(s), isNull, reason: s);
      }
    });

    test('formats', () {
      expect(BdPhone.toE164('01712345678'), '+8801712345678');
      expect(BdPhone.pretty('01712345678'), '01712-345678');
    });
  });

  group('digits', () {
    test('Latin to Bangla and back', () {
      expect(Fmt.bnDigits('৳ 38/kg, 2026'), '৳ ৩৮/kg, ২০২৬');
      expect(Fmt.latinDigits('০১৭১২-৩৪৫৬৭৮'), '01712-345678');
      expect(Fmt.latinDigits(Fmt.bnDigits('0123456789')), '0123456789');
    });
  });

  group('chat', () {
    test('two people always get the same chat id', () {
      expect(ChatRepository.idFor('asif', 'sakib'), 'asif_sakib');
      expect(ChatRepository.idFor('sakib', 'asif'), 'asif_sakib');
    });
  });

  group('notification links', () {
    AppNotification n(String? link) => AppNotification(
      id: '1',
      type: 't',
      params: const {},
      link: link,
      read: false,
    );

    test('known links open the right page', () {
      expect(NotificationsScreen.routeFor(n('order:o1')), Routes.order('o1'));
      expect(NotificationsScreen.routeFor(n('offer:f1')), Routes.offer('f1'));
      expect(
        NotificationsScreen.routeFor(n('verify:u1')),
        Routes.moderatorVerifyUser('u1'),
      );
      expect(
        NotificationsScreen.routeFor(n('doc:u1_license')),
        Routes.tradeDoc('u1', 'license'),
      );
    });

    test('no link or an unknown link opens nothing', () {
      expect(NotificationsScreen.routeFor(n(null)), isNull);
      expect(NotificationsScreen.routeFor(n('nolink')), isNull);
      expect(NotificationsScreen.routeFor(n('strange:1')), isNull);
    });
  });

  group('user profile', () {
    const place = UserLocation(divisionId: '1', districtId: '2', upazilaId: '3');

    test('complete = name + address', () {
      expect(const AppUser(uid: 'u', phone: 'p').profileComplete, isFalse);
      expect(
        const AppUser(uid: 'u', phone: 'p', name: '  ', location: place).profileComplete,
        isFalse,
      );
      expect(
        const AppUser(uid: 'u', phone: 'p', name: 'Sakib', location: place).profileComplete,
        isTrue,
      );
    });

    test('the tick only after the moderator verifies', () {
      for (final v in VerificationStatus.values) {
        expect(
          AppUser(uid: 'u', phone: 'p', verification: v).isVerified,
          v == VerificationStatus.verified,
          reason: v.name,
        );
      }
    });

    test('a new account has no role', () {
      expect(const AppUser(uid: 'u', phone: 'p').hasRole, isFalse);
      expect(const AppUser(uid: 'u', phone: 'p', role: UserRole.buyer).hasRole, isTrue);
    });
  });
}
