import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';

import 'components.dart';
import 'theme.dart';

/// Each shared component in the states of design/mockups, light and dark,
/// to compare with the mockups by eye.
Widget _on(ThemeData theme, List<Widget> children) => Theme(
  data: theme,
  child: Scaffold(
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        for (final child in children) ...[child, const SizedBox(height: 16)],
      ],
    ),
  ),
);

List<Widget> _buttons() => [
  ButineButton.primary(label: 'Create', onPressed: () {}),
  const ButineButton.primary(label: 'Create', onPressed: null),
  ButineButton.primary(
    label: 'Create',
    busy: true,
    busyLabel: 'Creating',
    onPressed: () {},
  ),
  ButineButton.primary(
    label: 'Read on arXiv',
    trailingIcon: Icons.open_in_new,
    onPressed: () {},
  ),
  ButineButton.secondary(label: 'Cancel', onPressed: () {}),
  ButineButton.destructive(
    label: 'Delete',
    icon: Icons.delete_outline,
    onPressed: () {},
  ),
  Row(
    children: [
      RoundIconButton(
        icon: Icons.arrow_back_ios_new,
        semanticLabel: 'Back',
        onPressed: () {},
      ),
      const SizedBox(width: 10),
      const RoundIconButton(
        icon: Icons.bookmark_border,
        semanticLabel: 'Save',
        onPressed: null,
      ),
    ],
  ),
];

@Preview(group: 'Components', name: 'Buttons, light')
Widget lightButtonsPreview() => _on(lightTheme, _buttons());

@Preview(group: 'Components', name: 'Buttons, dark')
Widget darkButtonsPreview() => _on(darkTheme, _buttons());

List<Widget> _cards() => [
  ButineCard(
    onTap: () {},
    child: const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Kicker('EPFL · cs.LG'),
        SizedBox(height: 5),
        Text(
          'Half of all pruning methods fail to beat a random baseline',
          style: TextStyle(
            fontFamily: paperFontFamily,
            fontWeight: FontWeight.w600,
            fontSize: 17,
          ),
        ),
      ],
    ),
  ),
  const ButineCard(child: Text('Solid-state battery electrolytes')),
];

@Preview(group: 'Components', name: 'Card and kicker, light')
Widget lightCardsPreview() => _on(lightTheme, _cards());

@Preview(group: 'Components', name: 'Card and kicker, dark')
Widget darkCardsPreview() => _on(darkTheme, _cards());

List<Widget> _pills() => [
  Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      Pill(
        label: 'All',
        icon: Icons.grid_view,
        selected: true,
        onPressed: () {},
      ),
      Pill(label: 'Hardware', icon: Icons.memory, onPressed: () {}),
      Pill(label: 'Solid-state battery electrolytes', onPressed: () {}),
    ],
  ),
];

@Preview(group: 'Components', name: 'Pills, light')
Widget lightPillsPreview() => _on(lightTheme, _pills());

@Preview(group: 'Components', name: 'Pills, dark')
Widget darkPillsPreview() => _on(darkTheme, _pills());

List<Widget> _banners() => const [
  MessageBanner.error(
    icon: Icons.wifi_off,
    text: 'Could not reach Butine. Check your connection and try again.',
  ),
  MessageBanner.info(
    text: "You've reached your plan's drawer limit. Delete a drawer to make room.",
  ),
];

@Preview(group: 'Components', name: 'Banners, light')
Widget lightBannersPreview() => _on(lightTheme, _banners());

@Preview(group: 'Components', name: 'Banners, dark')
Widget darkBannersPreview() => _on(darkTheme, _banners());

List<Widget> _fields() => [
  CountedField(
    controller: TextEditingController(),
    label: 'Name',
    hint: 'Solid-state batteries',
    maxLength: 24,
  ),
  CountedField(
    controller: TextEditingController(text: 'Solid-state battery electrolytes'),
    label: 'Prompt',
    hint: 'What should this drawer follow?',
    maxLength: 500,
    lines: 3,
  ),
];

@Preview(group: 'Components', name: 'Fields, light')
Widget lightFieldsPreview() => _on(lightTheme, _fields());

@Preview(group: 'Components', name: 'Fields, dark')
Widget darkFieldsPreview() => _on(darkTheme, _fields());

List<Widget> _rows() => [
  const RowGroup(
    children: [
      GroupRow(title: 'arXiv', value: 'Every day'),
      GroupRow(title: 'Version', value: '0.1.0'),
    ],
  ),
  const RowGroup(
    children: [
      GroupRow(
        leading: IconTile(Icons.schedule),
        title: 'Every morning',
        subtitle: 'The latest papers, read for you.',
      ),
      GroupRow(
        leading: IconTile(Icons.label_outline),
        title: 'One drawer, one topic',
        subtitle: 'Described in a few words.',
      ),
    ],
  ),
  RowGroup(
    children: [
      GroupRow(
        leading: const Icon(Icons.delete_outline),
        title: 'Delete drawer',
        destructive: true,
        onTap: () {},
      ),
    ],
  ),
];

@Preview(group: 'Components', name: 'Rows, light')
Widget lightRowsPreview() => _on(lightTheme, _rows());

@Preview(group: 'Components', name: 'Rows, dark')
Widget darkRowsPreview() => _on(darkTheme, _rows());

List<Widget> _empty() => const [
  EmptyState.loading(),
  EmptyState(
    icon: Icons.hourglass_top,
    title: 'Butine is reading the latest papers…',
    message: 'This page updates by itself.',
  ),
  EmptyState(
    icon: Icons.inbox_outlined,
    title: 'No papers yet',
    message: 'New papers arrive every morning.',
    neutral: true,
  ),
];

@Preview(group: 'Components', name: 'Empty states, light')
Widget lightEmptyPreview() => _on(lightTheme, _empty());

@Preview(group: 'Components', name: 'Empty states, dark')
Widget darkEmptyPreview() => _on(darkTheme, _empty());

Widget _sheet(ThemeData theme) => Theme(
  data: theme,
  child: Scaffold(
    backgroundColor: theme.bottomSheetTheme.modalBarrierColor,
    body: Align(
      alignment: Alignment.bottomCenter,
      child: ButineSheet(
        title: 'Delete “Hardware”?',
        children: [
          const MessageBanner.error(
            icon: Icons.wifi_off,
            text:
                'Could not reach Butine. Check your connection and try again.',
          ),
          ButineButton.destructive(label: 'Retry', onPressed: () {}),
          ButineButton.secondary(label: 'Cancel', onPressed: () {}),
        ],
      ),
    ),
  ),
);

@Preview(group: 'Components', name: 'Sheet, light')
Widget lightSheetPreview() => _sheet(lightTheme);

@Preview(group: 'Components', name: 'Sheet, dark')
Widget darkSheetPreview() => _sheet(darkTheme);
