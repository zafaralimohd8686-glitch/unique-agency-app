
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

const Color stockNavy = Color(0xFF08275D);

String stockValue(dynamic value) {
  return value?.toString().trim() ?? '';
}

bool stockMatches(
  String search,
  List<dynamic> values,
) {
  final text = values
      .map(stockValue)
      .join(' ')
      .toLowerCase();

  return search
      .toLowerCase()
      .trim()
      .split(RegExp(r'\s+'))
      .every((word) => text.contains(word));
}

String stockDate(dynamic value) {
  if (value is! Timestamp) return '';

  final date = value.toDate().toLocal();

  return '${date.day}/${date.month}/${date.year} '
      '${date.hour.toString().padLeft(2, '0')}:'
      '${date.minute.toString().padLeft(2, '0')}';
}

// ================================================
// COMMON SEARCH BAR
// ================================================

class StockSearchBar extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  const StockSearchBar({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: stockNavy,
          ),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                  icon: const Icon(Icons.close),
                ),
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius:
                BorderRadius.circular(14),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius:
                BorderRadius.circular(14),
            borderSide: const BorderSide(
              color: Color(0xFFBCC9DD),
            ),
          ),
        ),
      ),
    );
  }
}

// ================================================
// STOCK MANAGEMENT
// ================================================

class StockScreen extends StatefulWidget {
  const StockScreen({super.key});

