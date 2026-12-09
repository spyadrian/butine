import 'dart:async';

import 'package:butine/data/api/butine_api.dart';
import 'package:butine/data/repositories/drawer_repository.dart';
import 'package:butine/ui/core/components.dart';
import 'package:butine/ui/core/drawer_icons.dart';
import 'package:butine/ui/core/theme.dart';
import 'package:butine/ui/drawer/new_drawer_screen.dart';
import 'package:butine/ui/drawer/new_drawer_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

/// Records what it creates and deletes, or throws [failure]; [list] returns [drawers].
/// While [hold] is not completed, create waits on it.
class FakeDrawerRepository implements DrawerRepository {
  FakeDrawerRepository({this.failure, this.drawers = const [], this.hold});

  Object? failure;
  Completer<void>? hold;
  List<DrawerOut> drawers;
  final created = <(String, String, String)>[];
  final deleted = <int>[];

  @override
  Future<void> delete(int id) async {
    if (failure != null) throw failure!;
    deleted.add(id);
    drawers = [...drawers]..removeWhere((d) => d.id == id);
  }

  @override
  Future<List<DrawerOut>> list() async {
    if (failure != null) throw failure!;
    return drawers;
  }

  @override
  Future<DrawerOut> create({
    required String name,
    required String icon,
    required String prompt,
  }) async {
    await hold?.future;
    if (failure != null) throw failure!;
    created.add((name, icon, prompt));
    return DrawerOut(
      id: created.length,
      name: name,
      icon: icon,
      prompt: prompt,
      createdAt: DateTime(2026, 11, 11),
      status: DrawerStatus.pending,
    );
  }
}

/// Opens the form over the feed, on a phone-sized screen.
Future<void> pumpNewDrawer(
  WidgetTester tester,
  DrawerRepository drawers, {
  ThemeData? theme,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme ?? lightTheme,
      initialRoute: '/new-drawer',
      routes: {
        '/': (_) => const Text('feed'),
        '/feed': (_) => const Text('feed'),
        '/new-drawer': (_) =>
            NewDrawerScreen(viewModel: NewDrawerViewModel(drawers)),
      },
    ),
  );
}

/// The fields have no visible label: a screen reader names them (then reads
/// their placeholder).
Finder field(String name) => find.bySemanticsLabel(RegExp('^$name\\b'));

Future<void> tapExample(WidgetTester tester, String example) async {
  await tester.ensureVisible(find.text(example));
  await tester.pumpAndSettle();
  await tester.tap(find.text(example));
  await tester.pump();
}

ButineButton createButton(WidgetTester tester) =>
    tester.widget<ButineButton>(find.byType(ButineButton));

bool createEnabled(WidgetTester tester) {
  final button = createButton(tester);
  return button.onPressed != null && !button.busy;
}

Future<void> fill(WidgetTester tester, String name, String prompt) async {
  await tester.enterText(field('Name'), name);
  await tester.enterText(field('Prompt'), prompt);
  await tester.pump();
}

