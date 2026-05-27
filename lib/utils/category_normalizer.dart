import '../constants/product_categories.dart';

abstract final class CategoryNormalizer {
  static String normalize(String? raw) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty) {
      return 'Другое';
    }

    final lower = value.toLowerCase();
    if (lower.contains('молоч') || lower == 'молоко') {
      return 'Молочные';
    }
    if (lower.contains('мяс')) {
      return 'Мясо';
    }
    if (lower.contains('рыб')) {
      return 'Рыба';
    }
    if (lower.contains('овощ')) {
      return 'Овощи';
    }
    if (lower.contains('фрукт')) {
      return 'Фрукты';
    }
    if (lower.contains('круп')) {
      return 'Крупы';
    }
    if (lower.contains('слад')) {
      return 'Сладкое';
    }

    for (final category in ProductCategories.mlPredictable) {
      if (category.toLowerCase() == lower) {
        return category;
      }
    }

    return value;
  }
}
