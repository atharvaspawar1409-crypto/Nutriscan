import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nutriscan/screens/alternatives_screen.dart';
import 'package:nutriscan/services/app_exception.dart';
import 'package:nutriscan/services/product_service.dart';

import 'helpers.dart';

Product offProduct(String code, String name) => Product.fromAlternative({
      'code': code,
      'name': name,
      'brand': 'Acme',
      'image_url': null,
      'ingredients_text': 'Rice flour, sunflower oil, salt.',
      'source_name': 'Open Food Facts',
      'source_url': 'https://world.openfoodfacts.org/product/$code',
      'last_modified': 1700000000,
    });

void main() {
  late TestHarness h;

  setUp(() {
    h = TestHarness();
    h.state.profiles = [profile('p1', 'Asha', ['milk', 'peanuts'], active: true)];
    when(() => h.products.search(any())).thenAnswer((_) async => const []);
  });

  testWidgets('asks for a profile when there is none', (tester) async {
    h.state.profiles = const [];
    await h.pump(tester, const AlternativesScreen());
    expect(find.text('Choose an allergy profile first'), findsOneWidget);
  });

  testWidgets('searches with the profile allergens and shows the products found', (tester) async {
    when(() => h.api.findAlternatives(query: any(named: 'query'), allergens: any(named: 'allergens')))
        .thenAnswer((_) async => AlternativesPage(
              products: [offProduct('1', 'Rice crackers')],
              checkedCount: 12,
              note: 'Always check the packaging before you buy or eat.',
            ));
    await h.pump(tester, const AlternativesScreen());
    expect(find.text('Search for a type of food'), findsOneWidget);

    await tester.tap(find.text('Biscuits'));
    await settle(tester);

    verify(() => h.api.findAlternatives(query: 'Biscuits', allergens: ['milk', 'peanuts'])).called(1);
    expect(find.text('Rice crackers'), findsOneWidget);
    expect(find.text('1 of 12 products checked for "Biscuits" passed.'), findsOneWidget);
    expect(find.textContaining('Source: Open Food Facts'), findsOneWidget);
    expect(find.text('View record'), findsOneWidget);
  });

  testWidgets('says honestly when nothing suitable was found', (tester) async {
    when(() => h.api.findAlternatives(query: any(named: 'query'), allergens: any(named: 'allergens')))
        .thenAnswer((_) async => const AlternativesPage(products: [], checkedCount: 9, note: ''));
    await h.pump(tester, const AlternativesScreen(initialQuery: 'peanut butter'));
    expect(find.text('No suitable products found'), findsOneWidget);
    expect(find.textContaining('We checked 9 products'), findsOneWidget);
  });

  testWidgets('curated products that list a profile allergen are left out', (tester) async {
    when(() => h.api.findAlternatives(query: any(named: 'query'), allergens: any(named: 'allergens')))
        .thenAnswer((_) async => const AlternativesPage(products: [], checkedCount: 0, note: ''));
    when(() => h.products.search(any())).thenAnswer((_) async => [
          Product(id: 'a', name: 'Milk biscuit', ingredientsText: 'Flour, milk.', containsAllergens: const ['milk'],
              mayContain: const [], sourceName: 'Pack', lastVerifiedAt: DateTime(2026)),
          Product(id: 'b', name: 'Oat biscuit', ingredientsText: 'Oats, sugar.', containsAllergens: const [],
              mayContain: const [], sourceName: 'Pack', lastVerifiedAt: DateTime(2026)),
        ]);
    await h.pump(tester, const AlternativesScreen(initialQuery: 'biscuit'));
    expect(find.text('Oat biscuit'), findsOneWidget);
    expect(find.text('Milk biscuit'), findsNothing);
  });

  testWidgets('shows the server error with a retry', (tester) async {
    when(() => h.api.findAlternatives(query: any(named: 'query'), allergens: any(named: 'allergens')))
        .thenThrow(const AppException('The product database couldn\'t be reached.'));
    await h.pump(tester, const AlternativesScreen(initialQuery: 'chips'));
    expect(find.text('The product database couldn\'t be reached.'), findsOneWidget);
    expect(find.textContaining('Try again'), findsOneWidget);
  });
}
