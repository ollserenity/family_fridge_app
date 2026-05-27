import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../constants/product_categories.dart';
import '../models/family_member.dart';
import '../models/product.dart';
import '../models/user_profile.dart';
import '../services/firestore_service.dart';
import '../services/fridge_alert_dispatcher.dart';
import '../utils/reminder_lead_schedule.dart';
import '../widgets/empty_state.dart';
import '../widgets/product_card.dart';
import 'history_add_product_screen.dart';
import 'manual_add_product_screen.dart';
import 'recipes_screen.dart';
import 'scanner_screen.dart';

enum FridgeSortMode {
  expiryLongFirst,
  expiryShortFirst,
  category,
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.familyId,
    required this.currentUserId,
    required this.firestoreService,
    required this.notificationDays,
    this.allowFridgeExpiryPushes = true,
    this.onFridgeExpiryPushSessionFinished,
  });

  final String familyId;
  final String currentUserId;
  final FirestoreService firestoreService;
  final int notificationDays;
  final bool allowFridgeExpiryPushes;
  final VoidCallback? onFridgeExpiryPushSessionFinished;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _query = '';
  String? _categoryFilter;
  FridgeSortMode _sortMode = FridgeSortMode.expiryShortFirst;
  bool _fridgeExpiryPushCallbackScheduled = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Холодильник'),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openAddMethodSheet(context),
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: TextField(
              onChanged: (value) {
                setState(() {
                  _query = value.trim().toLowerCase();
                });
              },
              decoration: const InputDecoration(
                hintText: 'Поиск по названию или категории',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: DropdownButtonFormField<String?>(
                    initialValue: _categoryFilter,
                    decoration: const InputDecoration(
                      labelText: 'Категория',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Все категории'),
                      ),
                      ...ProductCategories.manual
                          .where((c) => c != 'Свой вариант')
                          .map(
                            (category) => DropdownMenuItem<String?>(
                              value: category,
                              child: Text(category),
                            ),
                          ),
                    ],
                    onChanged: (value) {
                      setState(() {
                        _categoryFilter = value;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: PopupMenuButton<FridgeSortMode>(
                  tooltip: 'Сортировка',
                  icon: const Icon(Icons.sort),
                  onSelected: (mode) {
                    setState(() {
                      _sortMode = mode;
                    });
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: FridgeSortMode.expiryShortFirst,
                      child: Text('Срок: сначала короткие'),
                    ),
                    PopupMenuItem(
                      value: FridgeSortMode.expiryLongFirst,
                      child: Text('Срок: сначала длинные'),
                    ),
                    PopupMenuItem(
                      value: FridgeSortMode.category,
                      child: Text('По категории'),
                    ),
                  ],
                ),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<List<FamilyMember>>(
              stream: widget.firestoreService.streamMembers(widget.familyId),
              builder: (context, membersSnapshot) {
                final members = membersSnapshot.data ?? const <FamilyMember>[];
                return StreamBuilder<UserProfile?>(
                  stream: widget.firestoreService.streamUserProfile(
                    widget.currentUserId,
                  ),
                  builder: (context, profileSnapshot) {
                    final currentUserProfile = profileSnapshot.data;
                    return StreamBuilder<List<Product>>(
                      stream: widget.firestoreService.streamFridgeProducts(
                        widget.familyId,
                      ),
                      builder: (context, productsSnapshot) {
                        if (productsSnapshot.connectionState ==
                                ConnectionState.waiting &&
                            !productsSnapshot.hasData) {
                          return const Center(child: CircularProgressIndicator());
                        }
                        final allProducts =
                            productsSnapshot.data ?? const <Product>[];
                        _scheduleFridgeExpiryPushIfNeeded(allProducts);

                        final products = _applyFiltersAndSort(allProducts);

                        if (products.isEmpty) {
                          return EmptyState(
                            icon: Icons.kitchen_outlined,
                            title: _query.isNotEmpty || _categoryFilter != null
                                ? 'Ничего не найдено'
                                : 'Холодильник пуст',
                            subtitle: _query.isNotEmpty || _categoryFilter != null
                                ? 'Измените поиск или фильтр категории'
                                : 'Добавьте продукты через кнопку «+» — '
                                    'штрихкодом, вручную или из истории',
                          );
                        }

                        return ListView.builder(
                          itemCount: products.length,
                          itemBuilder: (context, index) {
                            final product = products[index];
                            final warningEntries = _allergyWarningEntries(
                              members: members,
                              product: product,
                              currentUserProfile: currentUserProfile,
                              currentUserId: widget.currentUserId,
                            );
                            return Dismissible(
                              key: ValueKey(product.id),
                              direction: DismissDirection.horizontal,
                              confirmDismiss: (direction) async {
                                final isDelete =
                                    direction == DismissDirection.startToEnd;
                                return _confirmSwipeAction(
                                  context,
                                  isDelete: isDelete,
                                  productName: product.name,
                                );
                              },
                              background: Container(
                                alignment: Alignment.centerLeft,
                                padding: const EdgeInsets.only(left: 20),
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .error
                                      .withValues(alpha: 0.85),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: const Icon(Icons.delete_outline),
                              ),
                              secondaryBackground: Container(
                                alignment: Alignment.centerRight,
                                padding: const EdgeInsets.only(right: 20),
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.primary,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: const Icon(Icons.shopping_cart_outlined),
                              ),
                              onDismissed: (direction) async {
                                try {
                                  if (direction == DismissDirection.endToStart) {
                                    await widget.firestoreService
                                        .moveProductToShopping(
                                          widget.familyId,
                                          product,
                                        );
                                  } else {
                                    await widget.firestoreService.deleteProduct(
                                      widget.familyId,
                                      product.id,
                                    );
                                  }
                                } catch (e) {
                                  if (!context.mounted) {
                                    return;
                                  }
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('Ошибка: $e')),
                                  );
                                }
                              },
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () => _openProductDetails(product),
                                child: ProductCard(
                                  product: product,
                                  reminderLeadDays: widget.notificationDays,
                                  warningText: warningEntries.isEmpty
                                      ? null
                                      : warningEntries.join(', '),
                                  onRecipesTap: () {
                                    Navigator.of(context).pushNamed(
                                      RecipesScreen.routeName,
                                      arguments: RecipesArguments(
                                        familyId: widget.familyId,
                                        currentUserId: widget.currentUserId,
                                        productId: product.id,
                                      ),
                                    );
                                  },
                                ),
                              ),
                            );
                          },
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  List<String> _allergyWarningEntries({
    required List<FamilyMember> members,
    required Product product,
    required UserProfile? currentUserProfile,
    required String currentUserId,
  }) {
    if (product.allergens.isEmpty) {
      return const [];
    }
    final productAllergens = product.allergens
        .map((e) => e.toLowerCase().trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final entries = <String>[];
    if (currentUserProfile != null) {
      final conflicts = currentUserProfile.allergies
          .map((e) => e.toLowerCase().trim())
          .where((e) => e.isNotEmpty)
          .where(
            (userAllergy) => productAllergens.any(
              (productAllergy) =>
                  productAllergy == userAllergy ||
                  productAllergy.contains(userAllergy) ||
                  userAllergy.contains(productAllergy),
            ),
          )
          .toSet()
          .toList()
        ..sort();
      if (conflicts.isNotEmpty) {
        entries.add('${currentUserProfile.name} — ${conflicts.join(', ')}');
      }
    }
    for (final member in members) {
      if (member.id == currentUserId) {
        continue;
      }
      final conflicts = member.allergies
          .map((e) => e.toLowerCase().trim())
          .where((e) => e.isNotEmpty)
          .where(
            (memberAllergy) => productAllergens.any(
              (productAllergy) =>
                  productAllergy == memberAllergy ||
                  productAllergy.contains(memberAllergy) ||
                  memberAllergy.contains(productAllergy),
            ),
          )
          .toSet()
          .toList()
        ..sort();
      if (conflicts.isNotEmpty) {
        entries.add('${member.name} — ${conflicts.join(', ')}');
      }
    }
    return entries;
  }

  void _scheduleFridgeExpiryPushIfNeeded(List<Product> allProducts) {
    if (!widget.allowFridgeExpiryPushes || _fridgeExpiryPushCallbackScheduled) {
      return;
    }
    _fridgeExpiryPushCallbackScheduled = true;
    final captured = List<Product>.from(allProducts);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !widget.allowFridgeExpiryPushes) {
        return;
      }
      await _notifyExpiringProducts(captured);
      widget.onFridgeExpiryPushSessionFinished?.call();
    });
  }

  Future<void> _notifyExpiringProducts(List<Product> products) async {
    var spoiledCount = 0;
    var soonCount = 0;
    var reminderCount = 0;
    final lead = kAllowedReminderLeadDays.contains(widget.notificationDays)
        ? widget.notificationDays
        : 3;
    for (final product in products) {
      final days = product.daysToExpiry;
      if (days < 0) {
        spoiledCount++;
      } else if (days == lead) {
        reminderCount++;
      } else if (isSoonBucketForAggregate(days, lead)) {
        soonCount++;
      }
    }
    await FridgeAlertDispatcher.dispatchFridgeSessionSummary(
      spoiledCount: spoiledCount,
      soonCount: soonCount,
      reminderCount: reminderCount,
      reminderLeadDays: lead,
    );
  }

  Future<void> _openProductDetails(Product product) async {
    final dateLabel = DateFormat('dd.MM.yyyy').format(product.expiryDate);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Text(
                  product.name,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Text('Категория: ${product.category}'),
                const SizedBox(height: 8),
                Text('Срок годности: $dateLabel'),
                const SizedBox(height: 8),
                Text('Количество: x${product.quantity}'),
                if (product.notes != null &&
                    product.notes!.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Заметка: ${product.notes!.trim()}'),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () async {
                      Navigator.of(sheetContext).pop();
                      await _openEditProductDialog(product);
                    },
                    child: const Text('Редактировать'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openEditProductDialog(Product product) async {
    final nameController = TextEditingController(text: product.name);
    final categoryController = TextEditingController(text: product.category);
    final quantityController =
        TextEditingController(text: product.quantity.toString());
    final notesController = TextEditingController(text: product.notes ?? '');
    var selectedDate = DateTime(
      product.expiryDate.year,
      product.expiryDate.month,
      product.expiryDate.day,
    );

    final updatedProduct = await showDialog<Product>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final formattedDate = DateFormat('dd.MM.yyyy').format(selectedDate);
            return AlertDialog(
              title: const Text('Редактировать продукт'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(labelText: 'Название'),
                    ),
                    TextField(
                      controller: categoryController,
                      decoration: const InputDecoration(labelText: 'Категория'),
                    ),
                    TextField(
                      controller: quantityController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Количество'),
                    ),
                    TextField(
                      controller: notesController,
                      decoration: const InputDecoration(
                        labelText: 'Заметка',
                        hintText: 'Необязательно',
                      ),
                      maxLines: 2,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Text('Срок: $formattedDate'),
                        ),
                        TextButton(
                          onPressed: () async {
                            final now = DateTime.now();
                            final picked = await showDatePicker(
                              context: dialogContext,
                              initialDate: selectedDate,
                              firstDate: DateTime(now.year - 2),
                              lastDate: DateTime(now.year + 5),
                            );
                            if (picked == null) {
                              return;
                            }
                            setDialogState(() {
                              selectedDate = picked;
                            });
                          },
                          child: const Text('Изменить'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Отмена'),
                ),
                FilledButton(
                  onPressed: () {
                    final name = nameController.text.trim();
                    final category = categoryController.text.trim();
                    final quantity = int.tryParse(quantityController.text.trim());
                    if (name.isEmpty || category.isEmpty || quantity == null || quantity < 1) {
                      return;
                    }
                    Navigator.of(dialogContext).pop(
                      product.copyWith(
                        name: name,
                        category: category,
                        quantity: quantity,
                        expiryDate: selectedDate,
                        notes: notesController.text.trim().isEmpty
                            ? null
                            : notesController.text.trim(),
                      ),
                    );
                  },
                  child: const Text('Сохранить'),
                ),
              ],
            );
          },
        );
      },
    );

    nameController.dispose();
    categoryController.dispose();
    quantityController.dispose();
    notesController.dispose();

    if (updatedProduct == null) {
      return;
    }

    try {
      await widget.firestoreService.updateProduct(widget.familyId, updatedProduct);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Продукт обновлен')),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ошибка обновления: $e')),
      );
    }
  }

  List<Product> _applyFiltersAndSort(List<Product> allProducts) {
    final filtered = allProducts.where((product) {
      if (_categoryFilter != null &&
          product.category.trim().toLowerCase() !=
              _categoryFilter!.trim().toLowerCase()) {
        return false;
      }
      if (_query.isEmpty) {
        return true;
      }
      final name = product.name.toLowerCase();
      final category = product.category.toLowerCase();
      return name.contains(_query) || category.contains(_query);
    }).toList();

    filtered.sort((a, b) {
      switch (_sortMode) {
        case FridgeSortMode.expiryLongFirst:
          return b.expiryDate.compareTo(a.expiryDate);
        case FridgeSortMode.expiryShortFirst:
          return a.expiryDate.compareTo(b.expiryDate);
        case FridgeSortMode.category:
          final categoryCompare =
              a.category.toLowerCase().compareTo(b.category.toLowerCase());
          if (categoryCompare != 0) {
            return categoryCompare;
          }
          return a.expiryDate.compareTo(b.expiryDate);
      }
    });
    return filtered;
  }

  Future<bool> _confirmSwipeAction(
    BuildContext context, {
    required bool isDelete,
    required String productName,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(isDelete ? 'Удалить продукт?' : 'В список покупок?'),
          content: Text(
            isDelete
                ? '«$productName» будет удалён из холодильника.'
                : '«$productName» будет перенесён в список покупок.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(isDelete ? 'Удалить' : 'Перенести'),
            ),
          ],
        );
      },
    );
    return result ?? false;
  }

  Future<void> _openAddMethodSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Добавить продукт',
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                ListTile(
                  leading: const Icon(Icons.qr_code_scanner_outlined),
                  title: const Text('Штрихкод'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    Navigator.of(context).pushNamed(
                      ScannerScreen.routeName,
                      arguments: ScannerArguments(familyId: widget.familyId),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.edit_note_outlined),
                  title: const Text('Вручную'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    Navigator.of(context).pushNamed(
                      ManualAddProductScreen.routeName,
                      arguments: ManualAddArguments(familyId: widget.familyId),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.history_outlined),
                  title: const Text('Из истории'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    Navigator.of(context).pushNamed(
                      HistoryAddProductScreen.routeName,
                      arguments: HistoryAddArguments(familyId: widget.familyId),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
