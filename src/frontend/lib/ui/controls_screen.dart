import 'package:material_ui/material_ui.dart';

import '../api/control_query.dart';
import '../api/load_controller.dart';
import '../api/models.dart';
import '../app/app_theme.dart';
import '../l10n/app_localizations.dart';
import 'filters.dart';
import 'keyboard_list.dart';
import 'labels.dart';
import 'load_view.dart';
import 'message_view.dart';

/// Narrowest content that shows the list as a table with its filters in sight.
const double _tableWidth = 720;

/// Columns of the table: code, title, engine, environments and severity.
const List<int> _columns = <int>[3, 5, 2, 2, 2];

const double _chevronWidth = 24;

/// Width of the button that clears the filters, before the scale of the text.
const double _clearWidth = 80;

/// Shortest content, and text scale under which, two rows of filters still leave
/// room for the list.
const double _twoRowsHeight = 640;
const double _twoRowsTextScale = 1.5;

/// Rows that [filters] and the button that clears them take in [width].
int _filterRows(
  BuildContext context,
  double width,
  List<FilterDropdown> filters,
) {
  final double room = width - 2 * AppSpacing.md;
  int rows = 1;
  double used = -AppSpacing.sm;
  for (final double item in <double>[
    for (final FilterDropdown filter in filters) filter.width,
    MediaQuery.textScalerOf(context).scale(_clearWidth),
  ]) {
    used += AppSpacing.sm + item;
    if (used > room) {
      rows++;
      used = item;
    }
  }
  return rows;
}

/// The catalog with search and filters, ordered by ID.
class ControlsScreen extends StatefulWidget {
  const ControlsScreen({
    super.key,
    required this.catalog,
    required this.query,
    required this.onQuery,
    required this.onOpen,
  });

  final LoadController<Catalog> catalog;

  /// The search and filters of the address.
  final ControlQuery query;
  final ValueChanged<ControlQuery> onQuery;
  final ValueChanged<String> onOpen;

  @override
  State<ControlsScreen> createState() => _ControlsScreenState();
}

class _ControlsScreenState extends State<ControlsScreen> {
  late final TextEditingController _search = TextEditingController(
    text: widget.query.text,
  );

  @override
  void didUpdateWidget(ControlsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final String text = widget.query.text;
    if (text != oldWidget.query.text && text != _search.text) {
      _search.text = text;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return LoadView<Catalog>(
      controller: widget.catalog,
      // The shell replaces the whole page when the catalog is forbidden.
      forbidden: const SizedBox.shrink(),
      builder: (Catalog data) => LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) =>
            _list(context, l10n, data, size: constraints.biggest),
      ),
    );
  }

  Widget _list(
    BuildContext context,
    AppLocalizations l10n,
    Catalog data, {
    required Size size,
  }) {
    final double width = size.width;
    final bool table = width >= _tableWidth;
    final _Filters filters = _Filters(
      controls: data.controls,
      query: widget.query,
      onQuery: widget.onQuery,
    );
    // Filters that wrap would push the list out of a short window.
    final int rows = _filterRows(context, width, filters.dropdowns(l10n));
    final bool inline =
        table &&
        (rows == 1 ||
            rows == 2 &&
                // Less with the on-screen keyboard open.
                size.height >= _twoRowsHeight &&
                MediaQuery.textScalerOf(context).scale(1) < _twoRowsTextScale);
    final List<Control> shown = widget.query.apply(data.controls);
    final String? updated = publicationLabel(l10n, data.sources);
    final bool empty =
        data.controls.isEmpty &&
        data.sources.every((DataSource source) => source.available);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SourceNotices(
          sources: data.sources,
          unavailable: (String source) => source == 'hook'
              ? l10n.hookControlsUnavailable
              : l10n.checkovControlsUnavailable,
          onRetry: widget.catalog.load,
        ),
        if (empty)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Text(l10n.noControls),
          ),
        SearchField(
          controller: _search,
          // Security Hub is only of AWS.
          hint: widget.query.cloud == 'GCP' ? l10n.searchNoHub : l10n.search,
          onChanged: (String text) =>
              widget.onQuery(widget.query.withText(text)),
        ),
        if (inline)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: filters,
          )
        else
          FiltersButton(
            count: widget.query.filterCount,
            onPressed: () => _openFilters(data.controls),
          ),
        if (table && shown.isNotEmpty) const _TableHeader(),
        Expanded(
          child: shown.isEmpty && data.controls.isNotEmpty
              ? MessageView(
                  icon: Icons.search_off,
                  message: l10n.noMatches,
                  primary: MessageAction(
                    l10n.clear,
                    () => widget.onQuery(const ControlQuery()),
                  ),
                )
              : KeyboardList(
                  itemCount: shown.length,
                  itemBuilder: (BuildContext context, int index) => _ControlRow(
                    shown[index],
                    table: table,
                    onOpen: widget.onOpen,
                  ),
                ),
        ),
        if (updated != null)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Text(updated, style: Theme.of(context).textTheme.bodySmall),
          ),
      ],
    );
  }

  /// The sheet keeps its own copy of the query.
  Future<void> _openFilters(List<Control> controls) {
    ControlQuery query = widget.query;
    return showFilterSheet(
      context,
      (BuildContext context, StateSetter setSheet) => _Filters(
        controls: controls,
        query: query,
        onQuery: (ControlQuery next) {
          setSheet(() => query = next);
          widget.onQuery(next);
        },
      ),
    );
  }
}

