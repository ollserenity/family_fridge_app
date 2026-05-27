import '../constants/allergens.dart';
import '../models/product.dart';

class ScannerService {
  Product mapBarcodeToProduct(String barcode) {
    final key = barcode.trim();
    if (!_isSupportedBarcode(key)) {
      throw const FormatException(
        'Штрихкод должен содержать только цифры и иметь длину 8 или 13 символов',
      );
    }
    final now = DateTime.now();
    final catalog = <String, Product>{
      '4601234567890': _item(
        name: 'Молоко 2.5%',
        category: 'Молочные',
        daysToExpiry: 4,
        allergens: const ['молоко/лактоза'],
      ),
      '4600987001122': _item(
        name: 'Хлеб ржаной',
        category: 'Выпечка',
        daysToExpiry: 1,
        allergens: const ['глютен (пшеница/рожь)'],
      ),
      '4605551234000': _item(
        name: 'Йогурт клубничный',
        category: 'Молочные',
        daysToExpiry: -1,
        allergens: const ['молоко/лактоза'],
      ),
      '4601111111111': _item(
        name: 'Кефир',
        category: 'Молочные',
        daysToExpiry: 0,
        allergens: const ['молоко/лактоза'],
      ),
      '4601111111112': _item(
        name: 'Творог',
        category: 'Молочные',
        daysToExpiry: 2,
        allergens: const ['молоко/лактоза'],
      ),
      '4601111111113': _item(
        name: 'Сыр твердый',
        category: 'Молочные',
        daysToExpiry: 12,
        allergens: const ['молоко/лактоза'],
      ),
      '4601111111114': _item(
        name: 'Майонез',
        category: 'Соусы',
        daysToExpiry: 40,
        allergens: const ['яйца', 'горчица'],
      ),
      '4601111111115': _item(
        name: 'Креветки очищенные',
        category: 'Морепродукты',
        daysToExpiry: -3,
        allergens: const ['ракообразные (креветки)'],
      ),
      '4601111111116': _item(
        name: 'Лосось слабосоленый',
        category: 'Рыба',
        daysToExpiry: 1,
        allergens: const ['рыба'],
      ),
      '4601111111117': _item(
        name: 'Сырный соус',
        category: 'Соусы',
        daysToExpiry: 7,
        allergens: const ['молоко/лактоза', 'горчица'],
      ),
      '4601111111118': _item(
        name: 'Соевый соус',
        category: 'Соусы',
        daysToExpiry: 120,
        allergens: const ['соевые бобы'],
      ),
      '4601111111119': _item(
        name: 'Арахисовая паста',
        category: 'Сладкое',
        daysToExpiry: 90,
        allergens: const ['арахис', 'орехи (миндаль/фундук)'],
      ),
      '4601111111120': _item(
        name: 'Миндальное молоко',
        category: 'Напитки',
        daysToExpiry: 8,
        allergens: const ['орехи (миндаль/фундук)'],
      ),
      '4601111111121': _item(
        name: 'Пельмени',
        category: 'Заморозка',
        daysToExpiry: 60,
        allergens: const ['глютен (пшеница/рожь)', 'яйца'],
      ),
      '4601111111122': _item(
        name: 'Торт бисквитный',
        category: 'Десерты',
        daysToExpiry: -2,
        allergens: const ['глютен (пшеница/рожь)', 'яйца', 'молоко/лактоза'],
      ),
      '4601111111123': _item(
        name: 'Сельдерей свежий',
        category: 'Овощи',
        daysToExpiry: 3,
        allergens: const ['сельдерей'],
      ),
      '4601111111124': _item(
        name: 'Горчичный соус',
        category: 'Соусы',
        daysToExpiry: 30,
        allergens: const ['горчица'],
      ),
      '4601111111125': _item(
        name: 'Булгур',
        category: 'Крупы',
        daysToExpiry: 180,
        allergens: const ['глютен (пшеница/рожь)'],
      ),
      '4601111111126': _item(
        name: 'Тахини',
        category: 'Соусы',
        daysToExpiry: 70,
        allergens: const ['кунжут'],
      ),
      '4601111111127': _item(
        name: 'Мидии в масле',
        category: 'Морепродукты',
        daysToExpiry: 20,
        allergens: const ['моллюски'],
      ),
      '4601111111128': _item(
        name: 'Колбаса вареная',
        category: 'Мясо',
        daysToExpiry: 5,
        allergens: const ['сульфиты'],
      ),
      '4601111111129': _item(
        name: 'Овсяное печенье',
        category: 'Сладкое',
        daysToExpiry: 18,
        allergens: const ['овес', 'глютен (пшеница/рожь)'],
      ),
      '4601111111130': _item(
        name: 'Шоколад молочный',
        category: 'Сладкое',
        daysToExpiry: 50,
        allergens: const ['молоко/лактоза', 'какао'],
      ),
    };

    return catalog[key] ??
        Product(
          id: '',
          name: 'Товар $key',
          expiryDate: now.add(const Duration(days: 7)),
          quantity: 1,
          category: 'Другое',
          allergens: const ['глютен (пшеница/рожь)'],
        );
  }

  Product _item({
    required String name,
    required String category,
    required int daysToExpiry,
    required List<String> allergens,
  }) {
    final normalizedAllergens = allergens
        .where(kAllergens.contains)
        .toList(growable: false);
    return Product(
      id: '',
      name: name,
      expiryDate: DateTime.now().add(Duration(days: daysToExpiry)),
      quantity: 1,
      category: category,
      allergens: normalizedAllergens,
    );
  }

  bool _isSupportedBarcode(String value) {
    if (value.length != 8 && value.length != 13) {
      return false;
    }
    return RegExp(r'^\d+$').hasMatch(value);
  }
}
