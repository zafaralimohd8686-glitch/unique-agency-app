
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


  String selectedBrand = '';

  Widget productCard(QueryDocumentSnapshot<Map<String, dynamic>> product, String brandName) {
    final data = product.data();
    final name = stockProductName(data);
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: db.collection('stock').doc(product.id).snapshots(includeMetadataChanges: true),
      builder: (context, snapshot) {
        final quantity = stockQuantity(snapshot.data);
        final ready = stockVerified(snapshot);
        return Card(
          elevation: 5,
          color: Colors.white,
          shadowColor: const Color(0x3008275D),
          margin: const EdgeInsets.only(bottom: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFDCE5F2))),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.push<void>(context, MaterialPageRoute(
                    builder: (_) => StockProductDetailsScreen(
                      productId: product.id, brandName: brandName,
                      onStockMovement: openStockDialog,
                    ),
                  )),
                  child: Row(children: [
                    StockProductPhoto(url: stockValue(data['imageUrl']), size: 76),
                    const SizedBox(width: 10),
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: const TextStyle(color: stockNavy, fontSize: 17,
                          fontWeight: FontWeight.w900)),
                        if (brandName.isNotEmpty) Text(brandName,
                          style: const TextStyle(color: Colors.blueGrey)),
                        const SizedBox(height: 4),
                        Text('MRP: ' + stockMoney(data['mrp'])),
                        const SizedBox(height: 5),
                        const Text('Available Stock', style: TextStyle(fontSize: 12)),
                        Text(ready ? '$quantity' : '鈥�', style: TextStyle(
                          fontSize: 23, fontWeight: FontWeight.w900,
                          color: ready && quantity > 5 ? Colors.green.shade800 : Colors.red.shade700)),
                        if (!ready) Text(snapshot.hasError ? 'Stock unavailable' : 'Waiting for verified stock',
                          style: const TextStyle(fontSize: 10)),
                      ],
                    )),
                  ]),
                ),
              ),
              const SizedBox(width: 5),
              StockMovementButton(isAdd: false, onPressed: ready && quantity > 0
                ? () => openStockDialog(context, product.id, name, 'OUT') : null),
              const SizedBox(width: 5),
              StockMovementButton(isAdd: true, onPressed: ready
                ? () => openStockDialog(context, product.id, name, 'IN') : null),
            ]),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEDF2FA),
      appBar: AppBar(
        title: const Text('Stock Management'),
        backgroundColor: stockNavy,
        foregroundColor: Colors.white,
        actions: [
          IconButton(tooltip: 'Stock History', icon: const Icon(Icons.history),
            onPressed: () => Navigator.push<void>(context, MaterialPageRoute(
              builder: (_) => const StockHistoryScreen(),
            ))),
        ],
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: brandStream,
        builder: (context, brandSnapshot) {
          final brands = <String, String>{
            for (final doc in brandSnapshot.data?.docs ?? [])
              doc.id: stockValue(doc.data()['name'] ?? doc.data()['brandName']),
          };
          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: productStream,
            builder: (context, productSnapshot) {
              if (productSnapshot.hasError) {
                return const Center(child: Text('Unable to load products'));
              }
              if (!productSnapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final allProducts = productSnapshot.data!.docs;
              String productBrand(Map<String, dynamic> data) {
                final id = stockValue(data['brandId'] ?? data['brandID'] ?? data['brand']);
                final registered = brands[id] ?? '';
                final direct = stockValue(data['brandName']);
                if (registered.isNotEmpty) return registered;
                if (direct.isNotEmpty) return direct;
                return stockValue(data['brand']);
              }
              String brandKey(Map<String, dynamic> data) => productBrand(data).trim().toLowerCase();
              final options = <String, String>{};
              for (final name in brands.values) {
                if (name.trim().isNotEmpty) options[name.trim().toLowerCase()] = name;
              }
              for (final doc in allProducts) {
                final name = productBrand(doc.data());
                if (name.isNotEmpty) options.putIfAbsent(brandKey(doc.data()), () => name);
              }
              final sorted = options.entries.toList()
                ..sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));
              final activeBrand = options.containsKey(selectedBrand) ? selectedBrand : '';
              final products = allProducts.where((doc) {
                final data = doc.data();
                return (activeBrand.isEmpty || brandKey(data) == activeBrand) &&
                    stockMatches(search, [
                      data['name'], data['productName'], productBrand(data),
                      data['brandId'], data['productCode'], data['sku'], data['barcode'], doc.id,
                    ]);
              }).toList();

              return Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: DropdownButtonFormField<String>(
                    value: activeBrand,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Select Brand', prefixIcon: const Icon(Icons.business, color: stockNavy),
                      filled: true, fillColor: Colors.white,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('All Brands')),
                      ...sorted.map((item) => DropdownMenuItem(value: item.key,
                        child: Text(item.value, overflow: TextOverflow.ellipsis))),
                    ],
                    onChanged: (v) => setState(() => selectedBrand = v ?? ''),
                  ),
                ),
                StockSearchBar(controller: searchController, hint: 'Search product, brand or code',
                  onChanged: (v) => setState(() => search = v.trim())),
                Padding(
                  padding: const EdgeInsets.fromLTRB(15, 0, 15, 8),
                  child: Row(children: [
                    Expanded(child: Text(products.length.toString() + ' of ' + allProducts.length.toString() + ' Products',
                      style: const TextStyle(color: stockNavy, fontWeight: FontWeight.bold))),
                    if (brandSnapshot.hasError) const Text('Brand data unavailable',
                      style: TextStyle(color: Colors.orange, fontSize: 10)),
                  ]),
                ),
                Expanded(child: products.isEmpty
                  ? Center(child: Text(allProducts.isEmpty ? 'Please add products first' : 'No matching products found'))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                      itemCount: products.length,
                      itemBuilder: (context, i) => productCard(products[i], productBrand(products[i].data())),
                    )),
              ]);
            },
          );
        },
      ),
    );
  }
}

