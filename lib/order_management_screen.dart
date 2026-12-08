
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

double toAmount(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0.0;
}

String money(dynamic value) {
  return '₹${toAmount(value).toStringAsFixed(2)}';
}

// ------------------------------------------------------------
// ORDER MANAGEMENT SCREEN
// ------------------------------------------------------------

class OrderManagementScreen extends StatelessWidget {
  const OrderManagementScreen({super.key});

  final Color primaryColor = const Color(0xFF1565C0);

  Future<void> updateStatus(String orderId, String status) async {
    await FirebaseFirestore.instance
        .collection('orders')
        .doc(orderId)
        .update({
      'status': status,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteOrder(
    BuildContext context,
    String orderId,
    String orderNumber,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Order?'),
        content: Text(
          'Are you sure you want to delete order $orderNumber?\n\n'
          'Its associated payment history will also be deleted. '
          'This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final db = FirebaseFirestore.instance;

      final payments = await db
          .collection('payments')
          .where('orderId', isEqualTo: orderId)
          .get();

      // Delete payment records in batches of 450.
      for (var i = 0; i < payments.docs.length; i += 450) {
        final batch = db.batch();
        final end = (i + 450 < payments.docs.length)
            ? i + 450
            : payments.docs.length;

        for (var j = i; j < end; j++) {
          batch.delete(payments.docs[j].reference);
        }

        await batch.commit();
      }

      // Delete the order after its payment history.
      await db.collection('orders').doc(orderId).delete();

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Order deleted successfully.'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Delete Error: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Order Management'),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const NewOrderScreen(),
            ),
          );
        },
        icon: const Icon(Icons.add_shopping_cart),
        label: const Text('New Order'),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('orders')
            .orderBy('createdAt', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text('Error: ${snapshot.error}'),
            );
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final orders = snapshot.data?.docs ?? [];

          if (orders.isEmpty) {
            return const Center(
              child: Text(
                'No orders found.\nTap New Order to create an order.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
            itemCount: orders.length,
            itemBuilder: (context, index) {
              final doc = orders[index];
              final data = doc.data();

              final total = toAmount(data['totalAmount']);
              final paid = toAmount(data['amountPaid']);
              final balance = toAmount(data['balanceDue']);
              final status = data['status']?.toString() ?? 'Pending';
              final orderNumber =
                  data['orderNumber']?.toString() ?? doc.id;

              return Card(
                elevation: 2,
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              orderNumber,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),

                          // Edit, Delete and Status menu
                          PopupMenuButton<String>(
                            tooltip: 'Order options',
                            onSelected: (value) async {
                              if (value == 'edit') {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => NewOrderScreen(
                                      editOrderId: doc.id,
                                      initialData: data,
                                    ),
                                  ),
                                );
                              } else if (value == 'delete') {
                                await deleteOrder(
                                  context,
                                  doc.id,
                                  orderNumber,
                                );
                              } else if (value.startsWith('status:')) {
                                final newStatus =
                                    value.substring('status:'.length);

                                try {
                                  await updateStatus(doc.id, newStatus);
                                } catch (e) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context)
                                        .showSnackBar(
                                      SnackBar(
                                        content: Text('Error: $e'),
                                      ),
                                    );
                                  }
                                }
                              }
                            },
                            itemBuilder: (context) => const [
                              PopupMenuItem(
                                value: 'edit',
                                child: Row(
                                  children: [
                                    Icon(Icons.edit, color: Colors.blue),
                                    SizedBox(width: 10),
                                    Text('Edit Order'),
                                  ],
                                ),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Row(
                                  children: [
                                    Icon(Icons.delete, color: Colors.red),
                                    SizedBox(width: 10),
                                    Text('Delete Order'),
                                  ],
                                ),
                              ),
                              PopupMenuDivider(),
                              PopupMenuItem(
                                enabled: false,
                                child: Text(
                                  'Change Status',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              PopupMenuItem(
                                value: 'status:Pending',
                                child: Text('Pending'),
                              ),
                              PopupMenuItem(
                                value: 'status:Picked Up',
                                child: Text('Picked Up'),
                              ),
                              PopupMenuItem(
                                value: 'status:Delivered',
                                child: Text('Delivered'),
                              ),
                              PopupMenuItem(
                                value: 'status:Cancelled',
                                child: Text('Cancelled'),
                              ),
                            ],
                            child: Chip(
                              label: Text(status),
                              backgroundColor: status == 'Delivered'
                                  ? Colors.green.shade100
                                  : status == 'Cancelled'
                                      ? Colors.red.shade100
                                      : Colors.orange.shade100,
                            ),
                          ),
                        ],
                      ),

