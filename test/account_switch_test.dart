import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:krishisync/features/auth/data/auth_repository.dart';
import 'package:krishisync/features/auth/data/user_repository.dart';
import 'package:krishisync/features/auth/domain/app_user.dart';
import 'package:krishisync/features/farmer/data/listing_repository.dart';
import 'package:krishisync/features/farmer/domain/listing.dart';

/// Signing out of one account and into another on the same phone must never
/// show the first person's profile or listings to the second person.

class _FakeUser implements User {
  _FakeUser(this.uid, this.phoneNumber);
  @override
  final String uid;
  @override
  final String? phoneNumber;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeAuth implements AuthRepository {
  final _c = StreamController<User?>.broadcast();
  User? _current;

  void signIn(String uid) => _c.add(_current = _FakeUser(uid, '+88$uid'));

  @override
  Stream<User?> authStateChanges() => _c.stream;
  @override
  User? get currentUser => _current;
  @override
  Future<void> signOut() async => _c.add(_current = null);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// users/{uid} documents kept in memory; a new uid has no document until
/// [ensureUserDoc] makes an empty one (as on first login).
class _FakeUsers implements UserRepository {
  final docs = <String, AppUser>{};
  final _changed = StreamController<String>.broadcast();

  void put(AppUser u) {
    docs[u.uid] = u;
    _changed.add(u.uid);
  }

  @override
  Stream<AppUser?> watchUser(String uid) async* {
    // The real document arrives a little later (network).
    await Future<void>.delayed(const Duration(milliseconds: 20));
    yield docs[uid];
    await for (final id in _changed.stream) {
      if (id == uid) yield docs[uid];
    }
  }

  @override
  Future<void> ensureUserDoc({
    required String uid,
    required String phone,
    required String language,
  }) async {
    if (!docs.containsKey(uid)) put(AppUser(uid: uid, phone: phone));
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeListings implements ListingRepository {
  final asked = <String>[];

  @override
  Stream<List<Listing>> watchMine(String farmerId) async* {
    asked.add(farmerId);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    yield const [];
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  test('a new account never sees the previous account', () async {
    final auth = _FakeAuth();
    final users = _FakeUsers()
      ..docs['old'] = const AppUser(
        uid: 'old',
        phone: '+8801700000001',
        role: UserRole.farmer,
        name: 'Old Farmer',
        ratingAvg: 4.5,
        ratingCount: 12,
      );
    final listings = _FakeListings();
    final c = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        userRepositoryProvider.overrideWithValue(users),
        listingRepositoryProvider.overrideWithValue(listings),
      ],
    );
    addTearDown(c.dispose);

    // What a screen would show: (signed-in uid, profile uid, profile name).
    final seen = <(String?, String?, String?)>[];
    void record() {
      final me = c.read(currentUserProvider);
      // Screens behind the router only show a profile that is not loading.
      if (me.isLoading) return;
      seen.add((auth.currentUser?.uid, me.value?.uid, me.value?.name));
    }

    c.listen(authStateProvider, (_, _) => record(), fireImmediately: true);
    c.listen(currentUserProvider, (_, _) => record(), fireImmediately: true);
    c.listen(myListingsProvider, (_, _) {}, fireImmediately: true);

    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 100));

    // 1. The old farmer is signed in.
    auth.signIn('old');
    await settle();
    expect(c.read(currentUserProvider).value?.name, 'Old Farmer');

    // 2. Log out, then a brand-new number signs in on the same phone.
    await auth.signOut();
    await settle();
    expect(c.read(currentUserProvider).value, isNull);

    auth.signIn('new');
    await settle();
    // First login: no document yet, so the app creates an empty one.
    expect(c.read(currentUserProvider).value, isNull);
    await users.ensureUserDoc(uid: 'new', phone: '+88new', language: 'bn');
    await settle();

    final me = c.read(currentUserProvider).value!;
    expect(me.uid, 'new');
    expect(me.name, '');
    expect(me.role, isNull);
    expect(me.ratingCount, 0);
    expect(me.profileComplete, isFalse);

    // Nothing shown while "new" was signed in belonged to "old".
    for (final (authUid, profileUid, name) in seen) {
      if (authUid == 'new') {
        expect(profileUid, anyOf(isNull, 'new'), reason: 'seen: $seen');
        expect(name, anyOf(isNull, ''), reason: 'seen: $seen');
      }
    }
    // Listings: once "new" is signed in, only the new uid is asked for.
    // ("old" may be asked again for a moment while "old" is signing out.)
    expect(listings.asked.toSet(), {'old', 'new'});
    expect(listings.asked.last, 'new');
    expect(
      listings.asked.sublist(listings.asked.indexOf('new')),
      everyElement('new'),
    );
  });
}
