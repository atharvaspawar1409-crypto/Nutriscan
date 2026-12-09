import 'package:material_ui/material_ui.dart';

/// The nine common allergens offered as quick-select chips.
class CommonAllergen {
  const CommonAllergen(this.name, this.icon, this.hint);

  final String name;
  final IconData icon;
  final String hint;
}

const commonAllergens = <CommonAllergen>[
  CommonAllergen('Peanuts', Icons.spa_rounded, 'Groundnuts, peanut oil, arachis'),
  CommonAllergen('Milk', Icons.local_drink_rounded, 'Whey, casein, ghee, butter, paneer'),
  CommonAllergen('Eggs', Icons.egg_rounded, 'Albumin, mayonnaise, egg yolk'),
  CommonAllergen('Soy', Icons.grass_rounded, 'Soya, soy lecithin, tofu'),
  CommonAllergen('Wheat', Icons.grain_rounded, 'Atta, maida, semolina, spelt'),
  CommonAllergen('Tree nuts', Icons.park_rounded, 'Almond, cashew, walnut, pistachio'),
  CommonAllergen('Fish', Icons.set_meal_rounded, 'Anchovy, tuna, fish sauce'),
  CommonAllergen('Shellfish', Icons.water_rounded, 'Shrimp, prawn, crab, lobster'),
  CommonAllergen('Sesame', Icons.scatter_plot_rounded, 'Til, tahini, gingelly'),
];

class AppLimits {
  AppLimits._();

  static const profileNameMax = 40;
  static const customAllergenMax = 40;
  static const allergensPerProfileMax = 30;
  static const notesMax = 300;
  static const productNameMax = 80;
  static const ingredientTextMax = 20000;
  static const maxProfiles = 12;
}

class AppDurations {
  AppDurations._();

  static const fast = Duration(milliseconds: 220);
  static const medium = Duration(milliseconds: 420);
  static const slow = Duration(milliseconds: 800);
  static const networkTimeout = Duration(seconds: 20);
  static const ocrTimeout = Duration(seconds: 60);
}