String stockProductName(Map<String, dynamic> data) {
  final name = stockValue(data['name']);
  final alternate = stockValue(data['productName']);
  return name.isNotEmpty ? name : alternate.isNotEmpty ? alternate : 'Product';
}

String stockMoney(dynamic v) {
  final amount = v is num ? v.toDouble() : double.tryParse(stockValue(v));
  return amount != null && amount.isFinite ? '鈧�' + amount.toStringAsFixed(2) : 'Not available';
}

String stockPercent(dynamic v) {
  final rate = v is num ? v.toDouble() : double.tryParse(stockValue(v));
  return rate != null && rate.isFinite ? rate.toStringAsFixed(2) + '%' : 'Not available';
}

int stockQuantity(DocumentSnapshot<Map<String, dynamic>>? snapshot) {
  final raw = snapshot?.data()?['quantity'];
  return raw is num ? raw.toInt() : 0;
}

bool stockVerified(AsyncSnapshot<DocumentSnapshot<Map<String, dynamic>>> snapshot) {
  return snapshot.hasData && !snapshot.hasError &&
      !snapshot.data!.metadata.isFromCache && !snapshot.data!.metadata.hasPendingWrites;
}

class StockProductPhoto extends StatelessWidget {
  final String url;
  final double size;
  const StockProductPhoto({super.key, required this.url, required this.size});

  Widget placeholder() => const Center(child: Icon(Icons.image_not_supported_outlined,
    color: Colors.blueGrey, size: 30));

  @override
  Widget build(BuildContext context) {
    final uri = Uri.tryParse(url);
    final valid = uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
    return Container(
      width: size, height: size,
      decoration: BoxDecoration(color: const Color(0xFFF1F5FA),
        borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: valid ? Image.network(url, fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => placeholder()) : placeholder(),
    );
  }
}

class StockMovementButton extends StatelessWidget {
  final bool isAdd;
  final VoidCallback? onPressed;
  const StockMovementButton({super.key, required this.isAdd, this.onPressed});
  @override
  Widget build(BuildContext context) {
    return Material(
      color: onPressed == null ? Colors.grey.shade300
          : isAdd ? Colors.green.shade700 : Colors.red.shade700,
      elevation: onPressed == null ? 0 : 3, shape: const CircleBorder(),
      child: IconButton(
        tooltip: isAdd ? 'Stock In' : 'Stock Out',
        constraints: const BoxConstraints.tightFor(width: 48, height: 48),
        padding: EdgeInsets.zero,
        icon: Icon(isAdd ? Icons.add : Icons.remove, color: Colors.white),
        onPressed: onPressed,
      ),
    );
  }
}

class StockProductDetailsScreen extends StatelessWidget {
  final String productId;
  final String brandName;
  final Future<void> Function(BuildContext, String, String, String) onStockMovement;
  const StockProductDetailsScreen({super.key, required this.productId,
    required this.brandName, required this.onStockMovement});

