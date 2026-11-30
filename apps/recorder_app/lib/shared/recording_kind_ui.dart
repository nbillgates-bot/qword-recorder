import 'package:flutter/material.dart';
import 'package:rec_core/rec_core.dart';
import 'package:rec_ui/rec_ui.dart';

import '../l10n/app_strings.dart';

/// 录像类型在 UI 上的统一表现（文案、语气色、图标）。
/// 所有页面都从这里取，禁止在页面里各自 switch。
extension RecordingKindUi on RecordingKind {
  String label(AppStrings s) => switch (this) {
        RecordingKind.shipment => s.kindShipment,
        RecordingKind.returnInspection => s.kindReturn,
      };

  RecTone get tone => switch (this) {
        RecordingKind.shipment => RecTone.shipment,
        RecordingKind.returnInspection => RecTone.returnInspection,
      };

  IconData get icon => switch (this) {
        RecordingKind.shipment => Icons.local_shipping_outlined,
        RecordingKind.returnInspection => Icons.assignment_return_outlined,
      };
}
