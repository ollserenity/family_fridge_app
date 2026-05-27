import '../models/product.dart';
import '../models/recipe.dart';

class RecipeRecommendationService {
  const RecipeRecommendationService();

  List<Recipe> recommend({
    required Product focusProduct,
    required List<Product> fridgeProducts,
    required List<Recipe> recipes,
    required List<String> familyAllergies,
  }) {
    final normalizedAllergies = familyAllergies
        .map(_normalize)
        .where((e) => e.isNotEmpty)
        .toSet();
    final fridgeTokens = _fridgeTokens(fridgeProducts);
    final preferredCategories = _preferredCategoriesFor(focusProduct);

    final filtered = recipes.where((recipe) {
      final recipeAllergens = recipe.allergens.map(_normalize).toSet();
      final hasAllergyConflict =
          normalizedAllergies.intersection(recipeAllergens).isNotEmpty;
      return !hasAllergyConflict;
    }).toList();

    final scored = filtered
        .map(
          (recipe) => _ScoredRecipe(
            recipe: recipe,
            comboScore: _comboScore(
              recipe: recipe,
              fridgeTokens: fridgeTokens,
            ),
            categoryScore: _categoryScore(
              recipe: recipe,
              preferredCategories: preferredCategories,
            ),
            ingredientMatches: _ingredientMatches(
              recipe: recipe,
              fridgeTokens: fridgeTokens,
            ),
          ),
        )
        .where((entry) {
          if (entry.comboScore > 0) {
            return true;
          }
          if (entry.categoryScore > 0) {
            return true;
          }
          return _normalize(entry.recipe.title).contains(_normalize(focusProduct.name));
        })
        .toList();

    scored.sort((a, b) {
      final comboCompare = b.comboScore.compareTo(a.comboScore);
      if (comboCompare != 0) {
        return comboCompare;
      }
      final timeCompare = a.recipe.cookTimeMinutes.compareTo(b.recipe.cookTimeMinutes);
      if (timeCompare != 0) {
        return timeCompare;
      }
      final matchCompare = b.ingredientMatches.compareTo(a.ingredientMatches);
      if (matchCompare != 0) {
        return matchCompare;
      }
      return b.recipe.popularity.compareTo(a.recipe.popularity);
    });

    return scored.map((e) => e.recipe).toList();
  }

  int matchedIngredientsCount({
    required Recipe recipe,
    required List<Product> fridgeProducts,
  }) {
    final fridgeTokens = _fridgeTokens(fridgeProducts);
    return _ingredientMatches(recipe: recipe, fridgeTokens: fridgeTokens);
  }

  List<String> matchedIngredients({
    required Recipe recipe,
    required List<Product> fridgeProducts,
  }) {
    final matches = <String>{};
    for (final ingredient in recipe.ingredients) {
      if (_ingredientSatisfiedByFridge(ingredient, fridgeProducts)) {
        matches.add(ingredient);
      }
    }
    return matches.toList();
  }

  String? recipeIngredientMatchingProduct({
    required Recipe recipe,
    required Product product,
  }) {
    for (final ingredient in recipe.ingredients) {
      if (_fridgeProductMatchesIngredient(product.name, ingredient)) {
        return ingredient;
      }
    }
    return null;
  }

  int _categoryScore({
    required Recipe recipe,
    required Set<String> preferredCategories,
  }) {
    final categories = recipe.categories.map(_normalize).toSet();
    return categories.intersection(preferredCategories).isNotEmpty ? 1 : 0;
  }

  int _ingredientMatches({
    required Recipe recipe,
    required Set<String> fridgeTokens,
  }) {
    var count = 0;
    for (final ingredient in recipe.ingredients) {
      if (_ingredientSatisfiedByFridgeTokens(ingredient, fridgeTokens)) {
        count += 1;
      }
    }
    return count;
  }

  int _comboScore({
    required Recipe recipe,
    required Set<String> fridgeTokens,
  }) {
    final title = _normalize(recipe.title);
    final ingredients = recipe.ingredients.map(_normalize).toList();
    final hasMilk = fridgeTokens.any((item) => item.contains('молок'));
    final hasEggs = fridgeTokens.any((item) => item.contains('яйц'));
    final hasVegetables = fridgeTokens.any(
      (item) => item.contains('овощ') || item.contains('помидор') || item.contains('огур'),
    );

    var score = 0;
    if (hasMilk && hasEggs && (title.contains('блин') || _hasToken(ingredients, 'блин'))) {
      score += 10;
    }
    if (hasMilk && !hasEggs) {
      if (title.contains('сырник') || _hasToken(ingredients, 'творог')) {
        score += 6;
      }
      if (title.contains('смузи')) {
        score += 5;
      }
    }
    if (hasMilk &&
        (title.contains('запекан') || _hasToken(ingredients, 'запекан'))) {
      score += 4;
    }
    if (hasVegetables &&
        (title.contains('салат') || title.contains('суп') || title.contains('гарнир'))) {
      score += 2;
    }
    return score;
  }

  bool _hasToken(List<String> source, String token) {
    return source.any((item) => item.contains(token));
  }

