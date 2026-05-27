import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../constants/allergens.dart';
import '../models/family_member.dart';
import '../models/product.dart';
import '../models/recipe.dart';
import '../services/firestore_service.dart';
import '../services/recipe_recommendation_service.dart';

class RecipesArguments {
  const RecipesArguments({
    required this.familyId,
    required this.currentUserId,
    required this.productId,
  });

  final String familyId;
  final String currentUserId;
  final String productId;
}

class RecipesScreen extends StatefulWidget {
  const RecipesScreen({super.key, required this.args});

  static const routeName = '/recipes';
  final RecipesArguments? args;

  @override
  State<RecipesScreen> createState() => _RecipesScreenState();
}

class _RecipesScreenState extends State<RecipesScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final RecipeRecommendationService _recommendationService =
      const RecipeRecommendationService();

  late final Future<List<Recipe>> _baseRecipesFuture = _loadBaseRecipes();

  @override
  Widget build(BuildContext context) {
    final currentArgs = widget.args;
    if (currentArgs == null || currentArgs.familyId.isEmpty) {
      return const Scaffold(
        body: Center(child: Text('Не удалось открыть рецепты')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Рецепты'),
        actions: [
          IconButton(
            onPressed: () => _openAddRecipeDialog(
              familyId: currentArgs.familyId,
              currentUserId: currentArgs.currentUserId,
            ),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: StreamBuilder<List<Product>>(
        stream: _firestoreService.streamFridgeProducts(currentArgs.familyId),
        builder: (context, productsSnapshot) {
          if (productsSnapshot.connectionState == ConnectionState.waiting &&
              !productsSnapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final products = productsSnapshot.data ?? const <Product>[];
          final focusProduct = _resolveFocusProduct(
            products: products,
            productId: currentArgs.productId,
          );
          if (focusProduct == null) {
            return const Center(child: Text('Выберите продукт для рекомендаций'));
          }

          return StreamBuilder<List<FamilyMember>>(
            stream: _firestoreService.streamMembers(currentArgs.familyId),
            builder: (context, membersSnapshot) {
              final members = membersSnapshot.data ?? const <FamilyMember>[];
              final allergies = members
                  .expand((member) => member.allergies)
                  .map((e) => e.toLowerCase())
                  .toSet()
                  .toList();

              return StreamBuilder<List<Recipe>>(
                stream: _firestoreService.streamRecipes(currentArgs.familyId),
                builder: (context, customSnapshot) {
                  final customRecipes = customSnapshot.data ?? const <Recipe>[];
                  return FutureBuilder<List<Recipe>>(
                    future: _baseRecipesFuture,
                    builder: (context, baseSnapshot) {
                      if (baseSnapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final baseRecipes = baseSnapshot.data ?? const <Recipe>[];
                      final recipes = _mergeRecipes(baseRecipes, customRecipes);
                      final recommended = _recommendationService.recommend(
                        focusProduct: focusProduct,
                        fridgeProducts: products,
                        recipes: recipes,
                        familyAllergies: allergies,
                      );

                      if (recommended.isEmpty) {
                        return const Center(
                          child: Text('Подходящие рецепты не найдены'),
                        );
                      }

                      return ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: recommended.length,
                        itemBuilder: (context, index) {
                          final recipe = recommended[index];
                          final matchedIngredients =
                              _recommendationService.matchedIngredients(
                            recipe: recipe,
                            fridgeProducts: products,
                          );
                          final hasFocusInFridge = products.any(
                            (p) => p.id == focusProduct.id,
                          );
                          final focusIngredientLabel = hasFocusInFridge
                              ? (_recommendationService
                                      .recipeIngredientMatchingProduct(
                                    recipe: recipe,
                                    product: focusProduct,
                                  ) ??
                                  focusProduct.name)
                              : null;
                          final displayIngredients = <String>[];
                          if (focusIngredientLabel != null) {
                            displayIngredients.add(focusIngredientLabel);
                          }
                          for (final name in matchedIngredients) {
                            if (!displayIngredients.contains(name)) {
                              displayIngredients.add(name);
                            }
                          }
                          final matchedIngredientsText = displayIngredients.isEmpty
                              ? 'нет'
                              : displayIngredients.join(', ');

                          return Card(
                            child: ListTile(
                              leading:
                                  const Text('🍲', style: TextStyle(fontSize: 20)),
                              title: Text(recipe.title),
                              subtitle: Text(
                                '${recipe.categories.join(' · ')}\n'
                                '⏱ ${recipe.cookTimeMinutes} мин · '
                                'Ингредиенты в холодильнике: $matchedIngredientsText',
                              ),
                              isThreeLine: true,
                              onTap: () => _openRecipeDetails(recipe),
                            ),
                          );
                        },
                      );
                    },
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  Product? _resolveFocusProduct({
    required List<Product> products,
    required String productId,
  }) {
    for (final product in products) {
      if (product.id == productId) {
        return product;
      }
    }
    if (products.isEmpty) {
      return null;
    }
    return products.first;
  }

  List<Recipe> _mergeRecipes(List<Recipe> baseRecipes, List<Recipe> customRecipes) {
    final byId = <String, Recipe>{};
    for (final recipe in baseRecipes) {
      byId[recipe.id] = recipe;
    }
    for (final recipe in customRecipes) {
      byId[recipe.id] = recipe;
    }
    return byId.values.toList();
  }

  Future<List<Recipe>> _loadBaseRecipes() async {
    final raw = await rootBundle.loadString('assets/recipes/base_recipes.json');
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .whereType<Map<String, dynamic>>()
        .map((row) {
          final recipe = Recipe.fromMap(row);
          return recipe.copyWith(
            createdBy: 'base',
            votedBy: const [],
          );
        })
        .toList();
  }

  Future<void> _openAddRecipeDialog({
    required String familyId,
    required String currentUserId,
  }) async {
    final titleController = TextEditingController();
    final categoriesController = TextEditingController();
    final ingredientsController = TextEditingController();
    final stepsController = TextEditingController();
    final minutesController = TextEditingController(text: '20');

    final recipe = await showDialog<Recipe>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Новый рецепт'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleController,
                  decoration: const InputDecoration(labelText: 'Название'),
                ),
                TextField(
                  controller: categoriesController,
                  decoration:
                      const InputDecoration(labelText: 'Категории через запятую'),
                ),
                TextField(
                  controller: ingredientsController,
                  decoration: const InputDecoration(
                    labelText: 'Ингредиенты через запятую',
                  ),
                ),
                TextField(
                  controller: stepsController,
                  minLines: 2,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Шаги (каждый с новой строки)',
                  ),
                ),
                TextField(
                  controller: minutesController,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Время приготовления, мин'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Отмена'),
            ),
            ElevatedButton(
              onPressed: () {
                final title = titleController.text.trim();
                final ingredients =
                    _splitCommaSeparated(ingredientsController.text);
                if (title.isEmpty || ingredients.isEmpty) {
                  return;
                }
                final categories =
                    _splitCommaSeparated(categoriesController.text);
                final steps = stepsController.text
                    .split('\n')
                    .map((e) => e.trim())
                    .where((e) => e.isNotEmpty)
                    .toList();
                final cookTime = int.tryParse(minutesController.text.trim()) ?? 20;
                final allergens = _detectAllergens(ingredients);
                Navigator.of(dialogContext).pop(
                  Recipe(
                    id: '',
                    title: title,
                    categories: categories.isEmpty
                        ? const ['универсальные']
                        : categories,
                    ingredients: ingredients,
                    steps: steps,
                    cookTimeMinutes: cookTime,
                    popularity: 0,
                    allergens: allergens,
                    votedBy: const [],
                    createdBy: currentUserId,
                  ),
                );
              },
              child: const Text('Сохранить'),
            ),
          ],
        );
      },
    );

    titleController.dispose();
    categoriesController.dispose();
    ingredientsController.dispose();
    stepsController.dispose();
    minutesController.dispose();

    if (recipe == null) {
      return;
    }

    await _firestoreService.addRecipe(familyId, recipe);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Рецепт добавлен')),
    );
  }

  List<String> _splitCommaSeparated(String source) {
    return source
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  List<String> _detectAllergens(List<String> ingredients) {
    final normalized = ingredients.map((e) => e.toLowerCase()).toList();
    final found = <String>{};
    for (final allergen in kAllergens) {
      if (normalized.any((item) => item.contains(allergen))) {
        found.add(allergen);
      }
    }
    if (normalized.any((item) => item.contains('молок'))) {
      found.add('молоко/лактоза');
    }
    if (normalized.any((item) => item.contains('яйц'))) {
      found.add('яйца');
    }
    return found.toList();
  }

  Future<void> _openRecipeDetails(Recipe recipe) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(16),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  recipe.title,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                Text('Ингредиенты: ${recipe.ingredients.join(', ')}'),
                const SizedBox(height: 12),
                for (var i = 0; i < recipe.steps.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text('${i + 1}. ${recipe.steps[i]}'),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
