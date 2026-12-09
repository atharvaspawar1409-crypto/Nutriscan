import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../models/user_model.dart';
import '../services/app_exception.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../widgets/loading_widget.dart';
import '../widgets/state_views.dart';

/// Real notifications only (created by the database when something happens).
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<AppNotification> _items = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final service = AppScope.read(context).services.notifications;
    try {
      final items = await service.fetch();
      if (!mounted) return;
      setState(() => _items = items);
      if (items.any((n) => !n.isRead)) await service.markAllRead();
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _delete(AppNotification n) async {
    try {
      await AppScope.read(context).services.notifications.delete(n.id);
      if (mounted) setState(() => _items = _items.where((i) => i.id != n.id).toList());
    } on AppException catch (e) {
      if (mounted) showAppSnack(context, e.message, error: true);
    }
  }

  IconData _icon(String type) => switch (type) {
        'scan' => Icons.fact_check_rounded,
        'profile' => Icons.family_restroom_rounded,
        _ => Icons.person_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: _loading && _items.isEmpty
          ? const LoadingWidget()
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : _items.isEmpty
                  ? const EmptyState(
                      title: 'You\'re all caught up',
                      message: 'Updates about your account, profiles and saved scans will appear here.',
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                        itemCount: _items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, i) {
                          final n = _items[i];
                          return SectionCard(
                            padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CircleAvatar(
                                  backgroundColor: AppColors.iceBlue,
                                  child: Icon(_icon(n.type), color: AppColors.primaryBlue, size: 20),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(n.title, style: text.titleSmall),
                                      if (n.body.isNotEmpty) Text(n.body, style: text.bodyMedium),
                                      const SizedBox(height: 4),
                                      Text(DateFormat('d MMM, h:mm a').format(n.createdAt), style: text.bodySmall),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Dismiss notification',
                                  onPressed: () => _delete(n),
                                  icon: const Icon(Icons.close_rounded, size: 20),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