  @override
  State<StockScreen> createState() =>
      _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {

  final FirebaseFirestore db =
      FirebaseFirestore.instance;

  final searchController =
      TextEditingController();

  String search = '';

  late Stream<QuerySnapshot<Map<String, dynamic>>>
      productStream;

  late Stream<QuerySnapshot<Map<String, dynamic>>>
      brandStream;

  @override
  void initState() {
    super.initState();

    productStream = db
        .collection('products')
        .orderBy('name')
        .snapshots();

    brandStream = db
        .collection('brands')
        .snapshots();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  // ==============================================
  // UPDATE STOCK
  // ==============================================

  Future<void> updateStock({
    required String productId,
    required String productName,
    required int quantity,
    required String type,
  }) async {
    if (quantity <= 0) {
      throw Exception(
        'Quantity must be greater than zero',
      );
    }

    if (!['IN', 'OUT'].contains(type)) {
      throw Exception('Invalid stock movement');
    }

    final stockRef =
        db.collection('stock').doc(productId);

    final historyRef =
        db.collection('stock_history').doc();

    await db.runTransaction((transaction) async {
      final snapshot =
          await transaction.get(stockRef);

      final current = snapshot.exists
          ? (snapshot.data()?['quantity'] as num?)
                  ?.toInt() ??
              0
          : 0;

      if (type == 'OUT' &&
          current < quantity) {
        throw Exception(
          'Insufficient stock. '
          'Available: $current',
        );
      }

      final updated = type == 'IN'
          ? current + quantity
          : current - quantity;

      transaction.set(stockRef, {
        'productId': productId,
        'productName': productName,
        'quantity': updated,
        'updatedAt':
            FieldValue.serverTimestamp(),
      });

      transaction.set(historyRef, {
        'productId': productId,
        'productName': productName,
        'type': type,
        'quantity': quantity,
        'balance': updated,
        'createdAt':
            FieldValue.serverTimestamp(),
      });
    });
  }

  // ==============================================
  // STOCK IN / OUT DIALOG
  // ==============================================

  Future<void> openStockDialog(
    BuildContext context,
    String productId,
    String productName,
    String type,
  ) async {
    final controller =
        TextEditingController();

    bool saving = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) =>
          StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          return PopScope(
            canPop: !saving,
            child: AlertDialog(
              title: Text(
                type == 'IN'
                    ? 'Add Stock - $productName'
                    : 'Stock Out - $productName',
              ),
              content: TextField(
                controller: controller,
                enabled: !saving,
                keyboardType:
                    TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter
                      .digitsOnly,
                ],
                decoration:
                    const InputDecoration(
                  labelText: 'Enter Quantity',
                  border: OutlineInputBorder(),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving
                      ? null
                      : () => Navigator.pop(
                            dialogContext,
                          ),
                  child: const Text('CANCEL'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: stockNavy,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: saving
                      ? null
                      : () async {
                          final quantity =
                              int.tryParse(
                            controller.text.trim(),
                          );

                          if (quantity == null ||
                              quantity <= 0) {
                            ScaffoldMessenger.of(
                              context,
                            ).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Enter a valid quantity',
                                ),
                              ),
                            );
                            return;
                          }

                          setDialogState(() {
                            saving = true;
                          });

                          try {
                            await updateStock(
                              productId: productId,
                              productName:
                                  productName,
                              quantity: quantity,
                              type: type,
                            );

                            if (dialogContext.mounted) {
                              Navigator.pop(
                                dialogContext,
                              );
                            }

                            if (context.mounted) {
                              ScaffoldMessenger.of(
                                context,
                              ).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Stock updated successfully',
                                  ),
                                ),
                              );
                            }

                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(
                                context,
                              ).showSnackBar(
                                SnackBar(
                                  content:
                                      Text('Error: $e'),
                                ),
                              );
                            }

                            if (dialogContext.mounted) {
                              setDialogState(() {
                                saving = false;
                              });
                            }
                          }
                        },

                  child: Text(
                    saving ? 'SAVING...' : 'SAVE',
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    controller.dispose();
  }

  // ==============================================
  // PRODUCT STOCK CARD
  // ==============================================

  Widget productCard(
    QueryDocumentSnapshot<Map<String, dynamic>>
        product,
    String brandName,
  ) {
    final data = product.data();

    final name = stockValue(data['name']);

    return StreamBuilder<
        DocumentSnapshot<Map<String, dynamic>>>(
      stream: db
          .collection('stock')
          .doc(product.id)
          .snapshots(),
      builder: (context, snapshot) {
        final rawQuantity =
            snapshot.data?.data()?['quantity'];

        final quantity = rawQuantity is num
            ? rawQuantity.toInt()
            : 0;

        final lowStock = quantity <= 5;

        final ready = snapshot.hasData &&
            !snapshot.hasError &&
            !snapshot.data!.metadata.isFromCache &&
            !snapshot.data!.metadata.hasPendingWrites;

        return Card(
          elevation: 3,
          margin:
              const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(
            borderRadius:
                BorderRadius.circular(15),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor:
                          stockNavy.withOpacity(0.10),
                      child: const Icon(
                        Icons.inventory_2_rounded,
                        color: stockNavy,
                      ),
                    ),

                    const SizedBox(width: 12),

                    Expanded(
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(
                              color: stockNavy,
                              fontSize: 17,
                              fontWeight:
                                  FontWeight.bold,
                            ),
                          ),

                          if (brandName.isNotEmpty)
                            Text(
                              brandName,
                              style: const TextStyle(
                                color: Colors.blueGrey,
                              ),
                            ),

                          if (stockValue(
                            data['productCode'] ??
                                data['sku'],
                          ).isNotEmpty)
                            Text(
                              'Code: ${stockValue(
                                data['productCode'] ??
                                    data['sku'],
                              )}',
                            ),
                        ],
                      ),
                    ),
                  ],
                ),

                const Divider(),

                if (snapshot.hasError)
                  const Text(
                    'Unable to load stock',
                    style: TextStyle(
                      color: Colors.red,
                    ),
                  )
                else if (!ready)
                  const Text(
                    'Waiting for verified stock...',
                  )
                else
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Available Stock',
                        ),
                      ),

                      Text(
                        '$quantity',
                        style: TextStyle(
                          color: lowStock
                              ? Colors.red
                              : Colors.green,
                          fontSize: 25,
                          fontWeight:
                              FontWeight.w900,
                        ),
                      ),

                      const SizedBox(width: 8),

                      Chip(
                        label: Text(
                          quantity == 0
                              ? 'Out of Stock'
                              : lowStock
                                  ? 'Low Stock'
                                  : 'Available',
                          style: const TextStyle(
                            fontSize: 11,
                          ),
                        ),
                        backgroundColor: lowStock
                            ? Colors.red.shade100
                            : Colors.green.shade100,
                      ),
                    ],
                  ),

                const SizedBox(height: 8),

                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: ready
                            ? () => openStockDialog(
                                  context,
                                  product.id,
                                  name,
                                  'IN',
                                )
                            : null,
                        icon: const Icon(
                          Icons.add,
                        ),
                        label:
                            const Text('Stock In'),
                        style:
                            ElevatedButton.styleFrom(
                          backgroundColor:
                              Colors.green.shade700,
                          foregroundColor:
                              Colors.white,
                        ),
                      ),
                    ),

                    const SizedBox(width: 10),

                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed:
                            !ready || quantity <= 0
                                ? null
                                : () =>
                                    openStockDialog(
                                      context,
                                      product.id,
                                      name,
                                      'OUT',
                                    ),
                        icon: const Icon(
                          Icons.remove,
                        ),
                        label:
                            const Text('Stock Out'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ==============================================
  // BUILD STOCK LIST
  // ==============================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor:
          const Color(0xFFEDF2FA),

      appBar: AppBar(
        title: const Text('Stock Management'),
        backgroundColor: stockNavy,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Stock History',
            icon: const Icon(Icons.history),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      const StockHistoryScreen(),
                ),
              );
            },
          ),
        ],
      ),

      body: Column(
        children: [
          StockSearchBar(
            controller: searchController,
            hint: 'Search product, brand or code',
            onChanged: (value) {
              setState(() {
                search = value.trim();
              });
            },
          ),

          Expanded(
            child: StreamBuilder<
                QuerySnapshot<
                    Map<String, dynamic>>>(
              stream: brandStream,
              builder: (context, brandSnapshot) {

                final brands = <String, String>{
                  for (final doc
                      in brandSnapshot.data?.docs ?? [])
                    doc.id: stockValue(
                      doc.data()['name'] ??
                          doc.data()['brandName'],
                    ),
                };

                return StreamBuilder<
                    QuerySnapshot<
                        Map<String, dynamic>>>(
                  stream: productStream,
                  builder: (
                    context,
                    productSnapshot,
                  ) {

                    if (productSnapshot.hasError) {
                      return Center(
                        child: Text(
                          'Error: '
                          '${productSnapshot.error}',
                        ),
                      );
                    }

                    if (!productSnapshot.hasData) {
                      return const Center(
                        child:
                            CircularProgressIndicator(),
                      );
                    }

                    final allProducts =
                        productSnapshot
                            .data!.docs;

                    String productBrand(
                      Map<String, dynamic> data,
                    ) {
                      final direct = stockValue(
                        data['brandName'],
                      );

                      if (direct.isNotEmpty) {
                        return direct;
                      }

                      final brandId = stockValue(
                        data['brandId'] ??
                            data['brandID'] ??
                            data['brand'],
                      );

                      return brands[brandId] ??
                          stockValue(data['brand']);
                    }

                    final products =
                        allProducts.where((doc) {
                      final data = doc.data();

                      return stockMatches(
                        search,
                        [
                          data['name'],
                          data['productName'],
                          productBrand(data),
                          data['brandId'],
                          data['productCode'],
                          data['sku'],
                          data['barcode'],
                          doc.id,
                        ],
                      );
                    }).toList();

                    if (allProducts.isEmpty) {
                      return const Center(
                        child: Text(
                          'Please add products first',
                        ),
                      );
                    }

                    return Column(
                      children: [
                        Padding(
                          padding:
                              const EdgeInsets.fromLTRB(
                            15, 0, 15, 8,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${products.length} of '
                                  '${allProducts.length} Products',
                                  style:
                                      const TextStyle(
                                    color: stockNavy,
                                    fontWeight:
                                        FontWeight.bold,
                                  ),
                                ),
                              ),

                              if (brandSnapshot.hasError)
                                const Text(
                                  'Brand data unavailable',
                                  style: TextStyle(
                                    color: Colors.orange,
                                    fontSize: 10,
                                  ),
                                ),
                            ],
                          ),
                        ),

                        Expanded(
                          child: products.isEmpty
                              ? const Center(
                                  child: Text(
                                    'No matching products found',
                                  ),
                                )
                              : ListView.builder(
                                  padding:
                                      const EdgeInsets.all(
                                    12,
                                  ),
                                  itemCount:
                                      products.length,
                                  itemBuilder:
                                      (context, index) {
                                    final product =
                                        products[index];

                                    return productCard(
                                      product,
                                      productBrand(
                                        product.data(),
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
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
}

// ================================================
// STOCK HISTORY WITH SEARCH
// ================================================

class StockHistoryScreen extends StatefulWidget {
  const StockHistoryScreen({super.key});

  @override
  State<StockHistoryScreen> createState() =>
      _StockHistoryScreenState();
}

class _StockHistoryScreenState
    extends State<StockHistoryScreen> {

  final searchController =
      TextEditingController();

  String search = '';
  String typeFilter = 'All';

  late Stream<QuerySnapshot<Map<String, dynamic>>>
      historyStream;

  @override
  void initState() {
    super.initState();

    historyStream = FirebaseFirestore.instance
        .collection('stock_history')
        .orderBy(
          'createdAt',
          descending: true,
        )
        .limit(200)
        .snapshots();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor:
          const Color(0xFFEDF2FA),

      appBar: AppBar(
        title: const Text('Stock History'),
        backgroundColor: stockNavy,
        foregroundColor: Colors.white,
      ),

      body: Column(
        children: [
          StockSearchBar(
            controller: searchController,
            hint: 'Search product or date',
            onChanged: (value) {
              setState(() {
                search = value.trim();
              });
            },
          ),

          Padding(
            padding:
                const EdgeInsets.symmetric(
              horizontal: 12,
            ),
            child: DropdownButtonFormField<String>(
              value: typeFilter,
              decoration:
                  const InputDecoration(
                labelText: 'Stock Movement',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'All',
                  child: Text('All Movements'),
                ),
                DropdownMenuItem(
                  value: 'IN',
                  child: Text('Stock In'),
                ),
                DropdownMenuItem(
                  value: 'OUT',
                  child: Text('Stock Out'),
                ),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() {
                    typeFilter = value;
                  });
                }
              },
            ),
          ),

          const Padding(
            padding: EdgeInsets.all(10),
            child: Text(
              'Search within latest 200 stock movements',
              style: TextStyle(
                color: Colors.blueGrey,
                fontSize: 11,
              ),
            ),
          ),

          Expanded(
            child: StreamBuilder<
                QuerySnapshot<
                    Map<String, dynamic>>>(
              stream: historyStream,
              builder: (context, snapshot) {

                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      'Error: ${snapshot.error}',
                    ),
                  );
                }

                if (!snapshot.hasData) {
                  return const Center(
                    child:
                        CircularProgressIndicator(),
                  );
                }

                final records =
                    snapshot.data!.docs
                        .where((doc) {
                  final data = doc.data();

                  final matchesType =
                      typeFilter == 'All' ||
                          data['type'] ==
                              typeFilter;

                  return matchesType &&
                      stockMatches(
                        search,
                        [
                          data['productName'],
                          data['productId'],
                          data['type'],
                          data['type'] == 'IN'
                              ? 'Stock In'
                              : 'Stock Out',
                          stockDate(
                            data['createdAt'],
                          ),
                        ],
                      );
                }).toList();

                if (records.isEmpty) {
                  return const Center(
                    child: Text(
                      'No matching stock history',
                    ),
                  );
                }

                return ListView.builder(
                  padding:
                      const EdgeInsets.all(12),
                  itemCount: records.length,
                  itemBuilder:
                      (context, index) {

                    final data =
                        records[index].data();

                    final isIn =
                        data['type'] == 'IN';

                    final color = isIn
                        ? Colors.green.shade700
                        : Colors.red.shade700;

                    return Card(
                      child: Padding(
                        padding:
                            const EdgeInsets.all(
                          13,
                        ),
                        child: Column(
                          crossAxisAlignment:
                              CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  backgroundColor:
                                      color.withOpacity(
                                    0.1,
                                  ),
                                  child: Icon(
                                    isIn
                                        ? Icons.arrow_downward
                                        : Icons.arrow_upward,
                                    color: color,
                                  ),
                                ),

                                const SizedBox(
                                  width: 12,
                                ),

                                Expanded(
                                  child: Text(
                                    stockValue(
                                      data['productName'],
                                    ),
                                    style:
                                        const TextStyle(
                                      color: stockNavy,
                                      fontSize: 17,
                                      fontWeight:
                                          FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            const Divider(),

                            Text(
                              isIn
                                  ? 'Stock In: ${data['quantity']}'
                                  : 'Stock Out: ${data['quantity']}',
                              style: TextStyle(
                                color: color,
                                fontWeight:
                                    FontWeight.bold,
                              ),
                            ),

                            const SizedBox(height: 5),

                            Text(
                              'Balance: ${data['balance']}',
                              style:
                                  const TextStyle(
                                fontWeight:
                                    FontWeight.bold,
                              ),
                            ),

                            Text(
                              stockDate(
                                data['createdAt'],
                              ),
                              style:
                                  const TextStyle(
                                color: Colors.blueGrey,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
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
}
