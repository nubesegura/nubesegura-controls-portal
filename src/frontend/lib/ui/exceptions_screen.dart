import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../api/exception_query.dart';
import '../api/load_controller.dart';
import '../api/models.dart';
import '../app/app_theme.dart';
import '../l10n/app_localizations.dart';
import 'exception_detail.dart';
import 'exception_state.dart';
import 'filters.dart';
import 'keyboard_list.dart';
import 'labels.dart';
import 'load_view.dart';
import 'message_view.dart';

/// How often the exceptions on screen are asked again: the life of an ID token,
/// and the time the server keeps the groups of a user.
const Duration exceptionsRecheck = Duration(minutes: 5);

/// Columns of a wide list: expiry, control and source.
const List<int> _columns = <int>[3, 5, 2];

/// Lowest window that keeps the filters and the header above the rows.
const double _shortHeight = 600;

/// Narrowest short list with the words of the new exception button in the row
/// of the search.
const double _shortRowWidth = 520;

/// Space under the last row for the button that floats over a narrow list.
const double _floatingRoom = 88;

/// Width of the detail next to the list.
const double _panelWidth = 340;

/// The exceptions with search, filters and the detail of one. Read again each
/// time the screen opens, every [exceptionsRecheck] and when the tab is shown
/// again. The data, the search, the filters and the selection are kept only in
/// memory and only while the screen is open and allowed.
class ExceptionsScreen extends StatefulWidget {
  const ExceptionsScreen({
    super.key,
    required this.api,
    required this.catalog,
    required this.now,
    required this.onOpenControl,
    required this.noAccess,
    required this.onNew,
  });

  final ApiClient api;

  /// Says which controls have a card to open.
  final LoadController<Catalog> catalog;
  final DateTime Function() now;
  final ValueChanged<String> onOpenControl;

  /// Opens the form of a new exception. Only offered with the list on screen,
  /// which only SecOps gets.
  final VoidCallback onNew;

  /// Shown when the server answers 403, whatever the menu says.
  final Widget noAccess;

  @override
  State<ExceptionsScreen> createState() => _ExceptionsScreenState();
}

class _ExceptionsScreenState extends State<ExceptionsScreen> {
  late final LoadController<ExceptionList> _exceptions = LoadController(
    widget.api.exceptions,
    refetch: () => widget.api.exceptions(unattended: true),
  );
  late final Timer _timer;
  late Timer _midnight;
  final FocusNode _rowFocus = FocusNode();

  /// The row that takes the focus back when its detail closes.
  Object? _opened;
  late final AppLifecycleListener _lifecycle;
  final TextEditingController _search = TextEditingController();
  ExceptionQuery _query = const ExceptionQuery();

  /// The [ExceptionEntry.identity] of the open detail.
  Object? _selected;

  @override
  void initState() {
    super.initState();
    _exceptions.addListener(_forgetWithoutAccess);
    _exceptions.load();
    _timer = Timer.periodic(exceptionsRecheck, (_) => _exceptions.refresh());
    _lifecycle = AppLifecycleListener(onShow: _exceptions.refresh);
    _waitForMidnight();
  }

