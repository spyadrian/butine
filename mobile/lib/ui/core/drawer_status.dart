import 'package:flutter/material.dart';

import '../../data/api/butine_api.dart';

/// How a drawer's state shows: on the drawer screen, in the feed's empty
/// states.
extension DrawerStatusDisplay on DrawerStatus {
  IconData get icon => switch (this) {
    DrawerStatus.ready => Icons.check_circle_outline,
    DrawerStatus.pending => Icons.hourglass_top,
    DrawerStatus.frozen => Icons.ac_unit,
  };

  /// The state in a few words, under the drawer's name.
  String get label => switch (this) {
    DrawerStatus.ready => 'Ready',
    DrawerStatus.pending => 'Butine is reading the latest papers…',
    DrawerStatus.frozen => 'Frozen',
  };
}
