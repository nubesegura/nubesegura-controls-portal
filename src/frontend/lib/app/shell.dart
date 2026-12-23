import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../api/load_controller.dart';
import '../api/models.dart';
import '../l10n/app_localizations.dart';
import '../session/return_address.dart';
import '../session/session.dart';
import '../ui/message_view.dart';
import '../ui/sample_strip.dart';
import 'app_theme.dart';

/// Frame of every screen with a session: title, account menu, sample strip
/// and, for who may see the exceptions, the menu.
class PortalShell extends StatelessWidget {
  const PortalShell({
    super.key,
    required this.session,
    required this.catalog,
    required this.path,
    required this.onDestination,
    required this.onBack,
    required this.child,
  });

  final Session session;
  final LoadController<Catalog> catalog;
  final String path;
  final ValueChanged<String> onDestination;

  /// From the card of a control to the list.
  final VoidCallback onBack;
  final Widget child;

  static const List<String> _paths = <String>[controlsPath, exceptionsPath];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: catalog,
      builder: (BuildContext context, _) => _build(context, catalog.state),
    );
  }

  Widget _build(BuildContext context, LoadState<Catalog> state) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final WindowSize size = windowSizeOf(context);
    final bool noGroup =
        state is Failed<Catalog> &&
        state.failure.kind == ApiFailureKind.forbidden;
    final bool menu = state is Loaded<Catalog> && state.data.canViewExceptions;
    final bool sample =
        session.config.sampleData ||
        (state is Loaded<Catalog> && state.data.sample);
    final int selected = path == exceptionsPath ? 1 : 0;
    final List<String> labels = <String>[l10n.navControls, l10n.navExceptions];
    const List<IconData> icons = <IconData>[
      Icons.verified_user_outlined,
      Icons.rule,
    ];
    const List<IconData> selectedIcons = <IconData>[
      Icons.verified_user,
      Icons.rule,
    ];
    final List<String> segments = Uri(path: path).pathSegments;
    final String? card = !noGroup && segments.length == 2 && selected == 0
        ? segments[1]
        : null;
    final bool known =
        state is Loaded<Catalog> &&
        state.data.controls.any((Control control) => control.id == card);
    final String title = known
        ? card!
        : noGroup || (selected == 0 && size != WindowSize.compact)
        ? l10n.appTitle
        : labels[selected];

    Widget body = noGroup
        ? MessageView(
            icon: Icons.lock_outline,
            message: l10n.noGroupMessage,
            secondary: MessageAction(l10n.signOut, session.signOut),
          )
        : child;
    if (menu && size != WindowSize.compact) {
      final bool extended = size == WindowSize.expanded;
      body = Row(
        children: <Widget>[
          NavigationRail(
            extended: extended,
            labelType: extended
                ? NavigationRailLabelType.none
                : NavigationRailLabelType.all,
            selectedIndex: selected,
            onDestinationSelected: (int index) => onDestination(_paths[index]),
            destinations: <NavigationRailDestination>[
              for (final (int i, String label) in labels.indexed)
                NavigationRailDestination(
                  icon: Icon(icons[i]),
                  selectedIcon: Icon(selectedIcons[i]),
                  label: Text(label),
                ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: body),
        ],
      );
    }

    final Widget page = Scaffold(
      appBar: AppBar(
        leading: card == null ? null : BackButton(onPressed: onBack),
        title: Semantics(
          header: true,
          child: Text(
            title,
            style: known ? const TextStyle(fontFamily: kCodeFontFamily) : null,
          ),
        ),
        actions: <Widget>[_AccountMenu(session: session)],
      ),
      body: SafeArea(
        child: WithSampleStrip(sample: sample, child: body),
      ),
      bottomNavigationBar: menu && size == WindowSize.compact
          ? NavigationBar(
              selectedIndex: selected,
              onDestinationSelected: (int index) =>
                  onDestination(_paths[index]),
              destinations: <NavigationDestination>[
                for (final (int i, String label) in labels.indexed)
                  NavigationDestination(
                    icon: Icon(icons[i]),
                    selectedIcon: Icon(selectedIcons[i]),
                    label: label,
                  ),
              ],
            )
          : null,
    );
    // The title of the browser tab.
    return Title(
      title: noGroup
          ? l10n.appTitle
          : '${known ? card : labels[selected]} - ${l10n.appTitle}',
      color: Theme.of(context).colorScheme.primary,
      child: page,
    );
  }
}

class _AccountMenu extends StatelessWidget {
  const _AccountMenu({required this.session});

  final Session session;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return PopupMenuButton<void>(
      tooltip: l10n.account,
      icon: const Icon(Icons.account_circle_outlined),
      itemBuilder: (BuildContext context) => <PopupMenuEntry<void>>[
        _UserHeader(session.userName),
        PopupMenuItem<void>(onTap: session.signOut, child: Text(l10n.signOut)),
      ],
    );
  }
}

/// The user name on top of the account menu: a heading, not an option.
class _UserHeader extends PopupMenuEntry<void> {
  const _UserHeader(this.name);

  final String name;

  @override
  double get height => kMinInteractiveDimension;

  @override
  bool represents(void value) => false;

  @override
  State<_UserHeader> createState() => _UserHeaderState();
}

class _UserHeaderState extends State<_UserHeader> {
  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Semantics(
        header: true,
        child: Text(
          widget.name,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}
