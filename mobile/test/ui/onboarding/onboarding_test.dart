import 'dart:async';

import 'package:butine/data/repositories/user_repository.dart';
import 'package:butine/ui/core/components.dart';
import 'package:butine/ui/core/theme.dart';
import 'package:butine/ui/drawer/new_drawer_screen.dart';
import 'package:butine/ui/onboarding/onboarding_screen.dart';
import 'package:butine/ui/onboarding/onboarding_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../drawer/new_drawer_test.dart' show FakeDrawerRepository;

/// Fails [failures] times, then registers. While [hold] is not completed,
/// register waits on it.
class FakeUserRepository implements UserRepository {
  FakeUserRepository({this.failures = 0, this.hold});

  int failures;
  Completer<void>? hold;
  int calls = 0;

  @override
  String? userId;

  @override
  Future<void> load() async {}

  @override
  Future<void> register() async {
    calls++;
    await hold?.future;
    if (failures-- > 0) throw http.ClientException('offline');
    userId = 'u-1';
  }
}

Future<void> pumpOnboarding(
  WidgetTester tester,
  UserRepository users, {
  ThemeData? theme,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme ?? lightTheme,
      home: OnboardingScreen(
        viewModel: OnboardingViewModel(users),
        drawers: FakeDrawerRepository(),
      ),
    ),
  );
}

void main() {
  test(
    'view model keeps the error, then clears it on a successful retry',
    () async {
      final users = FakeUserRepository(failures: 1);
      final vm = OnboardingViewModel(users);

      await vm.register();
      expect(vm.error, isNotNull);

      await vm.register();
      expect(vm.error, isNull);
      expect(users.userId, 'u-1');
    },
  );

  testWidgets('presents Butine, which reads arXiv and only arXiv', (
    tester,
  ) async {
    await pumpOnboarding(tester, FakeUserRepository());

    expect(find.bySemanticsLabel('Butine'), findsOneWidget);
    expect(find.text("It's sorted.\nYou missed nothing."), findsOneWidget);
    expect(
      find.text(
        'Butine reads arXiv every day and keeps the papers that match what '
        'you follow.',
      ),
      findsOneWidget,
    );
    for (final (title, line) in [
      ('Every morning', 'The latest papers, read for you.'),
      ('One drawer, one topic', 'Described in a few words.'),
      ('Only what matches', 'Open, read, close.'),
    ]) {
      expect(find.text(title), findsOneWidget);
      expect(find.text(line), findsOneWidget);
    }
    expect(find.textContaining('bioRxiv'), findsNothing);
  });

  testWidgets('the logo follows the theme', (tester) async {
    String logo() =>
        ((tester.widget<Image>(find.byType(Image)).image) as AssetImage)
            .assetName;

    await pumpOnboarding(tester, FakeUserRepository());
    expect(logo(), contains('anthracite'));

    await pumpOnboarding(tester, FakeUserRepository(), theme: darkTheme);
    await tester.pumpAndSettle(); // the theme change is animated
    expect(logo(), contains('inverse'));
  });

  testWidgets('registers and opens the drawer creation', (tester) async {
    final users = FakeUserRepository();
    await pumpOnboarding(tester, users);

    await tester.tap(find.text('Create my first drawer'));
    await tester.pumpAndSettle();

    expect(users.calls, 1);
    expect(find.byType(NewDrawerScreen), findsOneWidget);
  });

  testWidgets('registering: the button waits, named Creating', (tester) async {
    final hold = Completer<void>();
    final users = FakeUserRepository(hold: hold);
    await pumpOnboarding(tester, users);

    await tester.tap(find.text('Create my first drawer'));
    await tester.pump();

    expect(find.text('Create my first drawer'), findsNothing);
    expect(find.bySemanticsLabel('Creating'), findsOneWidget);
    await tester.tap(find.byType(ButineButton));
    await tester.pump();
    expect(users.calls, 1);

    hold.complete();
    await tester.pumpAndSettle();
    expect(find.byType(NewDrawerScreen), findsOneWidget);
  });

  testWidgets('network error: a message and a working Retry', (tester) async {
    final users = FakeUserRepository(failures: 1);
    await pumpOnboarding(tester, users);

    await tester.tap(find.text('Create my first drawer'));
    await tester.pumpAndSettle();
    expect(
      find.text('Could not reach Butine. Check your connection and try again.'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.wifi_off), findsOneWidget);
    expect(find.byType(NewDrawerScreen), findsNothing);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(users.calls, 2);
    expect(find.byType(NewDrawerScreen), findsOneWidget);
  });

  for (final (name, theme) in [('light', lightTheme), ('dark', darkTheme)]) {
    testWidgets('readable in the $name theme', (tester) async {
      await pumpOnboarding(tester, FakeUserRepository(), theme: theme);
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    });
  }
}