void main() {
  group('validation', () {
    NewDrawerViewModel valid() => NewDrawerViewModel(FakeDrawerRepository())
      ..name = 'Batteries'
      ..prompt = 'Solid-state electrolytes';

    test('a name and a prompt are enough', () {
      final vm = valid();
      expect(vm.canSubmit, isTrue);
      expect(vm.icon, defaultDrawerIcon);
    });

    test('blank, or too long once trimmed, is invalid', () {
      expect((valid()..name = '   ').canSubmit, isFalse);
      expect((valid()..name = 'x' * 25).canSubmit, isFalse);
      expect((valid()..name = '  ${'x' * 24}  ').canSubmit, isTrue);
      expect((valid()..prompt = '\n').canSubmit, isFalse);
      expect((valid()..prompt = 'x' * 501).canSubmit, isFalse);
      expect((valid()..prompt = 'x' * 500).canSubmit, isTrue);
    });

    test('submit sends trimmed values and refuses invalid ones', () async {
      final drawers = FakeDrawerRepository();
      final vm = NewDrawerViewModel(drawers)
        ..name = ' Batteries '
        ..icon = 'bolt'
        ..prompt = ' Solid-state electrolytes\n';

      expect(await vm.submit(), isTrue);
      expect(drawers.created.single, (
        'Batteries',
        'bolt',
        'Solid-state electrolytes',
      ));

      expect(await (vm..name = '').submit(), isFalse);
      expect(drawers.created, hasLength(1));
    });

    test('once the plan limit is reached, it refuses to submit', () async {
      final vm =
          NewDrawerViewModel(
              FakeDrawerRepository(failure: const DrawerLimitReached()),
            )
            ..name = 'Batteries'
            ..prompt = 'Solid-state electrolytes';

      expect(await vm.submit(), isFalse);
      expect(vm.canSubmit, isFalse);
    });
  });

  group('the form', () {
    testWidgets('shows its title, a Close button, the icons and the examples', (
      tester,
    ) async {
      await pumpNewDrawer(tester, FakeDrawerRepository());

      expect(find.text('New drawer'), findsOneWidget);
      expect(find.bySemanticsLabel('Close'), findsOneWidget);
      for (final label in ['NAME', 'ICON', 'PROMPT', 'EXAMPLES']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      for (final id in drawerIcons.keys) {
        expect(find.byTooltip(id), findsOneWidget, reason: id);
      }
      expect(find.text('What should this drawer follow?'), findsOneWidget);
    });

    testWidgets('the example prompts are topics arXiv covers', (tester) async {
      await pumpNewDrawer(tester, FakeDrawerRepository());

      final labels = tester
          .widgetList<Pill>(find.byType(Pill))
          .map((pill) => pill.label);
      expect(labels, [
        'Solid-state battery electrolytes',
        'Quantum error correction codes',
        'Graph neural networks for molecules',
        'Exoplanet atmospheres with JWST',
      ]);
    });

    testWidgets('a tapped example fills the prompt', (tester) async {
      await pumpNewDrawer(tester, FakeDrawerRepository());

      await tapExample(tester, 'Quantum error correction codes');
      await tester.pump();

      final prompt = tester.widget<TextField>(
        find.descendant(of: field('Prompt'), matching: find.byType(TextField)),
      );
      expect(prompt.controller!.text, 'Quantum error correction codes');
    });

    testWidgets('the counters follow what is typed', (tester) async {
      await pumpNewDrawer(tester, FakeDrawerRepository());
      expect(find.text('0/24'), findsOneWidget);
      expect(find.text('0/500'), findsOneWidget);

      await tester.enterText(field('Name'), 'Batteries');
      await tapExample(tester, 'Solid-state battery electrolytes');
      await tester.pump();

      expect(find.text('9/24'), findsOneWidget);
      expect(find.text('32/500'), findsOneWidget);
    });

    testWidgets('the picked icon is announced as selected', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpNewDrawer(tester, FakeDrawerRepository());

      await tester.tap(find.byTooltip('bolt'));
      await tester.pump();

      expect(
        tester.getSemantics(find.byTooltip('bolt')),
        isSemantics(isSelected: true, isButton: true),
      );
      expect(
        tester.getSemantics(find.byTooltip(defaultDrawerIcon)),
        isSemantics(isSelected: false),
      );
      semantics.dispose();
    });

    testWidgets('Close goes back', (tester) async {
      await pumpNewDrawer(tester, FakeDrawerRepository());

      await tester.tap(find.bySemanticsLabel('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(NewDrawerScreen), findsNothing);
      expect(find.text('feed'), findsOneWidget);
    });

    testWidgets('the first drawer, with nothing behind it, has no Close', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          home: NewDrawerScreen(
            viewModel: NewDrawerViewModel(FakeDrawerRepository()),
          ),
        ),
      );
      expect(find.text('New drawer'), findsOneWidget);
      expect(find.bySemanticsLabel('Close'), findsNothing);
    });

    testWidgets('every icon is a tap target of at least 48 dp on a phone', (
      tester,
    ) async {
      await pumpNewDrawer(tester, FakeDrawerRepository());

      for (final id in drawerIcons.keys) {
        final size = tester.getSize(find.byTooltip(id));
        expect(size.width, greaterThanOrEqualTo(48), reason: id);
        expect(size.height, greaterThanOrEqualTo(48), reason: id);
      }
    });
  });

  group('states', () {
    testWidgets('empty: Create is disabled until both fields are filled', (
      tester,
    ) async {
      await pumpNewDrawer(tester, FakeDrawerRepository());
      expect(createEnabled(tester), isFalse);

      await tester.enterText(field('Name'), 'Batteries');
      await tester.pump();
      expect(createEnabled(tester), isFalse);

      await tapExample(tester, promptExamples.first);
      await tester.pump();
      expect(createEnabled(tester), isTrue);
    });

    testWidgets('creates the drawer with the picked icon, then opens the '
        'feed', (tester) async {
      final drawers = FakeDrawerRepository();
      await pumpNewDrawer(tester, drawers);

      await fill(tester, 'Batteries', 'Solid-state electrolytes');
      await tester.tap(find.byTooltip('bolt'));
      await tester.pump();
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(drawers.created.single, (
        'Batteries',
        'bolt',
        'Solid-state electrolytes',
      ));
      expect(find.text('feed'), findsOneWidget);
      expect(find.byType(NewDrawerScreen), findsNothing);
    });

    testWidgets('creating: a spinner named Creating, and the form is locked', (
      tester,
    ) async {
      final hold = Completer<void>();
      final drawers = FakeDrawerRepository(hold: hold);
      await pumpNewDrawer(tester, drawers);
      await fill(tester, 'Batteries', 'Solid-state electrolytes');

      await tester.tap(find.text('Create'));
      await tester.pump();

      expect(find.text('Create'), findsNothing);
      expect(find.bySemanticsLabel('Creating'), findsOneWidget);
      await tester.tap(find.byTooltip('bolt'), warnIfMissed: false);
      await tester.tap(find.byType(ButineButton));
      await tester.pump();

      hold.complete();
      await tester.pumpAndSettle();
      expect(drawers.created.single.$2, defaultDrawerIcon);
    });

    testWidgets('network error: says so, and Create tries again', (
      tester,
    ) async {
      final drawers = FakeDrawerRepository(
        failure: http.ClientException('offline'),
      );
      await pumpNewDrawer(tester, drawers);
      await fill(tester, 'Batteries', 'Solid-state electrolytes');

      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Could not reach Butine. Check your connection and try again.',
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.wifi_off), findsOneWidget);
      expect(createEnabled(tester), isTrue);

      drawers.failure = null;
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      expect(find.text('feed'), findsOneWidget);
    });

    testWidgets('plan limit reached: says so, and Create stays disabled', (
      tester,
    ) async {
      await pumpNewDrawer(
        tester,
        FakeDrawerRepository(failure: const DrawerLimitReached()),
      );
      await fill(tester, 'Second', 'More');

      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          "You've reached your plan's drawer limit. Delete a drawer to make "
          'room.',
        ),
        findsOneWidget,
      );
      expect(createEnabled(tester), isFalse);
      expect(find.byType(NewDrawerScreen), findsOneWidget);
    });
  });

  for (final (name, theme) in [('light', lightTheme), ('dark', darkTheme)]) {
    testWidgets('readable in the $name theme', (tester) async {
      await pumpNewDrawer(tester, FakeDrawerRepository(), theme: theme);
      await fill(tester, 'Batteries', 'Solid-state electrolytes');
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    });
  }
}
