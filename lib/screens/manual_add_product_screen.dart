import 'dart:async';

import 'package:flutter/material.dart';

import '../constants/product_categories.dart';
import '../constants/allergens.dart';
import '../models/product.dart';
import '../services/firestore_service.dart';
import '../services/product_category_classifier.dart';

class ManualAddArguments {
  const ManualAddArguments({required this.familyId});

  final String familyId;
}

class ManualAddProductScreen extends StatefulWidget {
  const ManualAddProductScreen({super.key, required this.args});

  static const routeName = '/add-manual';
  final ManualAddArguments args;

  @override
  State<ManualAddProductScreen> createState() => _ManualAddProductScreenState();
}

class _ManualAddProductScreenState extends State<ManualAddProductScreen> {
  final _formKey = GlobalKey<FormState>();
  final FirestoreService _firestoreService = FirestoreService();
  final ProductCategoryClassifier _categoryClassifier =
      ProductCategoryClassifier.instance;
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _customCategoryController = TextEditingController();
  final TextEditingController _quantityController =
      TextEditingController(text: '1');
  final TextEditingController _notesController = TextEditingController();

  var _expiryDate = DateTime.now().add(const Duration(days: 7));
  var _selectedCategory = ProductCategories.manual.first;
  var _categoryChosenManually = false;
  var _categorySuggestedByModel = false;
  var _saving = false;
  Timer? _categoryPredictionTimer;

  @override
  void initState() {
    super.initState();
    _categoryClassifier.ensureLoaded();
  }

  @override
  void dispose() {
    _categoryPredictionTimer?.cancel();
    _nameController.dispose();
    _customCategoryController.dispose();
    _quantityController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _scheduleCategoryPrediction() {
    _categoryPredictionTimer?.cancel();
    _categoryPredictionTimer = Timer(const Duration(milliseconds: 400), () async {
      if (_categoryChosenManually) {
        return;
      }
      final prediction =
          await _categoryClassifier.predict(_nameController.text);
      if (prediction == null ||
          !ProductCategories.mlPredictable.contains(prediction.category)) {
        return;
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _selectedCategory = prediction.category;
        _categorySuggestedByModel = true;
      });
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _expiryDate,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (picked == null) {
      return;
    }
    setState(() {
      _expiryDate = picked;
    });
  }

  Future<void> _submit() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final name = _nameController.text.trim();
    final category = _selectedCategory == 'Свой вариант'
        ? _customCategoryController.text.trim()
        : _selectedCategory;
    final quantity = int.tryParse(_quantityController.text.trim());
    if (name.isEmpty || category.isEmpty || quantity == null || quantity < 1) {
      return;
    }

    final notes = _notesController.text.trim();
    final productAllergens = _detectAllergens(name);
    final product = Product(
      id: '',
      name: name,
      expiryDate: _expiryDate,
      quantity: quantity,
      category: category,
      allergens: productAllergens,
      notes: notes.isEmpty ? null : notes,
    );

    setState(() {
      _saving = true;
    });

    try {
      await _firestoreService.addProduct(widget.args.familyId, product);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('«$name» добавлен в холодильник')),
      );
      Navigator.of(context).pop(true);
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
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateText =
        '${_expiryDate.day.toString().padLeft(2, '0')}.${_expiryDate.month.toString().padLeft(2, '0')}.${_expiryDate.year}';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Добавить вручную'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _nameController,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Название'),
              onChanged: (_) {
                setState(() {
                  _categorySuggestedByModel = false;
                });
                _scheduleCategoryPrediction();
              },
              validator: (value) {
                if ((value ?? '').trim().isEmpty) {
                  return 'Введите название';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              key: ValueKey<String>(_selectedCategory),
              initialValue: _selectedCategory,
              items: ProductCategories.manual
                  .map(
                    (category) => DropdownMenuItem<String>(
                      value: category,
                      child: Text(category),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value == null) {
                  return;
                }
                setState(() {
                  _selectedCategory = value;
                  _categoryChosenManually = true;
                  _categorySuggestedByModel = false;
                });
              },
              decoration: const InputDecoration(labelText: 'Категория'),
            ),
            if (_categorySuggestedByModel) ...[
              const SizedBox(height: 8),
              Text(
                'Подобрано автоматически',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
            if (_selectedCategory == 'Свой вариант') ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: _customCategoryController,
                decoration: const InputDecoration(labelText: 'Своя категория'),
                validator: (value) {
                  if (_selectedCategory != 'Свой вариант') {
                    return null;
                  }
                  if ((value ?? '').trim().isEmpty) {
                    return 'Введите категорию';
                  }
                  return null;
                },
              ),
            ],
            const SizedBox(height: 16),
            TextFormField(
              controller: _quantityController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Количество'),
              validator: (value) {
                final quantity = int.tryParse((value ?? '').trim());
                if (quantity == null || quantity < 1) {
                  return 'Укажите количество от 1';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _notesController,
              decoration: const InputDecoration(
                labelText: 'Заметка',
                hintText: 'Необязательно',
              ),
              maxLines: 2,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: Text('Срок годности: $dateText')),
                TextButton(
                  onPressed: _pickDate,
                  child: const Text('Изменить'),
                ),
              ],
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _submit,
              child: _saving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Добавить в холодильник'),
            ),
          ],
        ),
      ),
    );
  }

  List<String> _detectAllergens(String name) {
    final normalized = name.toLowerCase();
    final found = <String>{};
    for (final allergen in kAllergens) {
      if (normalized.contains(allergen)) {
        found.add(allergen);
      }
    }
    if (normalized.contains('молок')) {
      found.add('молоко/лактоза');
    }
    if (normalized.contains('яйц')) {
      found.add('яйца');
    }
    return found.toList();
  }
}
