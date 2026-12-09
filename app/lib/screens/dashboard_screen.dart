import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart';

import '../models/scan_model.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/app_logo.dart';
import '../widgets/feature_card.dart';
import '../widgets/mascot_widget.dart';
import '../widgets/pressable.dart';
import '../widgets/result_card.dart';
import '../widgets/state_views.dart';
import 'allergy_profile_screen.dart';
import 'alternatives_screen.dart';
import 'notifications_screen.dart';
import 'nutrition_insights_screen.dart';
import 'scan_history_screen.dart';
import 'scan_results_screen.dart';
import 'scanner_screen.dart';
import 'settings_screen.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  void _open(BuildContext context, Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final text = Theme.of(context).textTheme;
    final firstName = state.user?.firstName ?? '';
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 900 ? 3 : 2;

    final features = [
      (Icons.document_scanner_rounded, 'Scan Food', 'Check a label now', AppColors.primaryBlue,
          () => startScanFlow(context)),
      (Icons.family_restroom_rounded, 'Allergy Profiles', 'You and your family', const Color(0xFF7A6FD0),
          () => _open(context, const AllergyProfileScreen())),
      (Icons.history_rounded, 'Scan History', 'Your saved scans', const Color(0xFF3E9C9C),
          () => _open(context, const ScanHistoryScreen())),
      (Icons.swap_horiz_rounded, 'Safe Alternatives', 'Products without your allergens', AppColors.success,
          () => _open(context, const AlternativesScreen())),
      (Icons.menu_book_rounded, 'Nutrition Insights', 'Learn to read labels', const Color(0xFFD08A3E),
          () => _open(context, const NutritionInsightsScreen())),
      (Icons.settings_rounded, 'Settings', 'Account and privacy', AppColors.textBlue,
          () => _open(context, const SettingsScreen())),
    ];

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.primaryBlue,
          onRefresh: state.refreshAll,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 0),
                sliver: SliverToBoxAdapter(child: _Header(firstName: firstName)),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                sliver: SliverList.list(
                  children: [
                    if (state.loadError != null) ...[
                      InfoBanner(
                        tone: BannerTone.warning,
                        title: 'Couldn\'t refresh',
                        message: '${state.loadError} Pull down to try again.',
                      ),
                      const SizedBox(height: 14),
                    ],
                    _HeroCard(onScan: () => startScanFlow(context))
                        .animate()
                        .fadeIn(duration: 450.ms)
                        .slideY(begin: 0.08, curve: Curves.easeOut),
                    const SizedBox(height: 16),
                    _StatsRow(
                      loading: state.loading && state.user == null,
                      profiles: state.profiles.length,
                      scans: state.scanCount,
                      activeProfile: state.activeProfile?.profileName,
                      onProfiles: () => _open(context, const AllergyProfileScreen()),
                      onScans: () => _open(context, const ScanHistoryScreen()),
                    ).animate().fadeIn(delay: 120.ms, duration: 450.ms),
                    const SizedBox(height: 16),
                    if (state.latestScan != null)
                      _RecentScanCard(
                        scan: state.latestScan!,
                        onTap: () => _open(context, ScanResultsScreen.fromRecord(state.latestScan!)),
                      ).animate().fadeIn(delay: 200.ms, duration: 450.ms)
                    else if (!state.loading)
                      _NoScansYet(onScan: () => startScanFlow(context)),
                    const SizedBox(height: 22),
                    Text('Explore', style: text.titleLarge),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                sliver: SliverGrid.builder(
                  itemCount: features.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisSpacing: 14,
                    crossAxisSpacing: 14,
                    mainAxisExtent: 158,
                  ),
                  itemBuilder: (context, i) {
                    final f = features[i];
                    return FeatureCard(
                      icon: f.$1,
                      title: f.$2,
                      description: f.$3,
                      accent: f.$4,
                      onTap: f.$5,
                    ).animate().fadeIn(delay: (80 * i).ms, duration: 380.ms).scale(
                          begin: const Offset(0.96, 0.96),
                          curve: Curves.easeOut,
                        );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.firstName});

  final String firstName;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final text = Theme.of(context).textTheme;
    final hour = DateTime.now().hour;
    final greeting = hour < 12 ? 'Good morning' : (hour < 17 ? 'Good afternoon' : 'Good evening');
    return Row(
      children: [
        const AppLogo(size: 42),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(greeting, style: text.bodySmall),
              Text(
                firstName.isEmpty ? 'Welcome' : 'Hi, $firstName',
                style: text.titleLarge,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: state.unreadNotifications > 0
              ? 'Notifications, ${state.unreadNotifications} unread'
              : 'Notifications',
          onPressed: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
            state.refreshNotifications();
          },
          icon: Badge(
            isLabelVisible: state.unreadNotifications > 0,
            label: Text('${state.unreadNotifications}'),
            backgroundColor: AppColors.danger,
            child: const Icon(Icons.notifications_none_rounded, color: AppColors.deepNavy),
          ),
        ),
        PopupMenuButton<String>(
          tooltip: 'Account menu',
          position: PopupMenuPosition.under,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall)),
          onSelected: (value) async {
            if (value == 'settings') {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()));
            } else if (value == 'logout') {
              final ok = await confirmDialog(context,
                  title: 'Log out?', message: 'You can log back in at any time.', confirmLabel: 'Log out');
              if (ok) await state.services.auth.signOut();
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'settings', child: ListTile(leading: Icon(Icons.person_rounded), title: Text('Profile & settings'))),
            PopupMenuItem(value: 'logout', child: ListTile(leading: Icon(Icons.logout_rounded), title: Text('Log out'))),
          ],
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: CircleAvatar(
              radius: 20,
              backgroundColor: AppColors.powderBlue,
              child: Text(
                state.user?.initials ?? '',
                style: text.titleSmall?.copyWith(color: AppColors.deepNavy),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.onScan});

  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 12, 20),
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(AppTheme.radius + 6),
        boxShadow: const [BoxShadow(color: Color(0x3319365C), blurRadius: 28, offset: Offset(0, 14))],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Discover What's Inside Your Food.",
                    style: text.headlineSmall?.copyWith(color: AppColors.white, height: 1.25)),
                const SizedBox(height: 8),
                Text('Scan ingredients and check them against your allergy profile.',
                    style: text.bodyMedium?.copyWith(color: AppColors.powderBlue)),
                const SizedBox(height: 16),
                Semantics(
                  button: true,
                  label: 'Scan food',
                  excludeSemantics: true,
                  child: Pressable(
                    onTap: onScan,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                      decoration: BoxDecoration(
                        color: AppColors.white,
                        borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.document_scanner_rounded, color: AppColors.deepNavy, size: 20),
                          const SizedBox(width: 8),
                          Text('Scan Food', style: text.labelLarge?.copyWith(color: AppColors.deepNavy)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const MascotWidget(size: 104, mood: MascotMood.happy)
              .animate(onPlay: (c) => c.repeat(reverse: true))
              .moveY(begin: 0, end: -8, duration: 1800.ms, curve: Curves.easeInOut),
        ],
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({
    required this.loading,
    required this.profiles,
    required this.scans,
    required this.activeProfile,
    required this.onProfiles,
    required this.onScans,
  });

  final bool loading;
  final int profiles;
  final int scans;
  final String? activeProfile;
  final VoidCallback onProfiles;
  final VoidCallback onScans;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _StatTile(
            icon: Icons.family_restroom_rounded,
            value: loading ? '–' : '$profiles',
            label: profiles == 1 ? 'Allergy profile' : 'Allergy profiles',
            caption: activeProfile == null ? 'None yet' : 'Active: $activeProfile',
            onTap: onProfiles,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _StatTile(
            icon: Icons.fact_check_rounded,
            value: loading ? '–' : '$scans',
            label: scans == 1 ? 'Saved scan' : 'Saved scans',
            caption: 'View history',
            onTap: onScans,
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.value,
    required this.label,
    required this.caption,
    required this.onTap,
  });

  final IconData icon;
  final String value;
  final String label;
  final String caption;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: '$value $label. $caption',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: SectionCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: AppColors.iceBlue, borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: AppColors.primaryBlue, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(value, style: text.headlineSmall),
                    Text(label, style: text.labelMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(caption, style: text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentScanCard extends StatelessWidget {
  const _RecentScanCard({required this.scan, required this.onTap});

  final ScanRecord scan;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Pressable(
      onTap: onTap,
      child: SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('Recent scan', style: text.titleMedium),
                const Spacer(),
                StatusBadge(status: scan.status, compact: true),
              ],
            ),
            const SizedBox(height: 10),
            Text(scan.productName, style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            Text(
              '${DateFormat('d MMM y, h:mm a').format(scan.createdAt)}'
              '${scan.profileName == null ? '' : ' · ${scan.profileName}'}',
              style: text.bodySmall,
            ),
            if (scan.detectedAllergens.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Found: ${scan.detectedAllergens.join(', ')}',
                  style: text.bodyMedium?.copyWith(color: AppColors.dangerText)),
            ],
          ],
        ),
      ),
    );
  }
}

class _NoScansYet extends StatelessWidget {
  const _NoScansYet({required this.onScan});

  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SectionCard(
      child: Row(
        children: [
          const MascotWidget(size: 64, mood: MascotMood.curious),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('No scans yet', style: text.titleMedium),
                const SizedBox(height: 2),
                Text('Your most recent scan will appear here.', style: text.bodySmall),
              ],
            ),
          ),
          TextButton(onPressed: onScan, child: const Text('Scan')),
        ],
      ),
    );
  }
}
