
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class StockScreen extends StatelessWidget {
  const StockScreen({super.key});

  final FirebaseFirestore db = FirebaseFirestore.instance;

  Future<void> updateStock({
    required String productId,
    required String productName,
    required int quantity,
    required String type,
  }) async {
    if (quantity <= 0) throw Exception('Quantity must be greater than zero.');

    final stockRef = db.collection('stock').doc(productId);
    final historyRef = db.collection('stock_history').doc();

    await db.runTransaction((transaction) async {
      final snapshot = await transaction.get(stockRef);
      final current = snapshot.exists
          ? (snapshot.data()?['quantity'] as num?)?.toInt() ?? 0
          : 0;

      if (type == 'OUT' && current < quantity) {
        throw Exception('Insufficient stock. Available: $current');
      }

      final updated = type == 'IN'
          ? current + quantity
          : current - quantity;

      transaction.set(stockRef, {
        'productId': productId,
        'productName': productName,
        'quantity': updated,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      transaction.set(historyRef, {
        'productId': productId,
        'productName': productName,
        'type': type,
        'quantity': quantity,
        'balance': updated,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> openStockDialog(
    BuildContext context,
    String productId,
    String productName,
    String type,
  ) async {
    final controller = TextEditingController();

    await showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(type == 'IN' ? 'Add Stock - $productName' : 'Stock Out - $productName'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Enter Quantity',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            child: const Text('Save'),
            onPressed: () async {
              final quantity = int.tryParse(controller.text.trim());
              if (quantity == null || quantity <= 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Enter a valid quantity')),
                );
                return;
              }

              try {
                await updateStock(
                  productId: productId,
                  productName: productName,
                  quantity: quantity,
                  type: type,
                );

                if (dialogContext.mounted) Navigator.pop(dialogContext);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Stock updated successfully')),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Error: $e')),
                  );
                }
              }
            },
          ),
        ],
      ),
    );

    controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Stock Management'),
        actions: [
          IconButton(
            tooltip: 'Stock History',
            icon: const Icon(Icons.history),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const StockHistoryScreen(),
                ),
              );
            },
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db.collection('products').orderBy('name').snapshots(),
        builder: (context, productSnapshot) {
          if (productSnapshot.hasError) {
            return Center(child: Text('Error: ${productSnapshot.error}'));
          }
          if (!productSnapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final products = productSnapshot.data!.docs;

          if (products.isEmpty) {
            return const Center(child: Text('Please add products first.'));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(10),
            itemCount: products.length,
            itemBuilder: (context, index) {
              final product = products[index];
              final name = (product.data()['name'] ?? '').toString();

              return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: db.collection('stock').doc(product.id).snapshots(),
                builder: (context, stockSnapshot) {
                  final quantity = stockSnapshot.data?.data()?['quantity'] is num
                      ? (stockSnapshot.data!.data()!['quantity'] as num).toInt()
                      : 0;

                  final lowStock = quantity <= 5;

                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name, style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          )),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Text('Available Stock: '),
                              Text(
                                '$quantity',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: lowStock ? Colors.red : Colors.green,
                                ),
                              ),
                              if (lowStock) ...[
                                const SizedBox(width: 8),
                                const Chip(
                                  label: Text('Low Stock'),
                                  backgroundColor: Color(0xFFFFE0E0),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            children: [
                              ElevatedButton.icon(
                                onPressed: () => openStockDialog(
                                  context, product.id, name, 'IN',
                                ),
                                icon: const Icon(Icons.add),
                                label: const Text('Stock In'),
                              ),
                              OutlinedButton.icon(
                                onPressed: quantity <= 0
                                    ? null
                                    : () => openStockDialog(
                                        context, product.id, name, 'OUT',
                                      ),
                                icon: const Icon(Icons.remove),
                                label: const Text('Stock Out'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class StockHistoryScreen extends StatelessWidget {
  const StockHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Stock History')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('stock_history')
            .orderBy('createdAt', descending: true)
            .limit(200)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final records = snapshot.data!.docs;

          if (records.isEmpty) {
            return const Center(child: Text('No stock history available.'));
          }

          return ListView.builder(
            itemCount: records.length,
            itemBuilder: (context, index) {
              final data = records[index].data();
              final isIn = data['type'] == 'IN';

              return ListTile(
                leading: Icon(
                  isIn ? Icons.arrow_downward : Icons.arrow_upward,
                  color: isIn ? Colors.green : Colors.red,
                ),
                title: Text((data['productName'] ?? '').toString()),
                subtitle: Text(
                  '${isIn ? 'Stock In' : 'Stock Out'}: ${data['quantity']}',
                ),
                trailing: Text(
                  'Balance: ${data['balance']}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