  /// Exceptions expire at 00:00 UTC, without waiting for the next check.
  void _waitForMidnight() {
    final DateTime now = widget.now().toUtc();
    final DateTime next = DateTime.utc(now.year, now.month, now.day + 1);
    _midnight = Timer(next.difference(now), () {
      setState(() {});
      _waitForMidnight();
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    _midnight.cancel();
    _rowFocus.dispose();
    _lifecycle.dispose();
    _exceptions.dispose();
    _search.dispose();
    super.dispose();
  }

  /// Without the role, nothing that names an exception stays.
  void _forgetWithoutAccess() {
    if (_exceptions.state case Failed<ExceptionList>(
      failure: ApiFailure(kind: ApiFailureKind.forbidden),
    )) {
      _search.clear();
      _query = const ExceptionQuery();
      _selected = null;
      _opened = null;
    }
  }

  void _setQuery(ExceptionQuery query) {
    if (query.text != _search.text) _search.text = query.text;
    setState(() => _query = query);
  }

  void _open(Object identity) => setState(() => _selected = _opened = identity);

  void _close() {
    if (_selected == null) return;
    setState(() => _selected = null);
    // After the frame that makes the list focusable again.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _rowFocus.context != null) _rowFocus.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    return LoadView<ExceptionList>(
      controller: _exceptions,
      forbidden: widget.noAccess,
      builder: (ExceptionList data) => ListenableBuilder(
        listenable: widget.catalog,
        builder: (BuildContext context, _) => _content(context, data),
      ),
    );
  }

  Widget _content(BuildContext context, ExceptionList data) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final DateTime now = widget.now();
    final WindowSize size = windowSizeOf(context);
    final bool compact = size == WindowSize.compact;
    final bool side = size == WindowSize.expanded;
    final ExceptionEntry? entry = data.entries
        .where((ExceptionEntry entry) => entry.identity == _selected)
        .firstOrNull;
    final bool page = !side && entry != null;
    final Widget? detail = entry == null
        ? null
        : ExceptionDetail(
            key: ValueKey<Object>(entry.identity),
            entry: entry,
            now: now,
            presence: controlPresence(widget.catalog.state, entry.controlId),
            onClose: _close,
            onOpenControl: widget.onOpenControl,
          );
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): _close,
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SourceNotices(
            sources: data.sources,
            unavailable: (String source) => source == 'hook'
                ? l10n.hookExceptionsUnavailable
                : l10n.checkovExceptionsUnavailable,
            onRetry: _exceptions.load,
          ),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      // Kept under the page, so closing it finds the list as it
                      // was.
                      Offstage(
                        offstage: page,
                        child: ExcludeFocus(
                          excluding: page,
                          child: _list(context, data, now, wide: !compact),
                        ),
                      ),
                      if (page) detail!,
                    ],
                  ),
                ),
                if (side && detail != null) ...<Widget>[
                  const VerticalDivider(width: 1),
                  SizedBox(width: _panelWidth, child: detail),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _list(
    BuildContext context,
    ExceptionList data,
    DateTime now, {
    required bool wide,
  }) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final List<ExceptionEntry> shown = _query.apply(data.entries, now);
    final String? dates = exceptionDatesLabel(l10n, data.sources);
    // An empty list is only "none" when every record of every source is here.
    final bool complete = data.sources.every(
      (DataSource source) => source.available && source.recordsLeftOut == 0,
    );
    final bool noneActive = data.entries.every(
      (ExceptionEntry entry) => isExpired(entry, now),
    );
    final bool short = wide && MediaQuery.sizeOf(context).height < _shortHeight;
    final Widget search = SearchField(
      controller: _search,
      hint: l10n.searchExceptions,
      private: true,
      onChanged: (String text) => _setQuery(_query.withText(text)),
    );
    final Widget filtersButton = FiltersButton(
      count: _query.filterCount,
      onPressed: _openFilters,
    );
    final Widget rows;
    if (shown.isNotEmpty) {
      rows = KeyboardList(
        itemCount: shown.length,
        padding: wide ? null : const EdgeInsets.only(bottom: _floatingRoom),
        itemBuilder: (BuildContext context, int index) =>
            _row(context, shown[index], now, wide: wide),
      );
    } else if (_query.isEmpty) {
      rows = complete && noneActive
          ? Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Text(l10n.noExceptions),
            )
          : const SizedBox.shrink();
    } else {
      rows = MessageView(
        icon: Icons.search_off,
        message: l10n.noExceptionMatches,
        primary: MessageAction(
          l10n.clear,
          () => _setQuery(const ExceptionQuery()),
        ),
      );
    }
    final Widget newException = FilledButton.icon(
      onPressed: widget.onNew,
      icon: const Icon(Icons.add),
      label: Text(l10n.newException),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (wide && !short)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              0,
            ),
            child: Align(alignment: Alignment.centerRight, child: newException),
          ),
        if (short)
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) => Row(
              children: <Widget>[
                Expanded(child: search),
                filtersButton,
                const SizedBox(width: AppSpacing.sm),
                // Next to an open detail there is no room for its words.
                if (constraints.maxWidth < _shortRowWidth)
                  IconButton.filled(
                    tooltip: l10n.newException,
                    onPressed: widget.onNew,
                    icon: const Icon(Icons.add),
                  )
                else
                  newException,
                const SizedBox(width: AppSpacing.md),
              ],
            ),
          )
        else
          search,
        if (wide && !short) ...<Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: _Filters(
              entries: data.entries,
              query: _query,
              onQuery: _setQuery,
            ),
          ),
          if (shown.isNotEmpty) const _Header(),
        ] else if (!wide)
          filtersButton,
        Expanded(
          child: wide
              ? rows
              : Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    rows,
                    Positioned(
                      right: AppSpacing.md,
                      bottom: AppSpacing.md,
                      child: FloatingActionButton.extended(
                        heroTag: null,
                        onPressed: widget.onNew,
                        icon: const Icon(Icons.add),
                        label: Text(l10n.newException),
                      ),
                    ),
                  ],
                ),
        ),
        if (dates != null)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Text(dates, style: Theme.of(context).textTheme.bodySmall),
          ),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    ExceptionEntry entry,
    DateTime now, {
    required bool wide,
  }) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final TextStyle? small = Theme.of(context).textTheme.bodySmall;
    final Widget state = ExceptionStateText(entry, now: now);
    final String source = engineLabel(l10n, entry.source);
    final Widget code = Text(
      entry.controlId,
      style: const TextStyle(fontFamily: kCodeFontFamily),
    );
    final Widget what = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (entry.wholeStack) Text(l10n.wholeStack, style: small),
        Text(entry.reason ?? l10n.modeNotPublished, style: small),
        if (entry.source == 'checkov') Text(l10n.checkovNote, style: small),
        if (controlPresence(widget.catalog.state, entry.controlId) ==
            ControlPresence.missing)
          Text(l10n.controlNotInCatalog, style: small),
      ],
    );
    return ListTile(
      focusNode: entry.identity == _opened ? _rowFocus : null,
      selected: entry.identity == _selected,
      onTap: () => _open(entry.identity),
      trailing: const Icon(Icons.chevron_right),
      title: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(flex: _columns[0], child: state),
                Expanded(
                  flex: _columns[1],
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[code, what],
                  ),
                ),
                Expanded(flex: _columns[2], child: Text(source)),
              ],
            )
          : code,
      subtitle: wide
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[Text(source), what, state],
            ),
    );
  }

  /// The sheet lives outside this screen: it follows the data, so it empties
  /// when the access is lost.
  Future<void> _openFilters() {
    return showFilterSheet(
      context,
      (BuildContext context, StateSetter setSheet) => ListenableBuilder(
        listenable: _exceptions,
        builder: (BuildContext context, _) => switch (_exceptions.state) {
          Loaded<ExceptionList>(:final ExceptionList data) => _Filters(
            entries: data.entries,
            query: _query,
            onQuery: (ExceptionQuery next) {
              _setQuery(next);
              setSheet(() {});
            },
          ),
          _ => const SizedBox.shrink(),
        },
      ),
    );
  }
}

