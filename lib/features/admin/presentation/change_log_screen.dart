import 'dart:typed_data';

// [kept from before] import 'package:file_saver/file_saver.dart';
// [kept from before] import 'package:flutter/foundation.dart' show kIsWeb;
// 2026-12-26: file_saver removed (needs Dart 3.11+, G-51) – same saving
// as the CSV download (CsvExportService.saveBytes).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/features/admin/application/change_log_providers.dart';
import 'package:tradeflow/features/admin/data/change_log_format.dart';
import 'package:tradeflow/features/admin/data/change_log_repository.dart';
import 'package:tradeflow/features/business/application/business_providers.dart';
import 'package:tradeflow/features/reports/data/csv_export_service.dart';
import 'package:tradeflow/shared/utils/appbar_helper.dart';
import 'package:tradeflow/shared/widgets/responsive_fields.dart';

/// Admin -> Change log. Owner and admin only.
/// Sections on top (Sales, Purchases, Master data, Admin), one tab per area.
class ChangeLogScreen extends ConsumerWidget {
  const ChangeLogScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final business = ref.watch(activeBusinessProvider).asData?.value;
    if (business == null) {
      return const _MessagePage(child: CircularProgressIndicator());
    }

    final setup = ref.watch(changeLogSetupProvider(business.id));
    return setup.when(
      loading: () => const _MessagePage(child: CircularProgressIndicator()),
      error: (error, _) => _MessagePage(
        child: Text('Could not open the change log.\n$error',
            textAlign: TextAlign.center),
      ),
      data: (value) => value.canRead
          ? _ChangeLogPage(
              // a new business starts with fresh filters
              key: ValueKey(business.id),
              businessId: business.id,
              businessName: business.name,
              setup: value,
            )
          : const _MessagePage(
              child: Text('Only the owner and admins can see the change log.'),
            ),
    );
  }
}

/// Page with only a spinner or a message.
class _MessagePage extends StatelessWidget {
  const _MessagePage({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: CustomAppBar(title: 'Change log'),
      body: Center(
        child: Padding(padding: const EdgeInsets.all(24), child: child),
      ),
    );
  }
}

/// What to put in the Excel file.
enum _ExportScope { tab, section, everything }

class _ChangeLogPage extends ConsumerStatefulWidget {
  const _ChangeLogPage({
    super.key,
    required this.businessId,
    required this.businessName,
    required this.setup,
  });

  final String businessId;
  final String businessName;
  final ChangeLogSetup setup;

  @override
  ConsumerState<_ChangeLogPage> createState() => _ChangeLogPageState();
}

class _ChangeLogPageState extends ConsumerState<_ChangeLogPage> {
  ChangeLogSection _section = kChangeLogSections.first;

  // Filters. Start with the last 30 days.
  late DateTime _from;
  late DateTime _to;
  String? _action;
  String? _actorUid;
  bool _showAutomatic = false;
  bool _showLines = true;
  String _search = '';
  final _searchController = TextEditingController();

  bool _showFilters = false;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _to = DateTime(now.year, now.month, now.day);
    _from = DateTime(now.year, now.month, now.day - 30);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  ChangeLogFilter get _filter => ChangeLogFilter(
        from: _from,
        to: _to,
        action: _action,
        actorUid: _actorUid,
        search: _search,
        showAutomatic: _showAutomatic,
        showLines: _showLines,
      );

  /// Tabs of a section. KOT and Tables only for restaurants.
  List<ChangeLogArea> _areasOf(ChangeLogSection section) => section.areas
      .where((a) => !a.restaurantOnly || widget.setup.showRestaurantTabs)
      .toList();

