class Product {
  const Product({
    required this.id,
    required this.name,
    required this.expiryDate,
    required this.quantity,
    required this.category,
    required this.allergens,
    this.notes,
  });

  final String id;
  final String name;
  final DateTime expiryDate;
  final int quantity;
  final String category;
  final List<String> allergens;
  final String? notes;

  bool get isExpired => expiryDate.isBefore(DateTime.now());

  int get daysToExpiry {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final expiry = DateTime(expiryDate.year, expiryDate.month, expiryDate.day);
    return expiry.difference(today).inDays;
  }

  Product copyWith({
    String? id,
    String? name,
    DateTime? expiryDate,
    int? quantity,
    String? category,
    List<String>? allergens,
    String? notes,
  }) {
    return Product(
      id: id ?? this.id,
      name: name ?? this.name,
      expiryDate: expiryDate ?? this.expiryDate,
      quantity: quantity ?? this.quantity,
      category: category ?? this.category,
      allergens: allergens ?? this.allergens,
      notes: notes ?? this.notes,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'expiryDate': expiryDate.millisecondsSinceEpoch,
      'quantity': quantity,
      'category': category,
      'allergens': allergens,
      if (notes != null && notes!.trim().isNotEmpty) 'notes': notes!.trim(),
    };
  }

  factory Product.fromMap(Map<String, dynamic> map) {
    return Product(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      expiryDate: DateTime.fromMillisecondsSinceEpoch(
        (map['expiryDate'] as num?)?.toInt() ?? 0,
      ),
      quantity: (map['quantity'] as num?)?.toInt() ?? 1,
      category: map['category']?.toString() ?? 'Другое',
      allergens: (map['allergens'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      notes: map['notes']?.toString(),
    );
  }
}
