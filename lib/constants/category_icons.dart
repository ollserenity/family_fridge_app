import 'package:flutter/material.dart';

abstract final class CategoryIcons {
  static IconData iconFor(String category) {
  final normalized = category.trim().toLowerCase();
    return switch (normalized) {
      'молочные' => Icons.local_drink_outlined,
      'выпечка' => Icons.bakery_dining_outlined,
      'овощи' => Icons.eco_outlined,
      'фрукты' => Icons.apple_outlined,
      'мясо' => Icons.outdoor_grill_outlined,
      'рыба' => Icons.phishing_outlined,
      'морепродукты' => Icons.water_outlined,
      'соусы' => Icons.water_drop_outlined,
      'напитки' => Icons.local_bar_outlined,
      'заморозка' => Icons.ac_unit_outlined,
      'десерты' => Icons.icecream_outlined,
      'крупы' => Icons.grain_outlined,
      'сладкое' => Icons.cookie_outlined,
      'другое' => Icons.more_horiz,
      _ => Icons.inventory_2_outlined,
    };
  }
}
