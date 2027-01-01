/// Feature-local locale-aware amount formatting for Screen 8 `/approvals`
/// (`docs/Envoy/branding.md` § Internationalization & Localization; NFR-027).
///
/// Amounts arrive as minor units with an ISO 4217 currency code and format
/// through the platform locale API with the English fallback shared by the
/// app.
library;

import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';

/// Formats [amountMinor] in [currency] for the active UI locale.
String formatApprovalAmount(
  BuildContext context, {
  required int amountMinor,
  required String currency,
}) {
  final String tag = context.formats.resolvedLanguageTag;
  final NumberFormat format = NumberFormat.simpleCurrency(
    locale: tag,
    name: currency,
  );
  final int digits = format.decimalDigits ?? 2;
  final num major = amountMinor / math.pow(10, digits);
  return format.format(major);
}
