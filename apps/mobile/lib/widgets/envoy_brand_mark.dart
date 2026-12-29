import 'package:material_ui/material_ui.dart';

/// Renders the approved Envoy brand mark from the asset ledger.
///
/// The mark is decorative when [semanticLabel] is omitted, such as beside a
/// visible wordmark.
class EnvoyBrandMark extends StatelessWidget {
  const EnvoyBrandMark({super.key, required this.size, this.semanticLabel});

  final double size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/brand/master.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      semanticLabel: semanticLabel,
      excludeFromSemantics: semanticLabel == null,
    );
  }
}
