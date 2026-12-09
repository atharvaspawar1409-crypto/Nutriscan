import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../services/app_exception.dart';
import '../services/product_service.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/loading_widget.dart';
import '../widgets/state_views.dart';

/// Alternative products, shown ONLY from verified records that include an ingredient
/// list and a named source. If no such records exist, an honest empty state is shown.
class AlternativesScreen extends StatefulWidget {
  const AlternativesScreen({super.key});

  @override
  State<AlternativesScreen> createState() => _AlternativesScreenState();
}

class _AlternativesScreenState extends State<AlternativesScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<Product> _products = const [];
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

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final products = await AppScope.read(context).services.products.search(_search.text);
      if (mounted) setState(() => _products = products);
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = AppScope.of(context).activeProfile;
    final allergens = profile?.allergens ?? const <String>[];
    final searching = _search.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Safe alternatives')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onChanged: (_) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 400), _load);
              },
              decoration: const InputDecoration(
                hintText: 'Search products or categories (e.g. biscuits)',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
          ),
          Expanded(
            child: _loading && _products.isEmpty
                ? const LoadingWidget(message: 'Looking for verified products…')
                : _error != null
                    ? ErrorView(message: _error!, onRetry: _load)
                    : _products.isEmpty
                        ? EmptyState(
                            title: searching ? 'No matching products' : 'Alternatives aren\'t available yet',
                            message: searching
                                ? 'No verified product matches your search.'
                                : 'NutriScan only suggests products when it has verified ingredient information '
                                    'from a named source. No verified product database is connected yet, so we '
                                    'won\'t guess. This section will fill in once one is added.',
                          )
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                            children: [
                              InfoBanner(
                                message: 'Product details come from the sources shown. Recipes change, so always '
                                    'check the packaging before you buy.',
                              ),
                              const SizedBox(height: 12),
                              for (final p in _products) ...[
                                _ProductCard(product: p, conflicts: p.conflictsWith(allergens)),
                                const SizedBox(height: 12),
                              ],
                            ],
                          ),
          ),
        ],
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product, required this.conflicts});

  final Product product;
  final List<String> conflicts;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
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
          if (conflicts.isNotEmpty)
            InfoBanner(
              tone: BannerTone.danger,
              message: 'Lists ${conflicts.join(', ')} from your active profile. Not a suitable alternative.',
            )
          else
            const InfoBanner(
              tone: BannerTone.info,
              message: 'Its record does not list your selected allergens. Verify the packaging before use.',
            ),
          const SizedBox(height: 10),
          Text('Ingredients', style: text.titleSmall),
          Text(product.ingredientsText, style: text.bodyMedium),
          if (product.mayContain.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('May contain: ${product.mayContain.join(', ')}', style: text.bodySmall),
          ],
          const SizedBox(height: 10),
          Text(
            'Source: ${product.sourceName} · Verified ${DateFormat('d MMM y').format(product.lastVerifiedAt)}',
            style: text.bodySmall,
          ),
        ],
      ),
    );
  }
}
