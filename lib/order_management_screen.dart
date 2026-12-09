
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'invoice_screen.dart';

final FirebaseFirestore db = FirebaseFirestore.instance;

double toAmount(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0.0;
}

String money(dynamic value) {
  return '₹${toAmount(value).toStringAsFixed(2)}';
}

String textValue(dynamic value, [String fallback = '']) {
  if (value == null) return fallback;
  return value.toString();
}

class OrderManagementScreen extends StatelessWidget {
  const OrderManagementScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Order Management'),
        backgroundColor: Colors.blue.shade800,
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
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: db.collection('orders').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data!.docs.toList();

          docs.sort((a, b) {
            final aData = a.data() as Map<String, dynamic>;
            final bData = b.data() as Map<String, dynamic>;

            final aTime = aData['createdAt'];
            final bTime = bData['createdAt'];

            final aDate = aTime is Timestamp
                ? aTime.toDate()
                : DateTime.fromMillisecondsSinceEpoch(0);

            final bDate = bTime is Timestamp
                ? bTime.toDate()
                : DateTime.fromMillisecondsSinceEpoch(0);

            return bDate.compareTo(aDate);
          });

          if (docs.isEmpty) {
            return const Center(
              child: Text(
                'No Orders Found',
                style: TextStyle(fontSize: 18),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final doc = docs[index];
              final data = doc.data() as Map<String, dynamic>;

              final orderNumber =
                  textValue(data['orderNumber'], 'Order');
              final retailerName =
                  textValue(data['retailerName'], 'Retailer');
              final shopName = textValue(data['shopName']);
              final mobile = textValue(data['retailerMobile']);
              final total = toAmount(data['totalAmount']);
              final paid = toAmount(data['amountPaid']);
              final balance = toAmount(data['balanceDue']);
              final status = textValue(data['status'], 'Pending');
              final paymentStatus =
                  textValue(data['paymentStatus'], 'Unpaid');
              final assignedStaffName =
                  textValue(data['assignedStaffName'], 'Not Assigned');

              final deliveryStatus =
                  textValue(data['deliveryStatus'], '');

              final isDelivered =
                  deliveryStatus.toLowerCase() == 'delivered' ||
                  status.toLowerCase() == 'delivered';

              final isAssigned =
                  deliveryStatus.toLowerCase() == 'assigned';

              final items = data['items'] is List
                  ? data['items'] as List
                  : [];

              return Card(
                elevation: 3,
                margin: const EdgeInsets.only(bottom: 14),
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
                          PopupMenuButton<String>(
                            onSelected: (value) async {
                              if (value == 'edit') {
                                showDialog(
                                  context: context,
                                  builder: (_) => EditOrderDialog(
                                    orderId: doc.id,
                                    orderData: data,
                                  ),
                                );
                              }

                              if (value == 'delete') {
                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (dialogContext) {
                                    return AlertDialog(
                                      title: const Text('Delete Order?'),
                                      content: const Text(
                                        'Are you sure you want to delete this order?',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(dialogContext, false),
                                          child: const Text('Cancel'),
                                        ),
                                        ElevatedButton(
                                          onPressed: () =>
                                              Navigator.pop(dialogContext, true),
                                          child: const Text('Delete'),
                                        ),
                                      ],
                                    );
                                  },
                                );

                                if (confirm == true) {
                                  await db
                                      .collection('orders')
                                      .doc(doc.id)
                                      .delete();

                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Order deleted'),
                                      ),
                                    );
                                  }
                                }
                              }

                              if (value == 'status') {
                                String selectedStatus = status;

                                final newStatus = await showDialog<String>(
                                  context: context,
                                  builder: (dialogContext) {
                                    return AlertDialog(
                                      title: const Text('Update Order Status'),
                                      content: StatefulBuilder(
                                        builder: (context, setState) {
                                          return DropdownButtonFormField<String>(
                                            value: [
                                              'Pending',
                                              'Confirmed',
                                              'Delivered',
                                              'Cancelled',
                                            ].contains(selectedStatus)
                                                ? selectedStatus
                                                : 'Pending',
                                            items: const [
                                              'Pending',
                                              'Confirmed',
                                              'Delivered',
                                              'Cancelled',
                                            ].map((s) {
                                              return DropdownMenuItem(
                                                value: s,
                                                child: Text(s),
                                              );
                                            }).toList(),
                                            onChanged: (value) {
                                              if (value != null) {
                                                setState(() {
                                                  selectedStatus = value;
                                                });
                                              }
                                            },
                                          );
                                        },
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(dialogContext),
                                          child: const Text('Cancel'),
                                        ),
                                        ElevatedButton(
                                          onPressed: () =>
                                              Navigator.pop(
                                            dialogContext,
                                            selectedStatus,
                                          ),
                                          child: const Text('Save'),
                                        ),
                                      ],
                                    );
                                  },
                                );

                                if (newStatus != null) {
                                  await db
                                      .collection('orders')
                                      .doc(doc.id)
                                      .update({
                                    'status': newStatus,
                                    'updatedAt': FieldValue.serverTimestamp(),
                                  });
                                }
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'edit',
                                child: Text('Edit Order'),
                              ),
                              PopupMenuItem(
                                value: 'status',
                                child: Text('Update Status'),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Delete Order'),
                              ),
                            ],
                          ),
                        ],
                      ),

                      const Divider(),

                      Text(
                        retailerName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (shopName.isNotEmpty) Text('Shop: $shopName'),
                      if (mobile.isNotEmpty) Text('Mobile: $mobile'),

                      const SizedBox(height: 8),

                      Text('Order Status: $status'),
                      Text('Payment Status: $paymentStatus'),

                      const SizedBox(height: 10),

                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Delivery Boy: $assignedStaffName',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.blue,
                          ),
                        ),
                      ),

                      const SizedBox(height: 8),

                      if (isDelivered)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.green.shade100,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: Colors.green.shade600,
                            ),
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.check_circle,
                                color: Colors.green,
                              ),
                              SizedBox(width: 8),
                              Text(
                                'DELIVERED SUCCESSFULLY',
                                style: TextStyle(
                                  color: Colors.green,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: () {
                              showDialog(
                                context: context,
                                builder: (_) => AssignDeliveryBoyDialog(
                                  orderId: doc.id,
                                  orderData: data,
                                ),
                              );
                            },
                            icon: const Icon(Icons.delivery_dining),
                            label: Text(
                              isAssigned
                                  ? 'Change Delivery Boy'
                                  : 'Assign Delivery Boy',
                            ),
                          ),
                        ),

                      const SizedBox(height: 10),

                      const Text(
                        'Products',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),

                      ...items.map((item) {
                        final product =
                            Map<String, dynamic>.from(item as Map);

                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  textValue(product['productName'], 'Product'),
                                ),
                              ),
                              Text(
                                '${product['quantity'] ?? 0} x ${money(product['unitPrice'])}',
                              ),
                              const SizedBox(width: 8),
                              Text(
                                money(product['lineTotal']),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),

                      const Divider(),

                      _amountRow('Total Amount', total),
                      _amountRow('Amount Paid', paid),
                      _amountRow('Balance Due', balance),

                      const SizedBox(height: 12),

                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => InvoiceScreen(
                                  orderId: doc.id,
                                  orderData: data,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.receipt_long),
                          label: const Text('View Invoice / Print'),
                        ),
                      ),

                      const SizedBox(height: 8),

                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                showDialog(
                                  context: context,
                                  builder: (_) => PaymentHistoryDialog(
                                    orderId: doc.id,
                                  ),
                                );
                              },
                              icon: const Icon(Icons.history),
                              label: const Text('Payment History'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: balance <= 0
                                  ? null
                                  : () {
                                      showDialog(
                                        context: context,
                                        builder: (_) => PaymentDialog(
                                          orderId: doc.id,
                                          orderData: data,
                                        ),
                                      );
                                    },
                              icon: const Icon(Icons.currency_rupee),
                              label: const Text('Collect Payment'),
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

  static Widget _amountRow(String label, double amount) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(
            money(amount),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------
// ASSIGN DELIVERY BOY DIALOG
// ------------------------------------------------------------

class AssignDeliveryBoyDialog extends StatefulWidget {
  final String orderId;
  final Map<String, dynamic> orderData;

  const AssignDeliveryBoyDialog({
    super.key,
    required this.orderId,
    required this.orderData,
  });

  @override
  State<AssignDeliveryBoyDialog> createState() =>
      _AssignDeliveryBoyDialogState();
}

class _AssignDeliveryBoyDialogState
    extends State<AssignDeliveryBoyDialog> {
  String? selectedStaffId;
  bool saving = false;

  Future<void> assignStaff(
    String staffId,
    String staffName,
  ) async {
    setState(() => saving = true);

    try {
      final orderRef = db.collection('orders').doc(widget.orderId);
      final latestOrder = await orderRef.get();

      if (!latestOrder.exists) {
        throw Exception('Order not found');
      }

      final latestData = latestOrder.data()!;

      if (textValue(latestData['deliveryStatus']).toLowerCase() ==
              'delivered' ||
          textValue(latestData['status']).toLowerCase() == 'delivered') {
        throw Exception('Delivered order cannot be reassigned');
      }

      await orderRef.update({
        'assignedStaffId': staffId,
        'assignedStaffName': staffName,
        'assignedAt': FieldValue.serverTimestamp(),
        'deliveryStatus': 'Assigned',
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      Navigator.pop(context);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$staffName assigned successfully'),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Assignment failed: $e')),
      );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Assign Delivery Boy'),
      content: SizedBox(
        width: double.maxFinite,
        child: StreamBuilder<QuerySnapshot>(
          stream: db
              .collection('users')
              .where('role', isEqualTo: 'delivery_boy')
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Text('Error: ${snapshot.error}');
            }

            if (!snapshot.hasData) {
              return const Center(
                child: CircularProgressIndicator(),
              );
            }

            final staff = snapshot.data!.docs.where((doc) {
              final data = doc.data() as Map<String, dynamic>;
              return data['active'] == true;
            }).toList();

            if (staff.isEmpty) {
              return const Text('No active Delivery Boy found');
            }

            return DropdownButtonFormField<String>(
              value: selectedStaffId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Select Delivery Boy',
                border: OutlineInputBorder(),
              ),
              items: staff.map((doc) {
                final data = doc.data() as Map<String, dynamic>;

                return DropdownMenuItem<String>(
                  value: doc.id,
                  child: Text(
                    '${textValue(data['name'], 'Delivery Boy')}'
                    ' - ${textValue(data['phone'])}',
                  ),
                );
              }).toList(),
              onChanged: saving
                  ? null
                  : (value) {
                      setState(() {
                        selectedStaffId = value;
                      });
                    },
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: saving || selectedStaffId == null
              ? null
              : () async {
                  final selectedDoc = await db
                      .collection('users')
                      .doc(selectedStaffId!)
                      .get();

                  if (!mounted) return;

                  if (!selectedDoc.exists) return;

                  final data = selectedDoc.data()!;

                  if (data['active'] != true ||
                      data['role'] != 'delivery_boy') {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('This Delivery Boy is not active'),
                      ),
                    );
                    return;
                  }

                  await assignStaff(
                    selectedDoc.id,
                    textValue(data['name'], 'Delivery Boy'),
                  );
                },
          child: Text(saving ? 'Assigning...' : 'Assign Order'),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------
// NEW ORDER SCREEN
// ------------------------------------------------------------

class NewOrderScreen extends StatefulWidget {
  const NewOrderScreen({super.key});

  @override
  State<NewOrderScreen> createState() => _NewOrderScreenState();
}

class _NewOrderScreenState extends State<NewOrderScreen> {
  String? selectedRetailerId;
  Map<String, dynamic>? selectedRetailer;

  final Map<String, int> quantities = {};
  bool saving = false;

  double get totalAmount {
    double total = 0;

    quantities.forEach((productId, quantity) {
      final product = _products[productId];
      if (product != null) {
        total += _productPrice(product) * quantity;
      }
    });

    return total;
  }

  final Map<String, Map<String, dynamic>> _products = {};

  double _productPrice(Map<String, dynamic> product) {
    return toAmount(
      product['wholesalePrice'] ??
          product['wholesale_price'] ??
          product['sellingPrice'] ??
          product['price'] ??
          product['mrp'],
    );
  }

  String _productName(Map<String, dynamic> product) {
    return textValue(
      product['productName'] ?? product['name'] ?? product['title'],
      'Product',
    );
  }

  Future<void> saveOrder() async {
    if (selectedRetailerId == null || selectedRetailer == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a retailer')),
      );
      return;
    }

    final selectedItems = <Map<String, dynamic>>[];

    for (final entry in quantities.entries) {
      if (entry.value <= 0) continue;

      final product = _products[entry.key];
      if (product == null) continue;

      final price = _productPrice(product);
      final quantity = entry.value;

      selectedItems.add({
        'productId': entry.key,
        'productName': _productName(product),
        'brandName': textValue(product['brandName'] ?? product['brand']),
        'quantity': quantity,
        'unitPrice': price,
        'lineTotal': price * quantity,
      });
    }

    if (selectedItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add at least one product')),
      );
      return;
    }

    setState(() => saving = true);

    try {
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final orderNumber = 'UA-$timestamp';
      final invoiceNumber = 'UA-INV-$timestamp';
      final user = FirebaseAuth.instance.currentUser;

      final retailer = selectedRetailer!;

      final orderRef = db.collection('orders').doc();

      await orderRef.set({
        'orderNumber': orderNumber,
        'invoiceNumber': invoiceNumber,
        'retailerId': selectedRetailerId,
        'retailerName': textValue(
          retailer['name'] ?? retailer['retailerName'],
          'Retailer',
        ),
        'shopName': textValue(
          retailer['shopName'] ?? retailer['businessName'],
        ),
        'retailerMobile': textValue(
          retailer['mobile'] ?? retailer['phone'] ?? retailer['mobileNumber'],
        ),
        'retailerAddress': textValue(retailer['address']),
        'items': selectedItems,
        'totalAmount': totalAmount,
        'amountPaid': 0,
        'balanceDue': totalAmount,
        'paymentStatus': 'Unpaid',
        'status': 'Pending',
        'createdBy': user?.uid ?? '',
        'createdByName': user?.phoneNumber ?? 'Admin',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Order created successfully')),
      );

      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving order: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Create New Order'),
        backgroundColor: Colors.blue.shade800,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: db.collection('products').snapshots(),
        builder: (context, productSnapshot) {
          if (productSnapshot.hasError) {
            return Center(
              child: Text('Products error: ${productSnapshot.error}'),
            );
          }

          if (!productSnapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          _products.clear();

          for (final doc in productSnapshot.data!.docs) {
            final product = doc.data() as Map<String, dynamic>;
            _products[doc.id] = product;
          }

          return StreamBuilder<QuerySnapshot>(
            stream: db.collection('retailers').snapshots(),
            builder: (context, retailerSnapshot) {
              if (retailerSnapshot.hasError) {
                return Center(
                  child: Text('Retailers error: ${retailerSnapshot.error}'),
                );
              }

              if (!retailerSnapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final retailers = retailerSnapshot.data!.docs;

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
                          value: selectedRetailerId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            hintText: 'Choose Retailer',
                          ),
                          items: retailers.map((doc) {
                            final retailer =
                                doc.data() as Map<String, dynamic>;

                            final name = textValue(
                              retailer['shopName'] ??
                                  retailer['name'] ??
                                  retailer['retailerName'],
                              'Retailer',
                            );

                            return DropdownMenuItem<String>(
                              value: doc.id,
                              child: Text(name),
                            );
                          }).toList(),
                          onChanged: (value) {
                            setState(() {
                              selectedRetailerId = value;
                              selectedRetailer = value == null
                                  ? null
                                  : retailers
                                      .firstWhere((doc) => doc.id == value)
                                      .data() as Map<String, dynamic>;
                            });
                          },
                        ),
                        const SizedBox(height: 22),
                        const Text(
                          'Select Products and Quantity',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (_products.isEmpty)
                          const Padding(
                            padding: EdgeInsets.all(20),
                            child: Text('No products available'),
                          ),
                        ..._products.entries.map((entry) {
                          final id = entry.key;
                          final product = entry.value;
                          final quantity = quantities[id] ?? 0;
                          final price = _productPrice(product);

                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _productName(product),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          textValue(
                                            product['brandName'] ??
                                                product['brand'],
                                          ),
                                        ),
                                        Text('Price: ${money(price)}'),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: quantity <= 0
                                        ? null
                                        : () {
                                            setState(() {
                                              quantities[id] = quantity - 1;
                                            });
                                          },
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
                                        quantities[id] = quantity + 1;
                                      });
                                    },
                                    icon: const Icon(
                                      Icons.add_circle_outline,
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
                      color: Colors.grey.shade100,
                      border: Border(
                        top: BorderSide(color: Colors.grey.shade300),
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Order Total',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              money(totalAmount),
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: saving ? null : saveOrder,
                            icon: const Icon(Icons.save),
                            label: Text(
                              saving ? 'Saving...' : 'Save Order',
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
// EDIT ORDER DIALOG
// ------------------------------------------------------------

class EditOrderDialog extends StatefulWidget {
  final String orderId;
  final Map<String, dynamic> orderData;

  const EditOrderDialog({
    super.key,
    required this.orderId,
    required this.orderData,
  });

  @override
  State<EditOrderDialog> createState() => _EditOrderDialogState();
}

class _EditOrderDialogState extends State<EditOrderDialog> {
  late List<Map<String, dynamic>> items;
  bool saving = false;

  @override
  void initState() {
    super.initState();

    final rawItems = widget.orderData['items'] as List? ?? [];

    items = rawItems.map((item) {
      return Map<String, dynamic>.from(item as Map);
    }).toList();
  }

  double get total {
    double value = 0;

    for (final item in items) {
      value += toAmount(item['lineTotal']);
    }

    return value;
  }

  Future<void> saveChanges() async {
    setState(() => saving = true);

    try {
      final oldPaid = toAmount(widget.orderData['amountPaid']);
      final balance = total - oldPaid;

      await db.collection('orders').doc(widget.orderId).update({
        'items': items,
        'totalAmount': total,
        'balanceDue': balance < 0 ? 0 : balance,
        'paymentStatus': balance <= 0
            ? 'Paid'
            : oldPaid > 0
                ? 'Partially Paid'
                : 'Unpaid',
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Update failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit Order'),
      content: SizedBox(
        width: double.maxFinite,
        child: ListView(
          shrinkWrap: true,
          children: [
            ...List.generate(items.length, (index) {
              final item = items[index];
              final quantity = toAmount(item['quantity']).toInt();
              final price = toAmount(item['unitPrice']);

              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        textValue(item['productName'], 'Product'),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Row(
                        children: [
                          const Text('Quantity: '),
                          IconButton(
                            onPressed: quantity <= 1
                                ? null
                                : () {
                                    setState(() {
                                      item['quantity'] = quantity - 1;
                                      item['lineTotal'] =
                                          (quantity - 1) * price;
                                    });
                                  },
                            icon: const Icon(Icons.remove),
                          ),
                          Text('$quantity'),
                          IconButton(
                            onPressed: () {
                              setState(() {
                                item['quantity'] = quantity + 1;
                                item['lineTotal'] =
                                    (quantity + 1) * price;
                              });
                            },
                            icon: const Icon(Icons.add),
                          ),
                        ],
                      ),
                      Text('Price: ${money(price)}'),
                      Text('Total: ${money(item['lineTotal'])}'),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 8),
            Text(
              'New Total: ${money(total)}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 17,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: saving ? null : saveChanges,
          child: Text(saving ? 'Saving...' : 'Save Changes'),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------
// PAYMENT COLLECTION DIALOG
// ------------------------------------------------------------

class PaymentDialog extends StatefulWidget {
  final String orderId;
  final Map<String, dynamic> orderData;

  const PaymentDialog({
    super.key,
    required this.orderId,
    required this.orderData,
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
    final amount = toAmount(amountController.text);
    final total = toAmount(widget.orderData['totalAmount']);
    final oldPaid = toAmount(widget.orderData['amountPaid']);
    final balance = total - oldPaid;

    if (amount <= 0 || amount > balance) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid amount within the balance'),
        ),
      );
      return;
    }

    setState(() => saving = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      final orderRef = db.collection('orders').doc(widget.orderId);
      final paymentRef = db.collection('payments').doc();

      await db.runTransaction((transaction) async {
        final orderSnapshot = await transaction.get(orderRef);

        if (!orderSnapshot.exists) {
          throw Exception('Order not found');
        }

        final current = orderSnapshot.data() as Map<String, dynamic>;
        final currentPaid = toAmount(current['amountPaid']);
        final currentTotal = toAmount(current['totalAmount']);
        final newPaid = currentPaid + amount;
        final newBalance = currentTotal - newPaid;

        transaction.set(paymentRef, {
          'orderId': widget.orderId,
          'orderNumber': textValue(current['orderNumber']),
          'retailerName': textValue(current['retailerName']),
          'shopName': textValue(current['shopName']),
          'retailerMobile': textValue(current['retailerMobile']),
          'totalAmount': currentTotal,
          'previousAmountPaid': currentPaid,
          'amountReceived': amount,
          'balanceAfterPayment':
              newBalance < 0 ? 0 : newBalance,
          'paymentMode': paymentMode,
          'collectorId': user?.uid ?? '',
          'collectorName': user?.phoneNumber ?? 'Admin',
          'createdAt': FieldValue.serverTimestamp(),
        });

        transaction.update(orderRef, {
          'amountPaid': newPaid,
          'balanceDue': newBalance < 0 ? 0 : newBalance,
          'paymentStatus': newBalance <= 0
              ? 'Paid'
              : 'Partially Paid',
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });

      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Payment failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = toAmount(widget.orderData['totalAmount']);
    final paid = toAmount(widget.orderData['amountPaid']);
    final balance = total - paid;

    return AlertDialog(
      title: const Text('Collect Payment'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Total: ${money(total)}'),
          Text('Already Paid: ${money(paid)}'),
          Text('Balance: ${money(balance)}'),
          const SizedBox(height: 14),
          TextField(
            controller: amountController,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
            ),
            decoration: const InputDecoration(
              labelText: 'Payment Amount',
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
              DropdownMenuItem(value: 'Cash', child: Text('Cash')),
              DropdownMenuItem(value: 'UPI', child: Text('UPI')),
              DropdownMenuItem(
                value: 'Bank Transfer',
                child: Text('Bank Transfer'),
              ),
              DropdownMenuItem(
                value: 'Cheque',
                child: Text('Cheque'),
              ),
            ],
            onChanged: (value) {
              if (value != null) {
                setState(() => paymentMode = value);
              }
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: saving ? null : collectPayment,
          child: Text(saving ? 'Saving...' : 'Save Payment'),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------
// PAYMENT HISTORY DIALOG
// ------------------------------------------------------------

class PaymentHistoryDialog extends StatelessWidget {
  final String orderId;

  const PaymentHistoryDialog({
    super.key,
    required this.orderId,
  });

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Payment History'),
      content: SizedBox(
        width: double.maxFinite,
        height: 350,
        child: StreamBuilder<QuerySnapshot>(
          stream: db
              .collection('payments')
              .where('orderId', isEqualTo: orderId)
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Text('Error: ${snapshot.error}');
            }

            if (!snapshot.hasData) {
              return const Center(
                child: CircularProgressIndicator(),
              );
            }

            final docs = snapshot.data!.docs.toList();

            docs.sort((a, b) {
              final aData = a.data() as Map<String, dynamic>;
              final bData = b.data() as Map<String, dynamic>;

              final aTime = aData['createdAt'];
              final bTime = bData['createdAt'];

              final aDate = aTime is Timestamp
                  ? aTime.toDate()
                  : DateTime.fromMillisecondsSinceEpoch(0);

              final bDate = bTime is Timestamp
                  ? bTime.toDate()
                  : DateTime.fromMillisecondsSinceEpoch(0);

              return bDate.compareTo(aDate);
            });

            if (docs.isEmpty) {
              return const Center(
                child: Text('No payment records found'),
              );
            }

            return ListView.builder(
              itemCount: docs.length,
              itemBuilder: (context, index) {
                final payment =
                    docs[index].data() as Map<String, dynamic>;

                final date = payment['createdAt'] is Timestamp
                    ? (payment['createdAt'] as Timestamp)
                        .toDate()
                        .toString()
                        .substring(0, 16)
                    : 'Date unavailable';

                return Card(
                  child: ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.currency_rupee),
                    ),
                    title: Text(
                      money(payment['amountReceived']),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    subtitle: Text(
                      'Mode: ${textValue(payment['paymentMode'])}\n'
                      'Date: $date\n'
                      'Balance: ${money(payment['balanceAfterPayment'])}',
                    ),
                    isThreeLine: true,
                  ),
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
