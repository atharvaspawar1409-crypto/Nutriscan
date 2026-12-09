import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/allergy_profile_model.dart';
import '../services/app_exception.dart';
import '../services/product_service.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/loading_widget.dart';
import '../widgets/state_views.dart';

/// Safe alternatives: real products whose listed ingredients don't include any of the
/// profile's allergens. Products come from Open Food Facts (checked by the NutriScan server)
/// and from the curated `products` table, if it has records. Nothing is generated or guessed.
class AlternativesScreen extends StatefulWidget {
  const AlternativesScreen({super.key, this.profile, this.initialQuery});

  /// The profile to check against. Defaults to the active profile.
  final AllergyProfile? profile;

  /// Search to run straight away, e.g. the name of a product that was just scanned.
  final String? initialQuery;

  @override
  State<AlternativesScreen> createState() => _AlternativesScreenState();
}

class _AlternativesScreenState extends State<AlternativesScreen> {
  static const _suggestions = ['Biscuits', 'Breakfast cereal', 'Chocolate', 'Chips', 'Namkeen', 'Bread', 'Noodles'];
  static const _minQuery = 2;

  final _search = TextEditingController();
  Timer? _debounce;
  List<Product> _products = const [];
  int _checkedCount = 0;
  String _note = '';
  String _searchedFor = '';
  bool _loading = false;
  String? _error;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialQuery?.trim() ?? '';
    if (initial.length >= _minQuery) {
      _search.text = initial;
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  AllergyProfile? get _profile => widget.profile ?? AppScope.read(context).activeProfile;

  void _searchFor(String query) {
    _search.text = query;
    _search.selection = TextSelection.collapsed(offset: query.length);
    FocusScope.of(context).unfocus();
    _load();
  }

  Future<void> _load() async {
    _debounce?.cancel();
    final query = _search.text.trim();
    final profile = _profile;
    if (query.length < _minQuery || profile == null) {
      setState(() {
        _products = const [];
        _searchedFor = '';
        _error = null;
      });
      return;
    }
    final id = ++_requestId;
    setState(() {
      _loading = true;
      _error = null;
    });
    final services = AppScope.read(context).services;
    List<Product> found = [];
    var checked = 0;
    var note = '';
    String? error;
    // Open Food Facts suggestions (already checked against the profile by the server)
    try {
      final page = await services.api.findAlternatives(query: query, allergens: profile.allergens);
      found = [...page.products];
      checked = page.checkedCount;
      note = page.note;
    } on AppException catch (e) {
      error = e.message;
    }
    // Curated records, if any exist. Only keep the ones that don't list the profile's allergens.
    try {
      final curated = await services.products.search(query);
      found.insertAll(0, curated.where((p) => p.conflictsWith(profile.allergens).isEmpty));
    } on AppException {
      // The curated table is optional; Open Food Facts results are still useful on their own.
    }
    if (!mounted || id != _requestId) return;
    setState(() {
      _loading = false;
      _searchedFor = query;
      _products = found;
      _checkedCount = checked;
      _note = note;
      _error = found.isEmpty ? error : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final profile = widget.profile ?? state.activeProfile;
    final text = Theme.of(context).textTheme;

    if (profile == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Safe alternatives')),
        body: const EmptyState(
          title: 'Choose an allergy profile first',
          message: 'Alternatives are checked against a profile\'s allergens. Create or select a profile in '
              'Allergy Profiles, then come back here.',
        ),
      );
    }

    final allergenText = profile.allergens.isEmpty ? 'no allergens selected' : profile.allergens.join(', ');
    return Scaffold(
      appBar: AppBar(title: const Text('Safe alternatives')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
            child: TextField(
              key: const Key('alternatives_search'),
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _load(),
              onChanged: (_) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 700), _load);
                setState(() {});
              },
              decoration: InputDecoration(
                hintText: 'What are you looking for? (e.g. biscuits)',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => _searchFor(''),
                      ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 2, 24, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Checking for ${profile.profileName}: avoids $allergenText',
                  style: text.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
          ),
          Expanded(child: _body(context)),
        ],
      ),
    );
  }

  Widget _body(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (_loading) return const LoadingWidget(message: 'Checking products against your allergens…');
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);
    if (_searchedFor.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          Text('Search for a type of food', style: text.titleMedium),
          const SizedBox(height: 6),
          Text(
            'NutriScan looks up real products in Open Food Facts, a free public food database, and only shows '
            'ones whose listed ingredients and allergen information don\'t include your allergens.',
            style: text.bodyMedium,
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in _suggestions) ActionChip(label: Text(s), onPressed: () => _searchFor(s)),
            ],
          ),
        ],
      );
    }
    if (_products.isEmpty) {
      return EmptyState(
        title: 'No suitable products found',
        message: _checkedCount == 0
            ? 'No products with an English ingredient list matched "$_searchedFor". Try a more general word, '
                'like "biscuits" or "cereal".'
            : 'We checked $_checkedCount products for "$_searchedFor", and each one listed at least one of your '
                'allergens, or a "may contain" warning. Try a different kind of food.',
        actionLabel: 'Search again',
        onAction: _load,
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
        children: [
          InfoBanner(
            tone: BannerTone.warning,
            title: 'Always check the packaging',
            message: _note.isNotEmpty
                ? _note
                : 'Recipes change, so always check the packaging before you buy or eat.',
          ),
          const SizedBox(height: 8),
          if (_checkedCount > 0)
            Text('${_products.length} of $_checkedCount products checked for "$_searchedFor" passed.',
                style: text.bodySmall),
          const SizedBox(height: 12),
          for (final p in _products) ...[
            _ProductCard(product: p),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product});

  final Product product;

  Future<void> _openSource(BuildContext context) async {
    final url = Uri.tryParse(product.sourceUrl ?? '');
    if (url == null) return;
    final opened = await launchUrl(url, mode: LaunchMode.externalApplication).catchError((_) => false);
    if (!opened && context.mounted) {
      showAppSnack(context, 'Couldn\'t open the browser. The address is ${product.sourceUrl}', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final date = product.lastVerifiedAt != null
        ? 'Verified ${DateFormat('d MMM y').format(product.lastVerifiedAt!)}'
        : product.lastUpdatedAt != null
            ? 'Record updated ${DateFormat('d MMM y').format(product.lastUpdatedAt!)}'
            : null;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                child: Container(
                  width: 64,
                  height: 64,
                  color: AppColors.iceBlue,
                  child: product.imageUrl == null
                      ? const Icon(Icons.inventory_2_outlined, color: AppColors.textBlue)
                      : Image.network(
                          product.imageUrl!,
                          fit: BoxFit.cover,
                          semanticLabel: product.name,
                          errorBuilder: (_, _, _) => const Icon(Icons.inventory_2_outlined, color: AppColors.textBlue),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(product.name, style: text.titleMedium),
                    if (product.brand != null) Text(product.brand!, style: text.bodySmall),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const InfoBanner(
            tone: BannerTone.success,
            message: 'None of your allergens were found in its listed ingredients or allergen information.',
          ),
          const SizedBox(height: 10),
          Text('Ingredients', style: text.titleSmall),
          Text(product.ingredientsText, style: text.bodyMedium, maxLines: 8, overflow: TextOverflow.ellipsis),
          if (product.mayContain.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('May contain: ${product.mayContain.join(', ')}', style: text.bodySmall),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  ['Source: ${product.sourceName}', ?date].join(' · '),
                  style: text.bodySmall,
                ),
              ),
              if (product.sourceUrl != null)
                TextButton.icon(
                  onPressed: () => _openSource(context),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('View record'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
