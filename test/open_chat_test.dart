import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:krishisync/features/auth/data/user_repository.dart';
import 'package:krishisync/features/auth/domain/app_user.dart';
import 'package:krishisync/features/chat/data/chat_repository.dart';
import 'package:krishisync/features/chat/presentation/chat_screens.dart';
import 'package:krishisync/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Regression (2026-12-04): the "message" button did nothing when the other
/// person's profile was not already loaded on the screen, because the code
/// waited on a paused provider. It must open the chat every time.

class _Db implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Chats extends ChatRepository {
  _Chats() : super(_Db());
  final opened = <String>[];

  @override
  Future<String> open(AppUser me, AppUser other) async {
    opened.add('${me.uid}>${other.uid}');
    return ChatRepository.idFor(me.uid, other.uid);
  }
}

class _Users implements UserRepository {
  _Users({this.missing = false});
  final bool missing;

  @override
  Stream<AppUser?> watchUser(String uid) async* {
    // The document arrives a little later, then the stream stays open.
    await Future<void>.delayed(const Duration(milliseconds: 20));
    yield missing ? null : AppUser(uid: uid, phone: '1', name: 'User $uid');
    await Completer<void>().future;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  Future<_Chats> pumpApp(WidgetTester t, {bool missing = false}) async {
    final chats = _Chats();
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          // Like a screen that does NOT show the other person's profile.
          builder: (_, _) => Consumer(
            builder: (context, ref, _) => Scaffold(
              body: TextButton(
                onPressed: () => openChatWith(context, ref, 'sakib'),
                child: const Text('message'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/messages/:id',
          builder: (_, s) => Text('chat ${s.pathParameters['id']}'),
        ),
      ],
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(_Users(missing: missing)),
          chatRepositoryProvider.overrideWithValue(chats),
          currentUserProvider.overrideWith(
            (_) => Stream.value(const AppUser(uid: 'asif', phone: '2')),
          ),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            ref.watch(currentUserProvider); // the app always has this loaded
            return MaterialApp.router(
              routerConfig: router,
              locale: const Locale('en'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: const [Locale('en')],
            );
          },
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 50));
    return chats;
  }

  testWidgets('the message button opens the chat', (t) async {
    final chats = await pumpApp(t);
    await t.tap(find.text('message'));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(chats.opened, ['asif>sakib']);
    expect(find.text('chat asif_sakib'), findsOneWidget);
  });

  testWidgets('a missing person shows a message instead of nothing', (t) async {
    final chats = await pumpApp(t, missing: true);
    await t.tap(find.text('message'));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(chats.opened, isEmpty);
    expect(find.text('chat asif_sakib'), findsNothing);
    expect(
      find.text(lookupAppLocalizations(const Locale('en')).errorGeneric),
      findsOneWidget,
    );
    // Let the toast finish.
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
  });
}