class _Filters extends StatelessWidget {
  const _Filters({
    required this.controls,
    required this.query,
    required this.onQuery,
  });

  final List<Control> controls;
  final ControlQuery query;
  final ValueChanged<ControlQuery> onQuery;

  @override
  Widget build(BuildContext context) => FilterWrap(
    onClear: query.isEmpty ? null : () => onQuery(const ControlQuery()),
    filters: dropdowns(AppLocalizations.of(context)),
  );

  List<FilterDropdown> dropdowns(AppLocalizations l10n) {
    return <FilterDropdown>[
      FilterDropdown(
        label: l10n.cloud,
        value: query.cloud,
        values: <String, String>{
          for (final String cloud in <String>['AWS', 'GCP'])
            cloud: cloudLabel(l10n, cloud),
        },
        onChanged: (String? value) => onQuery(query.withCloud(value)),
      ),
      FilterDropdown(
        label: l10n.service,
        value: query.service,
        values: <String, String>{
          for (final String service in query.services(controls))
            service: service,
        },
        onChanged: (String? value) => onQuery(query.withService(value)),
      ),
      FilterDropdown(
        label: l10n.resourceType,
        value: query.resourceType,
        // Types such as `AWS::ElasticLoadBalancingV2::LoadBalancer` are long.
        width: 400,
        values: <String, String>{
          for (final String type in query.resourceTypes(controls)) type: type,
        },
        onChanged: (String? value) => onQuery(query.withResourceType(value)),
      ),
      FilterDropdown(
        label: l10n.engine,
        value: query.engine,
        values: <String, String>{
          for (final String engine in <String>['hook', 'checkov'])
            engine: engineLabel(l10n, engine),
        },
        onChanged: (String? value) => onQuery(query.withEngine(value)),
      ),
      FilterDropdown(
        label: l10n.environment,
        value: query.environment,
        values: const <String, String>{'dev': 'dev', 'prod': 'prod'},
        onChanged: (String? value) => onQuery(query.withEnvironment(value)),
      ),
      FilterDropdown(
        label: l10n.severity,
        value: query.severity,
        values: <String, String>{
          for (final String severity in <String>[
            'CRITICAL',
            'HIGH',
            'MEDIUM',
            'LOW',
            'INFORMATIONAL',
          ])
            severity: severityLabel(l10n, severity),
          ControlQuery.noEquivalent: l10n.noEquivalent,
        },
        onChanged: (String? value) => onQuery(query.withSeverity(value)),
      ),
    ];
  }
}

class _TableHeader extends StatelessWidget {
  const _TableHeader();

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final List<String> names = <String>[
      l10n.code,
      l10n.title,
      l10n.engine,
      l10n.environments,
      l10n.severity,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.lg + _chevronWidth + AppSpacing.md,
        AppSpacing.xs,
      ),
      child: Row(
        children: <Widget>[
          for (final (int i, String name) in names.indexed)
            Expanded(
              flex: _columns[i],
              child: Text(name, style: Theme.of(context).textTheme.labelLarge),
            ),
        ],
      ),
    );
  }
}

class _ControlRow extends StatelessWidget {
  const _ControlRow(this.control, {required this.table, required this.onOpen});

  final Control control;
  final bool table;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String engines = enginesLabel(l10n, control.engines);
    final String severity = severityLabel(l10n, control.severity);
    final String? types = resourceTypesLabel(l10n, control);
    final String resource = <String>[
      cloudLabel(l10n, control.cloud),
      control.service,
      ?types,
    ].join(' - ');
    final String environments = control.environments.join(', ');
    final Widget code = Text(
      control.id,
      style: const TextStyle(fontFamily: kCodeFontFamily),
    );
    return ListTile(
      onTap: () => onOpen(control.id),
      trailing: const Icon(Icons.chevron_right, size: _chevronWidth),
      title: table
          ? Row(
              children: <Widget>[
                Expanded(flex: _columns[0], child: code),
                Expanded(
                  flex: _columns[1],
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(control.title),
                      Text(
                        resource,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Expanded(flex: _columns[2], child: Text(engines)),
                Expanded(flex: _columns[3], child: Text(environments)),
                Expanded(flex: _columns[4], child: Text(severity)),
              ],
            )
          : code,
      subtitle: table
          ? null
          : Text(
              '${control.title}\n$resource\n'
              '$engines - $severity - $environments',
            ),
    );
  }
}
