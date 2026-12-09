import 'dart:io';

import 'package:butine/ui/core/theme.dart';
import 'package:butine/ui/settings/settings_screen.dart';
import 'package:butine/ui/settings/settings_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/repositories/user_repository_test.dart' show FakeDeviceStore;

void main() {
  /// Settings over another screen, in an app that follows the chosen theme
  /// like ButineApp does.
  Future<(SettingsViewModel, FakeDeviceStore)> pumpSettings(
    WidgetTester tester, {
    ThemeMode mode = ThemeMode.system,
  }) async {
    final store = FakeDeviceStore();
    final vm = SettingsViewModel(store, ValueNotifier(mode));
    await tester.pumpWidget(
      ValueListenableBuilder(
        valueListenable: vm.themeMode,
        builder: (context, mode, _) => MaterialApp(
          theme: lightTheme,
          darkTheme: darkTheme,
          themeMode: mode,
          initialRoute: '/settings',
          routes: {
            '/': (_) => const Text('feed'),
            '/settings': (_) => SettingsScreen(viewModel: vm),
          },
        ),
      ),
    );
    return (vm, store);
  }

  bool isSelected(WidgetTester tester, String segment) =>
      isSemantics(isSelected: true)
          .matches(tester.getSemantics(find.text(segment)), {});

  Brightness brightness(WidgetTester tester) =>
      Theme.of(tester.element(find.text('Settings'))).brightness;

  testWidgets('shows its title and goes back', (tester) async {
    await pumpSettings(tester);
    expect(find.text('Settings'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsNothing);
    expect(find.text('feed'), findsOneWidget);
  });

  testWidgets('System is picked by default', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpSettings(tester);

    expect(find.text('THEME'), findsOneWidget);
    expect(isSelected(tester, 'System'), isTrue);
    expect(isSelected(tester, 'Light'), isFalse);
    expect(isSelected(tester, 'Dark'), isFalse);
    semantics.dispose();
  });

  testWidgets('picking a theme applies it at once and keeps it', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final (vm, store) = await pumpSettings(tester);
    expect(brightness(tester), Brightness.light);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    expect(brightness(tester), Brightness.dark);
    expect(isSelected(tester, 'Dark'), isTrue);
    expect(isSelected(tester, 'System'), isFalse);
    expect(vm.themeMode.value, ThemeMode.dark);
    expect(store.themeModeSaved, ThemeMode.dark);

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(brightness(tester), Brightness.light);
    expect(store.themeModeSaved, ThemeMode.light);
    semantics.dispose();
  });

  testWidgets('shows the followed source and the app version', (tester) async {
    await pumpSettings(tester);
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(
      r'^version: ([^+\s]+)',
      multiLine: true,
    ).firstMatch(pubspec)!.group(1)!;

    expect(find.text('SOURCES'), findsOneWidget);
    expect(find.text('arXiv'), findsOneWidget);
    expect(find.text('Every day'), findsOneWidget);
    expect(find.textContaining('bioRxiv'), findsNothing);

    expect(find.text('ABOUT'), findsOneWidget);
    expect(find.text('Version'), findsOneWidget);
    expect(appVersion, version);
    expect(find.text(appVersion), findsOneWidget);
  });

  for (final (name, mode) in [
    ('light', ThemeMode.light),
    ('dark', ThemeMode.dark),
  ]) {
    testWidgets('readable in the $name theme', (tester) async {
      await pumpSettings(tester, mode: mode);
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    });
  }
}
