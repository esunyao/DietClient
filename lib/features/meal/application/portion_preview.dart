import '../../../core/nutrition/data/nutri_models.dart';

bool samePortionChoice(double a, double b) => (a - b).abs() < .0005;

List<NutrientValue> portionNutrients(MealItem item, double ratio) => [
  for (final n in item.baseNutrients)
    NutrientValue.withAmount(n, n.amount * ratio),
];

List<NutrientValue> mealPortionNutrients(
  Meal meal,
  double Function(MealItem) ratio,
) {
  final totals = <String, NutrientValue>{};
  for (final item in meal.items) {
    for (final n in portionNutrients(item, ratio(item))) {
      totals[n.nutrientCode] = NutrientValue.withAmount(
        n,
        (totals[n.nutrientCode]?.amount ?? 0) + n.amount,
      );
    }
  }
  return totals.values.toList();
}
