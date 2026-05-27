import 'package:flutter/material.dart';

import '../models/product.dart';
import '../models/shopping_item.dart';
import '../services/firestore_service.dart';

class ShoppingScreen extends StatefulWidget {
  const ShoppingScreen({
    super.key,
    required this.familyId,
    required this.firestoreService,
  });

  final String familyId;
  final FirestoreService firestoreService;

  @override
  State<ShoppingScreen> createState() => _ShoppingScreenState();
}

class _ShoppingScreenState extends State<ShoppingScreen> {
  final TextEditingController _itemController = TextEditingController();
  List<String>? _localShoppingOrderIds;

  @override
  void dispose() {
    _itemController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Покупки'),
      ),
      body: StreamBuilder<List<ShoppingItem>>(
        stream: widget.firestoreService.streamShoppingItems(widget.familyId),
        builder: (context, shoppingSnapshot) {
          final serverItems = shoppingSnapshot.data ?? const <ShoppingItem>[];
          final items = _buildDisplayItems(serverItems);
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _itemController,
                        decoration: InputDecoration(
                          hintText: 'Новый товар',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onSubmitted: (_) => _addItem(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: _addItem,
                      icon: const Icon(Icons.add_circle),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          await _openFromFridgeSheet();
                        },
                        child: const Text('Из холодильника'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          await _openFromHistorySheet();
                        },
                        child: const Text('Из истории'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ReorderableListView.builder(
                  itemCount: items.length,
                  onReorder: (oldIndex, newIndex) {
                    final originalNewIndex = newIndex;
                    final reordered = [...items];
                    if (newIndex > oldIndex) {
                      newIndex -= 1;
                    }
                    final moved = reordered.removeAt(oldIndex);
                    reordered.insert(newIndex, moved);
                    setState(() {
                      _localShoppingOrderIds =
                          reordered.map((e) => e.id).toList(growable: false);
                    });
                    widget.firestoreService
                        .reorderShopping(
                          widget.familyId,
                          oldIndex,
                          originalNewIndex,
                        );
                  },
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return Dismissible(
                      key: ValueKey(item.id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        color: Colors.redAccent,
                        child: const Icon(Icons.delete),
                      ),
                      onDismissed: (_) {
                        widget.firestoreService
                            .deleteShoppingItem(widget.familyId, item.id);
                      },
                      child: CheckboxListTile(
                        key: ValueKey('check_${item.id}'),
                        title: Text(item.name),
                        value: item.checked,
                        onChanged: (value) {
                          if (value == null) {
                            return;
                          }
                          widget.firestoreService.toggleShoppingItem(
                            widget.familyId,
                            item,
                            value,
                          );
                        },
                        controlAffinity: ListTileControlAffinity.leading,
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _addItem() async {
    final name = _itemController.text.trim();
    if (name.isEmpty) {
      return;
    }
    try {
      _itemController.clear();
      await widget.firestoreService.addShoppingItem(
        widget.familyId,
        ShoppingItem(
          id: '',
          name: name,
          checked: false,
        ),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ошибка: $e')),
      );
    }
  }

  List<ShoppingItem> _buildDisplayItems(List<ShoppingItem> serverItems) {
    final localOrderIds = _localShoppingOrderIds;
    if (localOrderIds == null) {
      return serverItems;
    }

    if (localOrderIds.length != serverItems.length) {
      _localShoppingOrderIds = null;
      return serverItems;
    }

    final byId = {for (final item in serverItems) item.id: item};
    final reordered = <ShoppingItem>[];
    for (final id in localOrderIds) {
      final item = byId[id];
      if (item == null) {
        _localShoppingOrderIds = null;
        return serverItems;
      }
      reordered.add(item);
    }
    return reordered;
  }

  Future<void> _openFromFridgeSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.7,
            child: StreamBuilder<List<Product>>(
              stream: widget.firestoreService.streamFridgeProducts(widget.familyId),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final products = snapshot.data ?? const <Product>[];
                if (products.isEmpty) {
                  return const Center(child: Text('В холодильнике пока пусто'));
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: products.length,
                  itemBuilder: (context, index) {
                    final product = products[index];
                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.kitchen),
                        title: Text(product.name),
                        trailing: FilledButton(
                          onPressed: () async {
                            try {
                              await widget.firestoreService.moveProductToShopping(
                                widget.familyId,
                                product,
                                removeFromFridge: false,
                              );
                            } catch (e) {
                              if (!sheetContext.mounted) {
                                return;
                              }
                              ScaffoldMessenger.of(sheetContext).showSnackBar(
                                SnackBar(content: Text('Ошибка: $e')),
                              );
                            }
                          },
                          child: const Text('Добавить'),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        );
      },
    );
  }

  Future<void> _openFromHistorySheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.7,
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: widget.firestoreService.streamHistory(widget.familyId),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final history = snapshot.data ?? const <Map<String, dynamic>>[];
                final uniqueNames = <String>{};
                final deduplicated = <String>[];
                for (final entry in history) {
                  final name = entry['name']?.toString().trim() ?? '';
                  if (name.isEmpty) {
                    continue;
                  }
                  final key = name.toLowerCase();
                  if (uniqueNames.add(key)) {
                    deduplicated.add(name);
                  }
                }
                if (deduplicated.isEmpty) {
                  return const Center(child: Text('История пока пустая'));
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: deduplicated.length,
                  itemBuilder: (context, index) {
                    final name = deduplicated[index];
                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.history),
                        title: Text(name),
                        trailing: FilledButton(
                          onPressed: () async {
                            try {
                              await widget.firestoreService.addShoppingItem(
                                widget.familyId,
                                ShoppingItem(
                                  id: '',
                                  name: name,
                                  checked: false,
                                ),
                              );
                            } catch (e) {
                              if (!sheetContext.mounted) {
                                return;
                              }
                              ScaffoldMessenger.of(sheetContext).showSnackBar(
                                SnackBar(content: Text('Ошибка: $e')),
                              );
                            }
                          },
                          child: const Text('Добавить'),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        );
      },
    );
  }
}