class _Filters extends StatelessWidget {
  const _Filters({
    required this.entries,
    required this.query,
    required this.onQuery,
  });

  final List<ExceptionEntry> entries;
  final ExceptionQuery query;
  final ValueChanged<ExceptionQuery> onQuery;

  static Map<String, String> _options(Iterable<String?> values) {
    final List<String> sorted = values.nonNulls.toSet().toList()..sort();
    return <String, String>{for (final String value in sorted) value: value};
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return FilterWrap(
      onClear: query.isEmpty ? null : () => onQuery(const ExceptionQuery()),
      filters: <Widget>[
        FilterDropdown(
          label: l10n.source,
          value: query.source,
          values: <String, String>{
            for (final String source in <String>['hook', 'checkov'])
              source: engineLabel(l10n, source),
          },
          onChanged: (String? value) => onQuery(query.withSource(value)),
        ),
        FilterDropdown(
          label: l10n.control,
          value: query.control,
          values: _options(entries.map((ExceptionEntry e) => e.controlId)),
          onChanged: (String? value) => onQuery(query.withControl(value)),
        ),
        FilterDropdown(
          label: l10n.awsAccount,
          value: query.account,
          values: _options(entries.map((ExceptionEntry e) => e.accountId)),
          onChanged: (String? value) => onQuery(query.withAccount(value)),
        ),
        FilterDropdown(
          label: l10n.repository,
          width: 280,
          value: query.repository,
          values: _options(entries.map((ExceptionEntry e) => e.repository)),
          onChanged: (String? value) => onQuery(query.withRepository(value)),
        ),
        FilterDropdown(
          label: l10n.state,
          value: query.state.name,
          all: false,
          values: <String, String>{
            ExceptionState.active.name: l10n.stateActive,
            ExceptionState.expired.name: l10n.stateExpired,
          },
          onChanged: (String? value) =>
              onQuery(query.withState(ExceptionState.values.byName(value!))),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Padding(
      // The right side leaves room for the chevron of the rows.
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.lg + AppSpacing.lg + AppSpacing.md,
        AppSpacing.xs,
      ),
      child: Row(
        children: <Widget>[
          for (final (int i, String name) in <String>[
            l10n.expires,
            l10n.control,
            l10n.from,
          ].indexed)
            Expanded(
              flex: _columns[i],
              child: Text(name, style: Theme.of(context).textTheme.labelLarge),
            ),
        ],
      ),
    );
  }
}