                      const Divider(),

                      Text(
                        data['shopName']?.toString() ??
                            data['retailerName']?.toString() ??
                            'Retailer',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),

                      if ((data['retailerName'] ?? '')
                          .toString()
                          .isNotEmpty)
                        Text('Name: ${data['retailerName']}'),

                      if ((data['retailerMobile'] ?? '')
                          .toString()
                          .isNotEmpty)
                        Text('Mobile: ${data['retailerMobile']}'),

                      if ((data['retailerAddress'] ?? '')
                          .toString()
                          .isNotEmpty)
                        Text('Address: ${data['retailerAddress']}'),

                      const SizedBox(height: 10),

                      const Text(
                        'Order Items',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),

                      const SizedBox(height: 5),

                      if (data['items'] is List)
                        ...((data['items'] as List).map((item) {
                          if (item is! Map) {
                            return const SizedBox.shrink();
                          }

                          final quantity = toAmount(item['quantity']);
                          final price = toAmount(item['unitPrice']);

                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Text(
                              '${item['productName'] ?? 'Product'}'
                              '  x $quantity  = '
                              '${money(item['lineTotal'] ?? quantity * price)}',
                            ),
                          );
                        })),

                      const Divider(),

                      _amountRow('Total Amount', total),
                      _amountRow('Paid Amount', paid),
                      _amountRow(
                        'Balance Due',
                        balance,
                        bold: true,
                      ),

                      const SizedBox(height: 10),

                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                showDialog(
                                  context: context,
                                  builder: (_) => PaymentHistoryDialog(
                                    orderId: doc.id,
                                    orderNumber: orderNumber,
                                  ),
                                );
                              },
                              icon: const Icon(Icons.history),
                              label: const Text('Payment History'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (balance > 0 && status != 'Cancelled')
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  showDialog(
                                    context: context,
                                    builder: (_) => PaymentDialog(
                                      orderId: doc.id,
                                      orderNumber: orderNumber,
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.payments),
                                label: const Text('Collect'),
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
        },
      ),
    );
  }

  Widget _amountRow(
    String title,
    double amount, {
    bool bold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: TextStyle(
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          Text(
            money(amount),
            style: TextStyle(
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------
// NEW ORDER AND EDIT ORDER SCREEN
// ------------------------------------------------------------

class NewOrderScreen extends StatefulWidget {
  final String? editOrderId;
  final Map<String, dynamic>? initialData;

  const NewOrderScreen({
    super.key,
    this.editOrderId,
    this.initialData,
  });

  bool get isEditing => editOrderId != null;

  @override
  State<NewOrderScreen> createState() => _NewOrderScreenState();
}

class _NewOrderScreenState extends State<NewOrderScreen> {
  String? selectedRetailerId;
  Map<String, int> quantities = {};
  bool saving = false;

  @override
  void initState() {
    super.initState();

    if (widget.isEditing) {
      final data = widget.initialData ?? {};

      selectedRetailerId = data['retailerId']?.toString();

      final oldItems = data['items'];

      if (oldItems is List) {
        for (final item in oldItems) {
          if (item is Map && item['productId'] != null) {
            final productId = item['productId'].toString();
            final quantity = toAmount(item['quantity']).toInt();

            if (quantity > 0) {
              quantities[productId] = quantity;
            }
          }
        }
      }
    }
  }

  double productPrice(Map<String, dynamic> product) {
    return toAmount(
      product['distributorPrice'] ??
          product['wholesalePrice'] ??
          0,
    );
  }

  Future<void> saveOrder(
    Map<String, dynamic> retailer,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> products,
  ) async {
    if (selectedRetailerId == null) {
      throw Exception('Please select a retailer.');
    }

    final selectedProducts = products.where((product) {
      return (quantities[product.id] ?? 0) > 0;
    }).toList();

    if (selectedProducts.isEmpty) {
      throw Exception('Please select at least one product.');
    }

    final items = <Map<String, dynamic>>[];
    double total = 0;

    for (final product in selectedProducts) {
      final data = product.data();
      final quantity = quantities[product.id] ?? 0;
      final price = productPrice(data);
      final lineTotal = price * quantity;

      total += lineTotal;

      items.add({
        'productId': product.id,
        'productName': data['name']?.toString() ?? 'Product',
        'brandName': data['brandName']?.toString() ?? '',
        'quantity': quantity,
        'unitPrice': price,
        'lineTotal': lineTotal,
      });
    }

    final db = FirebaseFirestore.instance;
    final user = FirebaseAuth.instance.currentUser;

    if (widget.isEditing) {
      final orderRef = db
          .collection('orders')
          .doc(widget.editOrderId);

      final oldData = widget.initialData ?? {};
      final paid = toAmount(oldData['amountPaid']);

      if (total < paid) {
        throw Exception(
          'New order total cannot be less than the amount already paid '
          '(${money(paid)}).',
        );
      }

      final balance = total - paid;

      final paymentStatus = balance <= 0
          ? 'Paid'
          : paid > 0
              ? 'Partially Paid'
              : 'Unpaid';

      await orderRef.update({
        'retailerId': selectedRetailerId,
        'retailerName': retailer['name']?.toString() ?? '',
        'shopName': retailer['shopName']?.toString() ?? '',
        'retailerMobile': retailer['mobile']?.toString() ?? '',
        'retailerAddress': retailer['address']?.toString() ?? '',
        'items': items,
        'totalAmount': total,
        'amountPaid': paid,
        'balanceDue': balance,
        'paymentStatus': paymentStatus,
        'updatedAt': FieldValue.serverTimestamp(),
        'editedByUid': user?.uid ?? '',
      });
    } else {
      final orderRef = db.collection('orders').doc();

      final orderNumber =
          'UA-${DateTime.now().millisecondsSinceEpoch}';

      await orderRef.set({
        'orderNumber': orderNumber,
        'retailerId': selectedRetailerId,
        'retailerName': retailer['name']?.toString() ?? '',
        'shopName': retailer['shopName']?.toString() ?? '',
        'retailerMobile': retailer['mobile']?.toString() ?? '',
        'retailerAddress': retailer['address']?.toString() ?? '',
        'items': items,
        'totalAmount': total,
        'amountPaid': 0.0,
        'balanceDue': total,
        'paymentStatus': 'Unpaid',
        'status': 'Pending',
        'createdByUid': user?.uid ?? '',
        'createdByName': 'Admin',
        'createdByRole': 'admin',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.isEditing ? 'Edit Order' : 'Create New Order',
        ),
        backgroundColor: const Color(0xFF1565C0),
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('retailers')
            .snapshots(),
        builder: (context, retailerSnapshot) {
          if (retailerSnapshot.connectionState ==
              ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (retailerSnapshot.hasError) {
            return Center(
              child: Text('Retailer Error: ${retailerSnapshot.error}'),
            );
          }

          final retailers = retailerSnapshot.data?.docs ?? [];

          if (retailers.isEmpty) {
            return const Center(
              child: Text('No retailers found. Add a retailer first.'),
            );
          }

          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('products')
                .snapshots(),
            builder: (context, productSnapshot) {
              if (productSnapshot.connectionState ==
                  ConnectionState.waiting) {
                return const Center(
                  child: CircularProgressIndicator(),
                );
              }

              if (productSnapshot.hasError) {
                return Center(
                  child: Text('Product Error: ${productSnapshot.error}'),
                );
              }

              final products = productSnapshot.data?.docs ?? [];

              if (products.isEmpty) {
                return const Center(
                  child: Text('No products found. Add products first.'),
                );
              }

              final selectedRetailer = retailers
                  .where((r) => r.id == selectedRetailerId)
                  .toList();

              final retailerData = selectedRetailer.isNotEmpty
                  ? selectedRetailer.first.data()
                  : <String, dynamic>{};

              double total = 0;

              for (final product in products) {
                final quantity = quantities[product.id] ?? 0;
                total += productPrice(product.data()) * quantity;
              }

              return Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(14),
                      children: [
                        const Text(
                          'Select Retailer',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        const SizedBox(height: 8),

                        DropdownButtonFormField<String>(
                          value: retailers.any(
                            (r) => r.id == selectedRetailerId,
                          )
                              ? selectedRetailerId
                              : null,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            hintText: 'Choose Retailer',
                          ),
                          items: retailers.map((retailer) {
                            final data = retailer.data();
                            final shopName =
                                data['shopName']?.toString() ?? '';
                            final name =
                                data['name']?.toString() ?? '';

                            final label = shopName.isNotEmpty
                                ? shopName
                                : name;

                            return DropdownMenuItem<String>(
                              value: retailer.id,
                              child: Text(
                                label.isNotEmpty ? label : retailer.id,
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                          onChanged: (value) {
                            setState(() {
                              selectedRetailerId = value;
                            });
                          },
                        ),

                        if (selectedRetailerId != null) ...[
                          const SizedBox(height: 8),
                          Text('Name: ${retailerData['name'] ?? ''}'),
                          Text('Mobile: ${retailerData['mobile'] ?? ''}'),
                          Text('Address: ${retailerData['address'] ?? ''}'),
                        ],

                        const SizedBox(height: 22),

                        const Text(
                          'Select Products',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        const SizedBox(height: 8),

                        ...products.map((product) {
                          final data = product.data();
                          final quantity =
                              quantities[product.id] ?? 0;
                          final price = productPrice(data);

                          return Card(
                            margin: const EdgeInsets.only(bottom: 9),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          data['name']?.toString() ??
                                              'Product',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15,
                                          ),
                                        ),
                                        Text(
                                          data['brandName']?.toString() ??
                                              '',
                                        ),
                                        Text(
                                          'Distributor Price: ${money(price)}',
                                        ),
                                        Text(
                                          'MRP: ${money(data['mrp'])}',
                                        ),
                                      ],
                                    ),
                                  ),

                                  IconButton(
                                    onPressed: quantity > 0
                                        ? () {
                                            setState(() {
                                              quantities[product.id] =
                                                  quantity - 1;
                                            });
                                          }
                                        : null,
                                    icon: const Icon(
                                      Icons.remove_circle_outline,
                                    ),
                                  ),

                                  Text(
                                    '$quantity',
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),

                                  IconButton(
                                    onPressed: () {
                                      setState(() {
                                        quantities[product.id] =
                                            quantity + 1;
                                      });
                                    },
                                    icon: const Icon(
                                      Icons.add_circle,
                                      color: Colors.green,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),

                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.08),
                          blurRadius: 5,
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment:
                              MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Order Total',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              money(total),
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: Colors.green,
                              ),
                            ),
                          ],
                        ),

                        if (widget.isEditing) ...[
                          const SizedBox(height: 5),
                          Text(
                            'Already Paid: ${money(widget.initialData?['amountPaid'])}',
                          ),
                        ],

                        const SizedBox(height: 10),

                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: saving
                                ? null
                                : () async {
                                    if (selectedRetailerId == null) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Please select a retailer.',
                                          ),
                                        ),
                                      );
                                      return;
                                    }

                                    if (!quantities.values
                                        .any((q) => q > 0)) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Please select products.',
                                          ),
                                        ),
                                      );
                                      return;
                                    }

                                    setState(() {
                                      saving = true;
                                    });

                                    try {
                                      await saveOrder(
                                        retailerData,
                                        products,
                                      );

                                      if (!mounted) return;

                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            widget.isEditing
                                                ? 'Order updated successfully.'
                                                : 'Order created successfully.',
                                          ),
                                          backgroundColor: Colors.green,
                                        ),
                                      );

                                      Navigator.pop(context);
                                    } catch (e) {
                                      if (mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text('Error: $e'),
                                          ),
                                        );
                                      }
                                    } finally {
                                      if (mounted) {
                                        setState(() {
                                          saving = false;
                                        });
                                      }
                                    }
                                  },
                            icon: saving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Icon(
                                    widget.isEditing
                                        ? Icons.edit
                                        : Icons.save,
                                  ),
                            label: Text(
                              saving
                                  ? 'Saving...'
                                  : widget.isEditing
                                      ? 'Update Order'
                                      : 'Save Order',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------
// PAYMENT COLLECTION
// ------------------------------------------------------------

class PaymentDialog extends StatefulWidget {
  final String orderId;
  final String orderNumber;

  const PaymentDialog({
    super.key,
    required this.orderId,
    required this.orderNumber,
  });

  @override
  State<PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<PaymentDialog> {
  final amountController = TextEditingController();
  String paymentMode = 'Cash';
  bool saving = false;

  @override
  void dispose() {
    amountController.dispose();
    super.dispose();
  }

  Future<void> collectPayment() async {
    final received = double.tryParse(
      amountController.text.trim(),
    );

    if (received == null || received <= 0) {
      throw Exception('Enter a valid payment amount.');
    }

    final orderRef = FirebaseFirestore.instance
        .collection('orders')
        .doc(widget.orderId);

    final paymentRef =
        FirebaseFirestore.instance.collection('payments').doc();

    final user = FirebaseAuth.instance.currentUser;

    await FirebaseFirestore.instance.runTransaction(
      (transaction) async {
        final orderSnapshot = await transaction.get(orderRef);

        if (!orderSnapshot.exists) {
          throw Exception('Order not found.');
        }

        final data = orderSnapshot.data()!;
        final total = toAmount(data['totalAmount']);
        final previousPaid = toAmount(data['amountPaid']);
        final currentBalance = toAmount(data['balanceDue']);

        if (received > currentBalance) {
          throw Exception(
            'Payment is greater than the balance due.',
          );
        }

        final newPaid = previousPaid + received;
        final newBalance = total - newPaid;

        final paymentStatus = newBalance <= 0
            ? 'Paid'
            : newPaid > 0
                ? 'Partially Paid'
                : 'Unpaid';

        transaction.set(paymentRef, {
          'transactionId': paymentRef.id,
          'orderId': widget.orderId,
          'orderNumber': widget.orderNumber,
          'retailerId': data['retailerId'] ?? '',
          'retailerName': data['retailerName'] ?? '',
          'shopName': data['shopName'] ?? '',
          'retailerMobile': data['retailerMobile'] ?? '',
          'totalAmount': total,
          'previousAmountPaid': previousPaid,
          'amountReceived': received,
          'balanceAfterPayment': newBalance,
          'paymentMode': paymentMode,
          'collectedByUid': user?.uid ?? '',
          'collectedByName': 'Admin',
          'collectedByRole': 'admin',
          'createdAt': FieldValue.serverTimestamp(),
        });

        transaction.update(orderRef, {
          'amountPaid': newPaid,
          'balanceDue': newBalance,
          'paymentStatus': paymentStatus,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Collect Payment'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Order: ${widget.orderNumber}'),
            const SizedBox(height: 12),
            TextField(
              controller: amountController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Amount Received',
                prefixText: '₹ ',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: paymentMode,
              decoration: const InputDecoration(
                labelText: 'Payment Mode',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'Cash',
                  child: Text('Cash'),
                ),
                DropdownMenuItem(
                  value: 'UPI',
                  child: Text('UPI'),
                ),
                DropdownMenuItem(
                  value: 'Bank Transfer',
                  child: Text('Bank Transfer'),
                ),
                DropdownMenuItem(
                  value: 'Other',
                  child: Text('Other'),
                ),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() {
                    paymentMode = value;
                  });
                }
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving
              ? null
              : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: saving
              ? null
              : () async {
                  setState(() {
                    saving = true;
                  });

                  try {
                    await collectPayment();

                    if (!mounted) return;

                    Navigator.pop(context);

                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Payment saved successfully.'),
                        backgroundColor: Colors.green,
                      ),
                    );
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Payment Error: $e'),
                        ),
                      );
                    }
                  } finally {
                    if (mounted) {
                      setState(() {
                        saving = false;
                      });
                    }
                  }
                },
          child: Text(saving ? 'Saving...' : 'Save Payment'),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------
// PAYMENT HISTORY
// ------------------------------------------------------------

class PaymentHistoryDialog extends StatelessWidget {
  final String orderId;
  final String orderNumber;

  const PaymentHistoryDialog({
    super.key,
    required this.orderId,
    required this.orderNumber,
  });

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Payment History - $orderNumber'),
      content: SizedBox(
        width: double.maxFinite,
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('payments')
              .where('orderId', isEqualTo: orderId)
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.connectionState ==
                ConnectionState.waiting) {
              return const SizedBox(
                height: 100,
                child: Center(
                  child: CircularProgressIndicator(),
                ),
              );
            }

            if (snapshot.hasError) {
              return Text('Error: ${snapshot.error}');
            }

            final payments = snapshot.data?.docs ?? [];

            if (payments.isEmpty) {
              return const SizedBox(
                height: 80,
                child: Center(
                  child: Text('No payments recorded yet.'),
                ),
              );
            }

            payments.sort((a, b) {
              final aTime = a.data()['createdAt'];
              final bTime = b.data()['createdAt'];

              final aDate = aTime is Timestamp
                  ? aTime.toDate()
                  : DateTime.fromMillisecondsSinceEpoch(0);

              final bDate = bTime is Timestamp
                  ? bTime.toDate()
                  : DateTime.fromMillisecondsSinceEpoch(0);

              return bDate.compareTo(aDate);
            });

            return ListView.separated(
              shrinkWrap: true,
              itemCount: payments.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 16),
              itemBuilder: (context, index) {
                final data = payments[index].data();
                final dateValue = data['createdAt'];

                String dateText = 'Date pending';

                if (dateValue is Timestamp) {
                  final date = dateValue.toDate();
                  dateText =
                      '${date.day}/${date.month}/${date.year} '
                      '${date.hour}:${date.minute.toString().padLeft(2, '0')}';
                }

                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(
                    child: Icon(Icons.payments),
                  ),
                  title: Text(
                    money(data['amountReceived']),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(
                    '${data['paymentMode'] ?? 'Payment'}\n'
                    '$dateText\n'
                    'Balance: ${money(data['balanceAfterPayment'])}',
                  ),
                  isThreeLine: true,
                );
              },
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