  Future<void> _pickPeriod() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      // firstDate: DateTime(2024), // [kept from before]
      firstDate:
          DateTime(now.year - 1, now.month, now.day), // kept for one year
      lastDate: now,
      initialDateRange: DateTimeRange(start: _from, end: _to),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _from = picked.start;
      _to = picked.end;
    });
  }

  Future<void> _export(_ExportScope scope, ChangeLogArea currentArea) async {
    final section = _section;
    final filter = _filter;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _exporting = true);

    String message;
    try {
      final entries = await ref.read(changeLogRepositoryProvider).fetchAll(
            businessId: widget.businessId,
            filter: filter,
            section: scope == _ExportScope.everything ? null : section.key,
            area: scope == _ExportScope.tab ? currentArea.key : null,
          );

      if (entries.isEmpty) {
        message = 'Nothing to download for these filters.';
      } else {
        final scopeText = switch (scope) {
          _ExportScope.tab => '${section.label} - ${currentArea.label}',
          _ExportScope.section => 'All tabs of ${section.label}',
          _ExportScope.everything => 'All sections',
        };
        final bytes = Uint8List.fromList(buildChangeLogExcel(
          entries: entries,
          businessName: widget.businessName,
          scope: scopeText,
          filter: filter,
          changedBy: widget.setup.members[filter.actorUid] ?? 'Everyone',
        ));
        // [kept from before] final saved = await _saveFile(bytes);
        final where = await _saveFile(bytes);
        final limitNote = entries.length >= ChangeLogRepository.maxExportEntries
            ? ' Only the newest ${entries.length} entries fit, pick a shorter period.'
            : '';
        // [kept from before]
        // message = saved
        //     ? 'Excel file saved (${entries.length} entries).$limitNote'
        //     : 'Not saved (cancelled).';
        message = '$where (${entries.length} entries).$limitNote';
      }
    } catch (error) {
      message = 'Download failed: $error';
    }

    if (!mounted) return;
    setState(() => _exporting = false);
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  /// Same way as the CSV download (D-64): browser download on web,
  /// Downloads/TradeFlow on desktop, share sheet on phones.
  /// Returns where the file went, for the message.
  Future<String> _saveFile(Uint8List bytes) {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    return CsvExportService.saveBytes(
      bytes: bytes,
      fileName: 'change_log_$today.xlsx',
      mimeType:
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
  }

  // ↓↓ [kept from before] file_saver version
  // /// Same way as the CSV download (D-64): the browser downloads it,
  // /// phones and desktop show the system Save dialog.
  // Future<bool> _saveFile(Uint8List bytes) async {
  // final today = DateTime.now().toIso8601String().substring(0, 10);
  // final name = 'change_log_$today';
  // if (kIsWeb) {
  // await FileSaver.instance.saveFile(
  // name: name,
  // bytes: bytes,
  // fileExtension: 'xlsx',
  // mimeType: MimeType.microsoftExcel,
  // );
  // return true;
  // }
  // final path = await FileSaver.instance.saveAs(
  // name: name,
  // bytes: bytes,
  // fileExtension: 'xlsx',
  // mimeType: MimeType.microsoftExcel,
  // );
  // return path != null && path.isNotEmpty;
  // }
  // ↑↑ [kept from before] end

  @override
  Widget build(BuildContext context) {
    final areas = _areasOf(_section);
    final filter = _filter;

    return DefaultTabController(
      // A new key per section, because the number of tabs differs
      key: ValueKey(_section.key),
      length: areas.length,
      child: Scaffold(
        appBar: CustomAppBar(
          title: 'Change log',
          actions: [
            IconButton(
              tooltip: _showFilters ? 'Hide filters' : 'Show filters',
              icon: Icon(_showFilters
                  ? Icons.filter_alt_off_outlined
                  : Icons.filter_alt_outlined),
              onPressed: () => setState(() => _showFilters = !_showFilters),
            ),
            if (_exporting)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14),
                child: Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            else
              // Builder: gives a context below DefaultTabController
              Builder(
                builder: (tabContext) => PopupMenuButton<_ExportScope>(
                  tooltip: 'Download Excel',
                  icon: const Icon(Icons.download_outlined),
                  onSelected: (scope) => _export(
                    scope,
                    areas[DefaultTabController.of(tabContext).index],
                  ),
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: _ExportScope.tab,
                      child: Text('Excel: this tab'),
                    ),
                    PopupMenuItem(
                      value: _ExportScope.section,
                      child: Text('Excel: all of ${_section.label}'),
                    ),
                    const PopupMenuItem(
                      value: _ExportScope.everything,
                      child: Text('Excel: all sections'),
                    ),
                  ],
                ),
              ),
          ],
        ),
        body: Column(
          children: [
            if (!widget.setup.isOn) const _LogIsOffNote(),
            _sectionChips(),
            if (_showFilters) _filterBar(),
            TabBar(
              isScrollable: true,
              // The tabs are on the page, not on the app bar: set readable colours
              labelColor: Theme.of(context).colorScheme.primary,
              unselectedLabelColor:
                  Theme.of(context).colorScheme.onSurfaceVariant,
              tabs: [for (final a in areas) Tab(text: a.label)],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  for (final a in areas)
                    _ChangeList(
                      // a new filter = a new list that loads again
                      key: ValueKey('${a.key}|${filter.key}'),
                      businessId: widget.businessId,
                      area: a.key,
                      filter: filter,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(
        children: [
          for (final s in kChangeLogSections)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(s.label),
                selected: s.key == _section.key,
                onSelected: (_) => setState(() => _section = s),
              ),
            ),
        ],
      ),
    );
  }

  /// Two fields per row on wide screens, one on phones (R-41).
  Widget _filterBar() {
    // Never taller than about half the screen, so the list stays visible on phones
    final maxHeight = MediaQuery.sizeOf(context).height * 0.45;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: ResponsiveFields(
          children: [
            InkWell(
              onTap: _pickPeriod,
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Period',
                  suffixIcon: Icon(Icons.date_range_outlined),
                ),
                child: Text('${formatLogDate(_from)} - ${formatLogDate(_to)}'),
              ),
            ),
            TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                labelText: 'Search number, code or name',
                suffixIcon: IconButton(
                  tooltip: 'Search',
                  icon: const Icon(Icons.search),
                  onPressed: () =>
                      setState(() => _search = _searchController.text),
                ),
              ),
              onSubmitted: (text) => setState(() => _search = text),
            ),
            DropdownButtonFormField<String?>(
              value: _action,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Action'),
              items: [
                const DropdownMenuItem(value: null, child: Text('All')),
                for (final a in kChangeLogActions.entries)
                  DropdownMenuItem(value: a.key, child: Text(a.value)),
              ],
              onChanged: (value) => setState(() => _action = value),
            ),
            DropdownButtonFormField<String?>(
              value: _actorUid,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Changed by'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Everyone')),
                for (final m in widget.setup.members.entries)
                  DropdownMenuItem(
                    value: m.key,
                    child: Text(m.value, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (value) => setState(() => _actorUid = value),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Show item lines'),
              value: _showLines,
              onChanged: (value) => setState(() => _showLines = value),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Show automatic changes'),
              subtitle: const Text('Stock and balances updated by the system'),
              value: _showAutomatic,
              onChanged: (value) => setState(() => _showAutomatic = value),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown on top while the switch in the Admin screen is off.
class _LogIsOffNote extends StatelessWidget {
  const _LogIsOffNote();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      color: colors.secondaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Text(
        'The change log is off. New changes are not recorded. '
        'Turn it on in the Admin screen.',
        style: TextStyle(color: colors.onSecondaryContainer),
      ),
    );
  }
}

