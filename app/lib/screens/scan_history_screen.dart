import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart';

import '../models/allergen_model.dart';
import '../models/scan_model.dart';
import '../services/app_exception.dart';
import '../services/history_service.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../widgets/loading_widget.dart';
import '../widgets/pressable.dart';
import '../widgets/result_card.dart';
import '../widgets/state_views.dart';
import 'scan_results_screen.dart';
import 'scanner_screen.dart';

enum DateRange { all, today, week, month }

class ScanHistoryScreen extends StatefulWidget {
  const ScanHistoryScreen({super.key});

  @override
  State<ScanHistoryScreen> createState() => _ScanHistoryScreenState();
}

class _ScanHistoryScreenState extends State<ScanHistoryScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  ScanStatus? _status;
  DateRange _range = DateRange.all;
  List<ScanRecord> _scans = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  HistoryFilter get _filter {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final from = switch (_range) {
      DateRange.all => null,
      DateRange.today => today,
      DateRange.week => today.subtract(const Duration(days: 6)),
      DateRange.month => today.subtract(const Duration(days: 29)),
    };
    return HistoryFilter(query: _search.text, status: _status, from: from);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final scans = await AppScope.read(context).services.history.fetchScans(filter: _filter);
      if (mounted) setState(() => _scans = scans);
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _load);
  }

  Future<void> _delete(ScanRecord scan) async {
    final state = AppScope.read(context);
    final ok = await confirmDialog(context,
        title: 'Delete this scan?', message: '"${scan.productName}" will be removed from your history.',
        confirmLabel: 'Delete', destructive: true);
    if (!ok) return;
    try {
      await state.services.history.deleteScan(scan.id);
      if (!mounted) return;
      setState(() => _scans = _scans.where((s) => s.id != scan.id).toList());
      showAppSnack(context, 'Scan deleted.');
      state.refreshScans();
    } on AppException catch (e) {
      if (mounted) showAppSnack(context, e.message, error: true);
    }
  }

  Future<void> _clearAll() async {
    final state = AppScope.read(context);
    final userId = state.services.auth.currentUser?.id;
    if (userId == null) return;
    final ok = await confirmDialog(context,
        title: 'Clear all history?',
        message: 'Every saved scan will be permanently deleted. This cannot be undone.',
        confirmLabel: 'Clear history',
        destructive: true);
    if (!ok) return;
    try {
      await state.services.history.clearHistory(userId);
      if (!mounted) return;
      setState(() => _scans = const []);
      showAppSnack(context, 'Your scan history was cleared.');
      state.refreshScans();
    } on AppException catch (e) {
      if (mounted) showAppSnack(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = !_filter.isEmpty;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan history'),
        actions: [
          if (_scans.isNotEmpty && !filtered)
            IconButton(
              tooltip: 'Clear all history',
              onPressed: _clearAll,
              icon: const Icon(Icons.delete_sweep_rounded),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: TextField(
              controller: _search,
              onChanged: _onSearch,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search product or ingredient',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _search.clear();
                          _load();
                        },
                      ),
              ),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                _FilterChip(
                  label: 'All results',
                  selected: _status == null,
                  onTap: () {
                    setState(() => _status = null);
                    _load();
                  },
                ),
                for (final s in ScanStatus.values)
                  _FilterChip(
                    label: s.shortLabel,
                    icon: s.icon,
                    color: s.color,
                    selected: _status == s,
                    onTap: () {
                      setState(() => _status = _status == s ? null : s);
                      _load();
                    },
                  ),
                const SizedBox(width: 8),
                PopupMenuButton<DateRange>(
                  tooltip: 'Filter by date',
                  initialValue: _range,
                  onSelected: (r) {
                    setState(() => _range = r);
                    _load();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: DateRange.all, child: Text('Any time')),
                    PopupMenuItem(value: DateRange.today, child: Text('Today')),
                    PopupMenuItem(value: DateRange.week, child: Text('Last 7 days')),
                    PopupMenuItem(value: DateRange.month, child: Text('Last 30 days')),
                  ],
                  child: Chip(
                    avatar: const Icon(Icons.calendar_month_rounded, size: 18),
                    label: Text(switch (_range) {
                      DateRange.all => 'Any time',
                      DateRange.today => 'Today',
                      DateRange.week => 'Last 7 days',
                      DateRange.month => 'Last 30 days',
                    }),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Expanded(child: _body(filtered)),
        ],
      ),
    );
  }

  Widget _body(bool filtered) {
    if (_loading && _scans.isEmpty) return const LoadingWidget(message: 'Loading your scans…');
    if (_error != null && _scans.isEmpty) return ErrorView(message: _error!, onRetry: _load);
    if (_scans.isEmpty) {
      return filtered
          ? const EmptyState(title: 'No matching scans', message: 'Try a different search or filter.')
          : EmptyState(
              title: 'No saved scans yet',
              message: 'Scan a label and tap "Save scan" to keep it here.',
              actionLabel: 'Scan food',
              icon: Icons.document_scanner_rounded,
              onAction: () => startScanFlow(context),
            );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        itemCount: _scans.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          final scan = _scans[i];
          return Dismissible(
            key: ValueKey(scan.id),
            direction: DismissDirection.endToStart,
            confirmDismiss: (_) async {
              await _delete(scan);
              return false; // the list is updated by _delete
            },
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 24),
              decoration: BoxDecoration(color: AppColors.dangerSoft, borderRadius: BorderRadius.circular(20)),
              child: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
            ),
            child: _ScanTile(
              scan: scan,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => ScanResultsScreen.fromRecord(scan)),
              ),
              onDelete: () => _delete(scan),
            ).animate().fadeIn(delay: (30 * i.clamp(0, 10)).ms, duration: 280.ms),
          );
        },
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onTap, this.icon, this.color});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        selected: selected,
        onSelected: (_) => onTap(),
        showCheckmark: false,
        avatar: icon == null ? null : Icon(icon, size: 18, color: selected ? AppColors.white : color),
        label: Text(label),
        labelStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: selected ? AppColors.white : AppColors.deepNavy,
            ),
      ),
    );
  }
}

class _ScanTile extends StatelessWidget {
  const _ScanTile({required this.scan, required this.onTap, required this.onDelete});

  final ScanRecord scan;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final count = scan.detectedAllergens.length;
    return Pressable(
      onTap: onTap,
      child: SectionCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 4, 14),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: scan.status.softColor, borderRadius: BorderRadius.circular(14)),
              child: Icon(scan.status.icon, color: scan.status.color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(scan.productName, style: text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(
                    '${DateFormat('d MMM y, h:mm a').format(scan.createdAt)}'
                    '${scan.profileName == null ? '' : ' · ${scan.profileName}'}',
                    style: text.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      StatusBadge(status: scan.status, compact: true),
                      const SizedBox(width: 8),
                      if (count > 0)
                        Flexible(
                          child: Text('$count allergen${count == 1 ? '' : 's'}',
                              style: text.labelMedium, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Delete ${scan.productName}',
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ],
        ),
      ),
    );
  }
}
