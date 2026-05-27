class ShoppingItem {
  const ShoppingItem({
    required this.id,
    required this.name,
    required this.checked,
  });

  final String id;
  final String name;
  final bool checked;

  ShoppingItem copyWith({
    String? id,
    String? name,
    bool? checked,
  }) {
    return ShoppingItem(
      id: id ?? this.id,
      name: name ?? this.name,
      checked: checked ?? this.checked,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'checked': checked,
    };
  }

  factory ShoppingItem.fromMap(Map<String, dynamic> map) {
    return ShoppingItem(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      checked: map['checked'] == true,
    );
  }
}
