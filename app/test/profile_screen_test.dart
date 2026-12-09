import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nutriscan/screens/allergy_profile_screen.dart';

import 'helpers.dart';

void main() {
  late TestHarness h;
  setUp(() => h = TestHarness());

  Finder nameField() =>
      find.descendant(of: find.byKey(const Key('profile_name')), matching: find.byType(TextFormField));

  group('Profile editor', () {
    testWidgets('requires a name and at least one allergen', (tester) async {
      await h.pump(tester, const ProfileEditorScreen());
      await tapVisible(tester, find.byKey(const Key('save_profile')));

      expect(find.text('Please give this profile a name.'), findsOneWidget);
      expect(find.byKey(const Key('selection_error')), findsOneWidget);
      verifyNever(() => h.allergy.createProfile(
          name: any(named: 'name'), allergens: any(named: 'allergens'), notes: any(named: 'notes'),
          makeActive: any(named: 'makeActive')));
    });

    testWidgets('chips toggle on and off and the count updates', (tester) async {
      await h.pump(tester, const ProfileEditorScreen());
      expect(find.text('0 selected'), findsOneWidget);

      await tapVisible(tester, find.byKey(const Key('chip_Peanuts')));
      await tapVisible(tester, find.byKey(const Key('chip_Milk')));
      expect(find.text('2 selected'), findsOneWidget);

      await tapVisible(tester, find.byKey(const Key('chip_Milk')));
      expect(find.text('1 selected'), findsOneWidget);
    });

    testWidgets('adds a custom allergen and blocks duplicates', (tester) async {
      await h.pump(tester, const ProfileEditorScreen());
      await tester.enterText(find.byKey(const Key('custom_allergen')), '  kiwi ');
      await tapVisible(tester, find.byKey(const Key('add_custom')));
      expect(find.text('Kiwi'), findsOneWidget);
      expect(find.text('1 selected'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('custom_allergen')), 'KIWI');
      await tapVisible(tester, find.byKey(const Key('add_custom')));
      expect(find.text('"KIWI" is already in this profile.'), findsOneWidget);
      expect(find.text('1 selected'), findsOneWidget);
    });

    testWidgets('first profile is created as the active one', (tester) async {
      when(() => h.allergy.createProfile(
              name: any(named: 'name'), allergens: any(named: 'allergens'), notes: any(named: 'notes'),
              makeActive: any(named: 'makeActive')))
          .thenAnswer((_) async => profile('1', 'Me', ['Peanuts'], active: true));
      await h.pump(tester, const ProfileEditorScreen());
      await tester.enterText(nameField(), 'Me');
      await tapVisible(tester, find.byKey(const Key('chip_Peanuts')));
      await tapVisible(tester, find.byKey(const Key('save_profile')));

      verify(() => h.allergy.createProfile(
          name: 'Me', allergens: ['Peanuts'], notes: any(named: 'notes'), makeActive: true)).called(1);
    });

    testWidgets('rejects a name already used by another profile', (tester) async {
      h.state.profiles = [profile('1', 'Mum', ['Milk'], active: true)];
      await h.pump(tester, const ProfileEditorScreen());
      await tester.enterText(nameField(), 'mum');
      await tapVisible(tester, find.byKey(const Key('chip_Eggs')));
      await tapVisible(tester, find.byKey(const Key('save_profile')));
      expect(find.text('You already have a profile with this name.'), findsOneWidget);
    });
  });

  group('Profile list', () {
    testWidgets('shows real profiles and switches the active one', (tester) async {
      final mum = profile('1', 'Mum', ['Milk'], active: true);
      final dad = profile('2', 'Dad', ['Peanuts', 'Sesame']);
      when(() => h.allergy.fetchProfiles()).thenAnswer((_) async => [mum, dad]);
      when(() => h.allergy.setActive(any())).thenAnswer((_) async {});
      h.state.profiles = [mum, dad];

      await h.pump(tester, const AllergyProfileScreen());
      expect(find.text('Mum'), findsWidgets);
      expect(find.text('Dad'), findsWidgets);

      await tapVisible(tester, find.text('Dad').first);
      verify(() => h.allergy.setActive('2')).called(1);
      expect(h.state.activeProfile?.id, '2');
    });

    testWidgets('shows an empty state with no profiles', (tester) async {
      when(() => h.allergy.fetchProfiles()).thenAnswer((_) async => []);
      await h.pump(tester, const AllergyProfileScreen());
      expect(find.text('Create your first profile'), findsOneWidget);
      expect(find.text('Mum'), findsNothing);
    });
  });
}