  Set<String> _preferredCategoriesFor(Product product) {
    final name = _normalize(product.name);
    final category = _normalize(product.category);
    if (name.contains('молок') || category.contains('молоч')) {
      return {'выпечка', 'напитки', 'соусы'};
    }
    if (name.contains('яйц')) {
      return {'завтрак', 'соусы', 'выпечка'};
    }
    if (category.contains('овощ') || name.contains('овощ')) {
      return {'салаты', 'супы', 'гарниры'};
    }
    return {'универсальные'};
  }

  String _normalize(String value) {
    return value.trim().toLowerCase();
  }

  Set<String> _fridgeTokens(List<Product> fridgeProducts) {
    final tokens = <String>{};
    for (final product in fridgeProducts) {
      final normalized = _normalize(product.name);
      if (normalized.isEmpty) {
        continue;
      }
      tokens.add(normalized);
      tokens.addAll(_splitTokens(normalized));
    }
    return tokens;
  }

  Iterable<String> _splitTokens(String value) {
    return value
        .split(RegExp(r'[^a-zа-яё0-9]+', caseSensitive: false))
        .map(_normalize)
        .where((e) => e.length >= 2);
  }

  bool _ingredientSatisfiedByFridge(
    String ingredient,
    List<Product> fridgeProducts,
  ) {
    for (final product in fridgeProducts) {
      if (_fridgeProductMatchesIngredient(product.name, ingredient)) {
        return true;
      }
    }
    return false;
  }

  bool _ingredientSatisfiedByFridgeTokens(
    String ingredient,
    Set<String> fridgeTokens,
  ) {
    for (final token in fridgeTokens) {
      if (_fridgeProductMatchesIngredient(token, ingredient)) {
        return true;
      }
    }
    return false;
  }

  bool _fridgeProductMatchesIngredient(String fridgeName, String ingredientLine) {
    final f = _normalize(fridgeName);
    final g = _normalize(ingredientLine);
    if (f.isEmpty || g.isEmpty) {
      return false;
    }
    if (f == g) {
      return true;
    }
    final fWords = _splitTokens(f).toList();
    final gWords = _splitTokens(g).toList();
    if (fWords.isEmpty) {
      if (_blockPlantMilkMismatch(f, g)) {
        return false;
      }
      return g.contains(f) || f.contains(g);
    }
    if (gWords.isEmpty) {
      if (_blockPlantMilkMismatch(f, g)) {
        return false;
      }
      return g.contains(f) || f.contains(g);
    }
    if (_blockPlantMilkMismatch(f, g)) {
      return false;
    }
    return _tokenListsCompatible(fWords, gWords);
  }

  bool _tokenListsCompatible(List<String> f, List<String> g) {
    if (_listPrefix(f, g) || _listPrefix(g, f)) {
      return true;
    }
    if (_listSuffix(f, g)) {
      return !_hasPlantMilkQualifierBeforeSuffix(f, g);
    }
    if (_listSuffix(g, f)) {
      return !_hasPlantMilkQualifierBeforeSuffix(g, f);
    }
    return false;
  }

  bool _listPrefix(List<String> longer, List<String> shorter) {
    if (shorter.length > longer.length) {
      return false;
    }
    for (var i = 0; i < shorter.length; i++) {
      if (longer[i] != shorter[i]) {
        return false;
      }
    }
    return true;
  }

  bool _listSuffix(List<String> longer, List<String> shorter) {
    if (shorter.length > longer.length) {
      return false;
    }
    final offset = longer.length - shorter.length;
    for (var i = 0; i < shorter.length; i++) {
      if (longer[offset + i] != shorter[i]) {
        return false;
      }
    }
    return true;
  }

  bool _hasPlantMilkQualifierBeforeSuffix(List<String> longer, List<String> shorter) {
    if (longer.length <= shorter.length) {
      return false;
    }
    final prefixTokens = longer.sublist(0, longer.length - shorter.length);
    final prefix = prefixTokens.join(' ');
    return _plantMilkMarkerIn(prefix);
  }

  bool _blockPlantMilkMismatch(String fridgeNorm, String ingredientNorm) {
    final onlyFridge = _plantMilkMarkerIn(fridgeNorm) && !_plantMilkMarkerIn(ingredientNorm);
    final onlyIngredient =
        _plantMilkMarkerIn(ingredientNorm) && !_plantMilkMarkerIn(fridgeNorm);
    return onlyFridge || onlyIngredient;
  }

  bool _plantMilkMarkerIn(String normalized) {
    const markers = <String>[
      'овсян',
      'соев',
      'кокосов',
      'миндал',
      'рисов',
      'гречнев',
      'конопл',
      'растительн',
    ];
    for (final m in markers) {
      if (normalized.contains(m)) {
        return true;
      }
    }
    return false;
  }
}

class _ScoredRecipe {
  const _ScoredRecipe({
    required this.recipe,
    required this.comboScore,
    required this.categoryScore,
    required this.ingredientMatches,
  });

  final Recipe recipe;
  final int comboScore;
  final int categoryScore;
  final int ingredientMatches;
}
