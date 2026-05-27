class Recipe {
  const Recipe({
    required this.id,
    required this.title,
    required this.categories,
    required this.ingredients,
    required this.steps,
    required this.cookTimeMinutes,
    required this.popularity,
    required this.allergens,
    required this.votedBy,
    required this.createdBy,
  });

  final String id;
  final String title;
  final List<String> categories;
  final List<String> ingredients;
  final List<String> steps;
  final int cookTimeMinutes;
  final int popularity;
  final List<String> allergens;
  final List<String> votedBy;
  final String createdBy;

  Recipe copyWith({
    String? id,
    String? title,
    List<String>? categories,
    List<String>? ingredients,
    List<String>? steps,
    int? cookTimeMinutes,
    int? popularity,
    List<String>? allergens,
    List<String>? votedBy,
    String? createdBy,
  }) {
    return Recipe(
      id: id ?? this.id,
      title: title ?? this.title,
      categories: categories ?? this.categories,
      ingredients: ingredients ?? this.ingredients,
      steps: steps ?? this.steps,
      cookTimeMinutes: cookTimeMinutes ?? this.cookTimeMinutes,
      popularity: popularity ?? this.popularity,
      allergens: allergens ?? this.allergens,
      votedBy: votedBy ?? this.votedBy,
      createdBy: createdBy ?? this.createdBy,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'categories': categories,
      'ingredients': ingredients,
      'steps': steps,
      'cookTimeMinutes': cookTimeMinutes,
      'popularity': popularity,
      'allergens': allergens,
      'votedBy': votedBy,
      'createdBy': createdBy,
    };
  }

  factory Recipe.fromMap(Map<String, dynamic> map) {
    final voters = (map['votedBy'] as List<dynamic>? ?? [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();
    return Recipe(
      id: map['id']?.toString() ?? '',
      title: map['title']?.toString() ?? '',
      categories: (map['categories'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList(),
      ingredients: (map['ingredients'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList(),
      steps: (map['steps'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList(),
      cookTimeMinutes: (map['cookTimeMinutes'] as num?)?.toInt() ?? 20,
      popularity: (map['popularity'] as num?)?.toInt() ?? voters.length,
      allergens: (map['allergens'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList(),
      votedBy: voters,
      createdBy: map['createdBy']?.toString() ?? '',
    );
  }
}
