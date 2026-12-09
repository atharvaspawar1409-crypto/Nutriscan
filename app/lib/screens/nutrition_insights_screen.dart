import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../theme/app_colors.dart';
import '../widgets/state_views.dart';

class _Topic {
  const _Topic(this.icon, this.title, this.summary, this.points);

  final IconData icon;
  final String title;
  final String summary;
  final List<String> points;
}

const _topics = [
  _Topic(
    Icons.format_list_numbered_rounded,
    'Reading an ingredient list',
    'Ingredients are listed from the largest amount to the smallest.',
    [
      'The first few ingredients make up most of the product.',
      'Ingredients in brackets are part of a bigger ingredient, e.g. "chocolate (sugar, cocoa butter, milk powder)".',
      'Percentages (e.g. "wheat flour 62%") show how much of that ingredient is used.',
      'Additives may appear as names or codes, e.g. "emulsifier (322)" or "E322".',
    ],
  ),
  _Topic(
    Icons.campaign_rounded,
    'Allergen declarations',
    'Many countries require common allergens to be clearly declared.',
    [
      'Allergens are often shown in bold or CAPITALS inside the ingredient list.',
      'Some labels add a separate "Contains:" or "Allergy advice" line.',
      'Rules differ by country, so a missing "Contains" line does not mean an allergen is absent.',
      'In India, FSSAI labelling rules require declaration of common allergens.',
    ],
  ),
  _Topic(
    Icons.warning_amber_rounded,
    'Precautionary statements',
    '"May contain" warnings are about possible cross-contact, not recipe ingredients.',
    [
      '"May contain traces of nuts" means the product could have touched nuts during production.',
      '"Made in a facility that also handles milk" is a similar warning.',
      'These statements are usually voluntary, and their absence is not a guarantee.',
      'Whether to avoid such products is a decision to make with your doctor or allergist.',
    ],
  ),
  _Topic(
    Icons.label_outline_rounded,
    'Understanding food labels',
    'Labels carry more than ingredients.',
    [
      'Check the product name and variant: recipes can differ between flavours and sizes.',
      'Recipes change over time. Re-check products you buy regularly.',
      'Imported products may use different allergen names or label rules.',
      'If anything is unclear, contact the manufacturer using the details on the pack.',
    ],
  ),
  _Topic(
    Icons.analytics_outlined,
    'Nutrition labels',
    'The nutrition table shows energy and nutrients per 100 g and/or per serving.',
    [
      'Compare products using the "per 100 g" column, since serving sizes vary.',
      'Energy is shown in kcal (and sometimes kJ).',
      'Look at total sugars, saturated fat and sodium/salt to compare products.',
      'Nutrition information is general and is separate from allergen safety.',
    ],
  ),
  _Topic(
    Icons.translate_rounded,
    'Common ingredient terms',
    'Allergens can hide behind technical or regional names.',
    [
      'Milk: whey, casein, caseinate, lactose, ghee, paneer, khoa.',
      'Wheat: atta, maida, sooji/rava, semolina, durum, spelt.',
      'Egg: albumin, ovalbumin, lysozyme, mayonnaise.',
      'Sesame: til, gingelly, tahini. Peanut: groundnut, arachis oil.',
      'Lecithin (E322) can come from soy, egg or sunflower: check the source.',
    ],
  ),
];

/// General, educational label information. Not personalised advice.
class NutritionInsightsScreen extends StatelessWidget {
  const NutritionInsightsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Nutrition insights')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
        children: [
          const InfoBanner(
            icon: Icons.school_outlined,
            title: 'General information',
            message: 'These guides explain food labels in general. They are not medical advice and are separate '
                'from your personal scan results. Talk to a doctor or allergist about your own diet.',
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < _topics.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SectionCard(
                padding: EdgeInsets.zero,
                child: Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    leading: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(color: AppColors.iceBlue, borderRadius: BorderRadius.circular(12)),
                      child: Icon(_topics[i].icon, color: AppColors.primaryBlue),
                    ),
                    title: Text(_topics[i].title, style: text.titleSmall),
                    subtitle: Text(_topics[i].summary, style: text.bodySmall),
                    children: [
                      for (final p in _topics[i].points)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 7, right: 10),
                                child: Icon(Icons.circle, size: 6, color: AppColors.primaryBlue),
                              ),
                              Expanded(child: Text(p, style: text.bodyMedium?.copyWith(color: AppColors.deepNavy))),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ).animate().fadeIn(delay: (60 * i).ms, duration: 300.ms),
        ],
      ),
    );
  }
}
