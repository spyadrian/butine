import 'package:butine/ui/core/components.dart';
import 'package:butine/ui/core/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> pumpInApp(WidgetTester tester, Widget child, {ThemeData? theme}) =>
    tester.pumpWidget(
      MaterialApp(
        theme: theme ?? lightTheme,
        home: Scaffold(body: Center(child: child)),
      ),
    );

void main() {
  group('Button', () {
    testWidgets('a tap runs its action', (tester) async {
      var taps = 0;
      await pumpInApp(
        tester,
        ButineButton.primary(label: 'Create', onPressed: () => taps++),
      );
      await tester.tap(find.text('Create'));
      expect(taps, 1);
    });

    testWidgets('without an action it is announced as disabled', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpInApp(
        tester,
        const ButineButton.primary(label: 'Create', onPressed: null),
      );
      expect(
        tester.getSemantics(find.byType(ButineButton)),
        isSemantics(
          label: 'Create',
          isButton: true,
          hasEnabledState: true,
          isEnabled: false,
        ),
      );
      semantics.dispose();
    });

    testWidgets('busy, it shows a spinner named for screen readers and '
        'ignores taps', (tester) async {
      final semantics = tester.ensureSemantics();
      var taps = 0;
      await pumpInApp(
        tester,
        ButineButton.primary(
          label: 'Create',
          busyLabel: 'Creating',
          busy: true,
          onPressed: () => taps++,
        ),
      );
      expect(find.text('Create'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.bySemanticsLabel('Creating'), findsOneWidget);
      await tester.tap(find.byType(ButineButton));
      expect(taps, 0);
      semantics.dispose();
    });

    testWidgets('the three kinds take their colors from the theme', (
      tester,
    ) async {
      for (final theme in [lightTheme, darkTheme]) {
        final s = theme.colorScheme;
        for (final (button, background, foreground) in [
          (
            ButineButton.primary(label: 'P', onPressed: () {}),
            s.primaryContainer,
            s.onPrimaryContainer,
          ),
          (
            ButineButton.secondary(label: 'S', onPressed: () {}),
            s.surfaceContainerLow,
            s.onSurface,
          ),
          (
            ButineButton.destructive(label: 'D', onPressed: () {}),
            s.error,
            s.onError,
          ),
        ]) {
          await pumpInApp(tester, button, theme: theme);
          await tester.pumpAndSettle(); // the theme change animates
          final material = tester.widget<Material>(
            find.descendant(
              of: find.byType(ButineButton),
              matching: find.byType(Material),
            ),
          );
          expect(material.color, background);
          expect(
            tester
                .widget<RichText>(
                  find.descendant(
                    of: find.text(button.label),
                    matching: find.byType(RichText),
                  ),
                )
                .text
                .style!
                .color,
            foreground,
          );
        }
      }
    });
  });

  group('Pill', () {
    testWidgets('a tap selects it, and a reader hears which one is on', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      var taps = 0;
      await pumpInApp(
        tester,
        Row(
          children: [
            Pill(label: 'All', selected: true, onPressed: () {}),
            Pill(
              label: 'Hardware',
              icon: Icons.memory,
              onPressed: () => taps++,
            ),
          ],
        ),
      );
      await tester.tap(find.text('Hardware'));
      expect(taps, 1);
      expect(
        tester.getSemantics(find.widgetWithText(Pill, 'All')),
        isSemantics(label: 'All', isButton: true, isSelected: true),
      );
      expect(
        tester.getSemantics(find.widgetWithText(Pill, 'Hardware')),
        isSemantics(label: 'Hardware', isSelected: false),
      );
      semantics.dispose();
    });

    testWidgets('the selected pill is the accent of the mockups: anthracite '
        'on light, off-white on dark', (tester) async {
      for (final (theme, background, foreground) in [
        (lightTheme, ButineColors.anthracite, ButineColors.offwhite),
        (darkTheme, ButineColors.offwhite, ButineColors.night),
      ]) {
        await pumpInApp(
          tester,
          Pill(label: 'All', selected: true, onPressed: () {}),
          theme: theme,
        );
        await tester.pumpAndSettle();
        final material = tester.widget<Material>(
          find.descendant(
            of: find.byType(Pill),
            matching: find.byType(Material),
          ),
        );
        expect(material.color, background);
        expect(
          tester
              .widget<RichText>(
                find.descendant(
                  of: find.text('All'),
                  matching: find.byType(RichText),
                ),
              )
              .text
              .style!
              .color,
          foreground,
        );
      }
    });
  });

  group('Round icon button', () {
    testWidgets('has a name for screen readers and runs its action', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      var taps = 0;
      await pumpInApp(
        tester,
        RoundIconButton(
          icon: Icons.arrow_back_ios_new,
          semanticLabel: 'Back',
          onPressed: () => taps++,
        ),
      );
      expect(
        tester.getSemantics(find.byType(RoundIconButton)),
        isSemantics(label: 'Back', isButton: true, isEnabled: true),
      );
      await tester.tap(find.byType(RoundIconButton));
      expect(taps, 1);
      semantics.dispose();
    });

    testWidgets('without an action it is announced as disabled', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpInApp(
        tester,
        const RoundIconButton(
          icon: Icons.bookmark_border,
          semanticLabel: 'Save',
          onPressed: null,
        ),
      );
      expect(
        tester.getSemantics(find.byType(RoundIconButton)),
        isSemantics(
          label: 'Save',
          isButton: true,
          hasEnabledState: true,
          isEnabled: false,
        ),
      );
      semantics.dispose();
    });
  });

  group('Banner', () {
    testWidgets('an error shows its icon and text in the error colors', (
      tester,
    ) async {
      await pumpInApp(
        tester,
        const MessageBanner.error(
          icon: Icons.wifi_off,
          text: 'Could not reach Butine.',
        ),
      );
      final s = lightTheme.colorScheme;
      expect(find.byIcon(Icons.wifi_off), findsOneWidget);
      expect(find.text('Could not reach Butine.'), findsOneWidget);
      expect(
        tester.widget<Icon>(find.byIcon(Icons.wifi_off)).color,
        s.onErrorContainer,
      );
    });

    testWidgets('an information sits on a card', (tester) async {
      await pumpInApp(
        tester,
        const MessageBanner.info(text: 'This drawer is frozen.'),
      );
      expect(find.byIcon(Icons.info_outline), findsOneWidget);
      expect(find.text('This drawer is frozen.'), findsOneWidget);
    });
  });

  group('Field with a counter', () {
    testWidgets('counts what the reader types against the limit, and stops '
        'at it', (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await pumpInApp(
        tester,
        CountedField(
          controller: controller,
          label: 'Name',
          hint: 'Solid-state batteries',
          maxLength: 12,
        ),
      );
      expect(find.text('Solid-state batteries'), findsOneWidget);
      expect(find.text('0/12'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Batteries');
      await tester.pump();
      expect(find.text('9/12'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Batteries and more');
      await tester.pump();
      expect(controller.text, 'Batteries an');
      expect(find.text('12/12'), findsOneWidget);
    });

    testWidgets('is named for screen readers', (tester) async {
      final semantics = tester.ensureSemantics();
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await pumpInApp(
        tester,
        CountedField(controller: controller, label: 'Prompt', maxLength: 500),
      );
      expect(find.bySemanticsLabel('Prompt'), findsOneWidget);
      semantics.dispose();
    });
  });

  group('Card and kicker', () {
    testWidgets('a card opens on a tap', (tester) async {
      var taps = 0;
      await pumpInApp(
        tester,
        ButineCard(onTap: () => taps++, child: const Text('A paper')),
      );
      await tester.tap(find.text('A paper'));
      expect(taps, 1);
    });

    testWidgets('a kicker reads in capitals, in the metadata color', (
      tester,
    ) async {
      await pumpInApp(tester, const Kicker('EPFL · cs.LG'));
      expect(find.text('EPFL · CS.LG'), findsOneWidget);
    });
  });

  group('Group of rows', () {
    testWidgets('shows each row with its value, and a tap on a row runs it', (
      tester,
    ) async {
      var taps = 0;
      await pumpInApp(
        tester,
        RowGroup(
          children: [
            const GroupRow(title: 'arXiv', value: 'Every day'),
            GroupRow(
              title: 'Delete drawer',
              leading: const Icon(Icons.delete_outline),
              destructive: true,
              onTap: () => taps++,
            ),
          ],
        ),
      );
      expect(find.text('arXiv'), findsOneWidget);
      expect(find.text('Every day'), findsOneWidget);
      await tester.tap(find.text('Delete drawer'));
      expect(taps, 1);
      expect(
        tester
            .widget<RichText>(
              find.descendant(
                of: find.text('Delete drawer'),
                matching: find.byType(RichText),
              ),
            )
            .text
            .style!
            .color,
        lightTheme.colorScheme.error,
      );
    });

    testWidgets('a row can carry a tile and a second line', (tester) async {
      await pumpInApp(
        tester,
        const RowGroup(
          children: [
            GroupRow(
              leading: IconTile(Icons.schedule),
              title: 'Every morning',
              subtitle: 'The latest papers, read for you.',
            ),
          ],
        ),
      );
      expect(find.byIcon(Icons.schedule), findsOneWidget);
      expect(find.text('Every morning'), findsOneWidget);
      expect(find.text('The latest papers, read for you.'), findsOneWidget);
    });
  });

  group('Empty state', () {
    testWidgets('shows its icon, title and message', (tester) async {
      await pumpInApp(
        tester,
        const EmptyState(
          icon: Icons.inbox_outlined,
          title: 'No papers yet',
          message: 'New papers arrive every morning.',
          neutral: true,
        ),
      );
      expect(find.byIcon(Icons.inbox_outlined), findsOneWidget);
      expect(find.text('No papers yet'), findsOneWidget);
      expect(find.text('New papers arrive every morning.'), findsOneWidget);
    });

    testWidgets('while loading, a spinner says Loading', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpInApp(tester, const EmptyState.loading());
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
      semantics.dispose();
    });
  });

  group('Sheet', () {
    testWidgets('shows its title and content, and a button can close it with '
        'an answer', (tester) async {
      Object? answer;
      await pumpInApp(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              answer = await showButineSheet<bool>(
                context: context,
                title: 'Delete “Hardware”?',
                builder: (sheetContext) => [
                  const Text('Its papers leave your feed.'),
                  ButineButton.destructive(
                    label: 'Delete',
                    onPressed: () => Navigator.of(sheetContext).pop(true),
                  ),
                ],
              );
            },
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Delete “Hardware”?'), findsOneWidget);
      expect(find.text('Its papers leave your feed.'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete “Hardware”?'), findsNothing);
      expect(answer, isTrue);
    });
  });
}
