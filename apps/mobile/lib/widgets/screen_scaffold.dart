/// Shared screen and form scaffold
/// (`docs/Envoy/branding.md` § Responsive & Device Targets, § Spacing &
/// Sizing; `apps/mobile/AGENTS.md` target window and density).
///
/// Every screen composes this scaffold so the title, readable maximum content
/// width, safe-area padding, keyboard dismissal, and one-column posture stay
/// consistent.
library;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';

import '../theme/theme.dart';
import 'buttons.dart';

const double _headerHeightFraction = 0.4;

/// Shared scaffold for a declared screen or form.
class EnvoyScreenScaffold extends StatelessWidget {
  const EnvoyScreenScaffold({
    super.key,
    required this.title,
    required this.child,
    this.actions = const <Widget>[],
    this.leading,
    this.drawer,
    this.header,
    this.bottomBar,
    this.scrollable = true,
    this.showBackButton = true,
    this.resizeToAvoidBottomInset = true,
  });

  final String title;
  final Widget child;
  final List<Widget> actions;
  final Widget? leading;
  final Widget? drawer;

  /// Fixed or leading region rendered above the scrollable content, such as
  /// shell status notices.
  final Widget? header;
  final Widget? bottomBar;
  final bool scrollable;
  final bool showBackButton;
  final bool resizeToAvoidBottomInset;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final bool canPop = showBackButton && Navigator.canPop(context);
    final Widget? resolvedLeading =
        leading ??
        (drawer != null && !canPop
            ? Builder(
                builder: (BuildContext scaffoldContext) => EnvoyIconButton(
                  icon: LucideIcons.menu,
                  label: context.l10n.navOpenMenu,
                  onPressed: () => Scaffold.of(scaffoldContext).openDrawer(),
                ),
              )
            : canPop
            ? EnvoyBackButton(onPressed: () => Navigator.maybePop(context))
            : null);
    final double maxContentWidth = spacing.space8 * 12;
    final Widget body = SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxContentWidth),
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final Widget content = Expanded(
                child: scrollable
                    ? SingleChildScrollView(
                        padding: EdgeInsets.all(spacing.space4),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        child: child,
                      )
                    : Padding(
                        padding: EdgeInsets.fromLTRB(
                          spacing.space4,
                          header == null ? spacing.space4 : spacing.space2,
                          spacing.space4,
                          spacing.space4,
                        ),
                        child: child,
                      ),
              );
              if (header == null) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[content],
                );
              }
              // Keep status notices reachable at enlarged text without
              // letting them crowd out the screen's primary content.
              final double maxHeaderHeight =
                  constraints.maxHeight * _headerHeightFraction;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: maxHeaderHeight),
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        spacing.space4,
                        spacing.space4,
                        spacing.space4,
                        spacing.space2,
                      ),
                      child: header,
                    ),
                  ),
                  content,
                ],
              );
            },
          ),
        ),
      ),
    );
    return Scaffold(
      backgroundColor: context.colors.surface,
      appBar: AppBar(
        backgroundColor: context.colors.surface,
        surfaceTintColor: context.colors.surface,
        automaticallyImplyLeading: false,
        leading: resolvedLeading,
        title: Text(
          title,
          style: context.typography.heading.copyWith(
            color: context.colors.textPrimary,
          ),
        ),
        actions: actions,
      ),
      drawer: drawer,
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      body: body,
      bottomNavigationBar: bottomBar,
    );
  }
}