/// The list of one tab. Loads 50 entries at a time.
class _ChangeList extends ConsumerStatefulWidget {
  const _ChangeList({
    super.key,
    required this.businessId,
    required this.area,
    required this.filter,
  });

  final String businessId;
  final String area;
  final ChangeLogFilter filter;

  @override
  ConsumerState<_ChangeList> createState() => _ChangeListState();
}

class _ChangeListState extends ConsumerState<_ChangeList> {
  final _entries = <ChangeLogEntry>[];
  bool _loading = true;
  bool _hasMore = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load(refresh: true);
  }

  Future<void> _load({bool refresh = false}) async {
    try {
      final page = await ref.read(changeLogRepositoryProvider).fetch(
            businessId: widget.businessId,
            filter: widget.filter,
            area: widget.area,
            beforeId: refresh || _entries.isEmpty ? null : _entries.last.id,
          );
      if (!mounted) return;
      setState(() {
        if (refresh) _entries.clear();
        _entries.addAll(page);
        _hasMore = page.length == ChangeLogRepository.pageSize;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  void _loadAgain({bool refresh = false}) {
    setState(() {
      _loading = true;
      _error = null;
    });
    _load(refresh: refresh);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _entries.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: () => _load(refresh: true),
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: _entries.length + 1,
        itemBuilder: (context, index) => index < _entries.length
            ? _ChangeTile(
                key: ValueKey(_entries[index].id),
                entry: _entries[index],
              )
            : _bottom(),
      ),
    );
  }

  /// Last row: error, "nothing here", spinner or "Load more".
  Widget _bottom() {
    final Widget child;
    if (_error != null) {
      child = Column(
        children: [
          Text('Could not load the changes.\n$_error',
              textAlign: TextAlign.center),
          TextButton(
            onPressed: () => _loadAgain(refresh: _entries.isEmpty),
            child: const Text('Try again'),
          ),
        ],
      );
    } else if (_entries.isEmpty) {
      child = const Text('No changes for this period and these filters.',
          textAlign: TextAlign.center);
    } else if (_loading) {
      child = const CircularProgressIndicator();
    } else if (_hasMore) {
      child = TextButton(
        onPressed: _loadAgain,
        child: const Text('Load more'),
      );
    } else {
      child = const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(child: child),
    );
  }
}

/// One change. Tap to see the old and new values.
class _ChangeTile extends StatelessWidget {
  const _ChangeTile({super.key, required this.entry});
  final ChangeLogEntry entry;

  IconData get _icon => switch (entry.action) {
        'created' => Icons.add_circle_outline,
        'cancelled' => Icons.block,
        'deleted' => Icons.delete_outline,
        'restored' => Icons.restore,
        'removed' => Icons.delete_forever_outlined,
        _ => Icons.edit_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final action = kChangeLogActions[entry.action] ?? entry.action;
    final record = entry.recordLabel.isNotEmpty
        ? entry.recordLabel
        : (entry.parentLabel.isNotEmpty ? entry.parentLabel : '(no name)');

    final who = entry.actorRole.isEmpty
        ? entry.actorName
        : '${entry.actorName} (${entry.actorRole})';
    final details = [
      if (entry.isLine) 'Item line of ${entry.parentLabel}',
      if (!entry.isLine &&
          entry.parentLabel.isNotEmpty &&
          entry.parentLabel != record)
        'For ${entry.parentLabel}',
      '${formatLogTime(entry.changedAt)} by $who',
      if (entry.isAutomatic) 'Automatic',
    ];

    return ExpansionTile(
      leading: Icon(_icon),
      title: Text('$action: $record',
          maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(details.join('\n')),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        for (final field in entry.fields) _FieldRow(entry: entry, field: field),
      ],
    );
  }
}

/// Field name with its old and new value.
class _FieldRow extends StatelessWidget {
  const _FieldRow({required this.entry, required this.field});
  final ChangeLogEntry entry;
  final ChangedField field;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final oldText = valueText(field.field, field.oldValue);
    final newText = valueText(field.field, field.newValue);

    // New and removed records have only one value per field
    final String values;
    if (entry.action == 'created') {
      values = newText;
    } else if (entry.action == 'removed') {
      values = oldText;
    } else {
      values = '$oldText  →  $newText';
    }

    final name = Text(
      fieldLabel(field.field),
      style: theme.textTheme.bodySmall
          ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: LayoutBuilder(
        builder: (context, box) => box.maxWidth >= 600
            // wide: name on the left, values on the right
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 220, child: name),
                  Expanded(child: Text(values)),
                ],
              )
            // phone: name above the values
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [name, Text(values)],
              ),
      ),
    );
  }
}