  Widget detail(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Row(children: [
      Expanded(child: Text(label)),
      Expanded(child: Text(value, textAlign: TextAlign.end,
        style: const TextStyle(color: stockNavy, fontWeight: FontWeight.w700))),
    ]),
  );

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('Product Details'), backgroundColor: stockNavy,
        foregroundColor: Colors.white),
      backgroundColor: const Color(0xFFEDF2FA),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: db.collection('products').doc(productId).snapshots(),
        builder: (context, productSnapshot) {
          if (productSnapshot.hasError) return const Center(child: Text('Unable to load product'));
          if (!productSnapshot.hasData) return const Center(child: CircularProgressIndicator());
          final data = productSnapshot.data!.data();
          if (data == null) return const Center(child: Text('Product not found'));
          final name = stockProductName(data);
          final currentBrand = stockValue(data['brandName']);
          final description = stockValue(data['description']);
          final code = stockValue(data['productCode'] ?? data['sku'] ?? data['barcode']);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(elevation: 4, child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(children: [
                  StockProductPhoto(url: stockValue(data['imageUrl']), size: 210),
                  const SizedBox(height: 14),
                  Text(name, textAlign: TextAlign.center, style: const TextStyle(
                    color: stockNavy, fontSize: 23, fontWeight: FontWeight.w900)),
                  Text(currentBrand.isNotEmpty ? currentBrand : brandName),
                  if (code.isNotEmpty) Text('Code: $code'),
                ]),
              )),
              Card(elevation: 3, child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  detail('MRP', stockMoney(data['mrp'])),
                  const Divider(),
                  detail('Dealer Price (DP)', stockMoney(data['distributorPrice'] ?? data['wholesalePrice'])),
                  const Divider(),
                  detail('Margin Rate', stockPercent(data['marginRate'] ?? data['marginPercent'])),
                  const Divider(),
                  detail('Margin Amount', stockMoney(data['margin'])),
                ]),
              )),
              Card(elevation: 3, child: Padding(
                padding: const EdgeInsets.all(16),
                child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                  stream: db.collection('stock').doc(productId).snapshots(includeMetadataChanges: true),
                  builder: (context, snapshot) {
                    final qty = stockQuantity(snapshot.data);
                    final ready = stockVerified(snapshot);
                    return Row(children: [
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('Available Stock'),
                        Text(ready ? '$qty' : '鈥�', style: TextStyle(fontSize: 30,
                          fontWeight: FontWeight.w900, color: ready && qty > 5 ? Colors.green : Colors.red)),
                        if (!ready) const Text('Verified stock unavailable'),
                      ])),
                      StockMovementButton(isAdd: false, onPressed: ready && qty > 0
                        ? () => onStockMovement(context, productId, name, 'OUT') : null),
                      const SizedBox(width: 8),
                      StockMovementButton(isAdd: true, onPressed: ready
                        ? () => onStockMovement(context, productId, name, 'IN') : null),
                    ]);
                  },
                ),
              )),
              if (description.isNotEmpty) Card(child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Product Description', style: TextStyle(fontWeight: FontWeight.bold, color: stockNavy)),
                  const SizedBox(height: 8), Text(description),
                ]),
              )),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => Navigator.push<void>(context, MaterialPageRoute(
                  builder: (_) => StockHistoryScreen(productId: productId),
                )),
                icon: const Icon(Icons.history), label: const Text('VIEW PRODUCT STOCK HISTORY'),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ================================================
// STOCK HISTORY WITH SEARCH
// ================================================

class StockHistoryScreen extends StatefulWidget {
  final String? productId;
  const StockHistoryScreen({super.key, this.productId});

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

                  return (widget.productId == null || data['productId'] == widget.productId) &&
                      matchesType &&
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
