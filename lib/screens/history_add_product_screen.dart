import 'package:flutter/material.dart';

import '../constants/category_icons.dart';
import '../models/product.dart';
import '../services/firestore_service.dart';
import '../services/product_category_classifier.dart';
import '../utils/category_normalizer.dart';

class HistoryAddArguments {
  const HistoryAddArguments({required this.familyId});

  final String familyId;
}

class HistoryAddProductScreen extends StatefulWidget {
  const HistoryAddProductScreen({super.key, required this.args});

  static const routeName = '/add-history';
  final HistoryAddArguments args;

  @override
  State<HistoryAddProductScreen> createState() =>
      _HistoryAddProductScreenState();
}

class _HistoryAddProductScreenState extends State<HistoryAddProductScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final ProductCategoryClassifier _categoryClassifier =
      ProductCategoryClassifier.instance;
  final Set<String> _addingNames = <String>{};

  @override
  void initState() {
    super.initState();
    _categoryClassifier.ensureLoaded();
  }

  Future<void> _addFromHistory(Map<String, dynamic> entry) async {
    final name = entry['name']?.toString().trim() ?? '';
    if (name.isEmpty || _addingNames.contains(name.toLowerCase())) {
      return;
    }

    setState(() {
      _addingNames.add(name.toLowerCase());
    });

    var category = CategoryNormalizer.normalize(entry['category']?.toString());
    if (category == 'Другое') {
      await _categoryClassifier.ensureLoaded();
      final prediction = await _categoryClassifier.predict(name);
      if (prediction != null &&
          prediction.category.trim().isNotEmpty &&
          prediction.category != 'Другое') {
        category = prediction.category;
      }
    }

    final product = Product(
      id: '',
      name: name,
      expiryDate: DateTime.now().add(const Duration(days: 7)),
      quantity: 1,
      category: category,
      allergens: const [],
    );

    try {
      await _firestoreService.addProduct(widget.args.familyId, product);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('«$name» добавлен в холодильник')),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ошибка добавления: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _addingNames.remove(name.toLowerCase());
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Добавить из истории'),
      ),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: _firestoreService.streamHistory(widget.args.familyId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final history = snapshot.data ?? const <Map<String, dynamic>>[];
          final byName = <String, Map<String, dynamic>>{};
          for (final entry in history) {
            final name = entry['name']?.toString().trim() ?? '';
            if (name.isEmpty || byName.containsKey(name.toLowerCase())) {
              continue;
            }
            byName[name.toLowerCase()] = entry;
          }
          final uniqueItems = byName.values.toList();

          if (uniqueItems.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'История пока пустая. Добавьте продукты в холодильник — они появятся здесь.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: uniqueItems.length,
            separatorBuilder: (context, index) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final item = uniqueItems[index];
              final name = item['name']?.toString().trim() ?? 'Без названия';
              final category =
                  CategoryNormalizer.normalize(item['category']?.toString());
              final isAdding = _addingNames.contains(name.toLowerCase());

              return Card(
                child: ListTile(
                  leading: Icon(CategoryIcons.iconFor(category)),
                  title: Text(name),
                  subtitle: Text(category),
                  trailing: FilledButton(
                    onPressed: isAdding ? null : () => _addFromHistory(item),
                    child: isAdding
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Добавить'),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
