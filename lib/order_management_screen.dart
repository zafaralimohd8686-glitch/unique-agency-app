
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'invoice_screen.dart';

final FirebaseFirestore db = FirebaseFirestore.instance;

double toAmount(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

String money(dynamic value) =>
    '₹${toAmount(value).toStringAsFixed(2)}';

String textValue(dynamic value, [String fallback = '']) =>
    value?.toString() ?? fallback;

String get uid {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) throw Exception('Please login again');
  return user.uid;
}

Future<String> currentRole() async {
  final doc = await db.collection('users').doc(uid).get();
  final data = doc.data() ?? {};
  if (data['active'] != true) {
    throw Exception('Account is inactive');
  }
  return textValue(data['role']);
}

void message(BuildContext context, String value) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(value)),
  );
}

Future<void> perform(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
  } catch (e) {
    message(context, 'Error: $e');
  }
}

bool canEditOrder(Map<String, dynamic> data) {
  return ['Pending', 'Confirmed'].contains(data['status']) &&
      data['finalBillGenerated'] != true &&
      data['deliveryStatus'] != 'Delivered';
}

Future<bool> ask(
  BuildContext context,
  String title,
  String description,
) async {
  return await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(description),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Back'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Confirm'),
            ),
          ],
        ),
      ) ??
      false;
}

class OrderManagementScreen extends StatelessWidget {
  const OrderManagementScreen({super.key});

  Future<void> confirmOrder(String orderId) async {
    final role = await currentRole();

    if (!['admin', 'receptionist'].contains(role)) {
      throw Exception('Permission denied');
    }

    final ref = db.collection('orders').doc(orderId);

    await db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      final data = snap.data()!;

      if (data['status'] != 'Pending' ||
          data['confirmed'] == true ||
          !canEditOrder(data)) {
        throw Exception('Order already processed');
      }

      tx.update(ref, {
        'status': 'Confirmed',
        'confirmed': true,
        'confirmedBy': uid,
        'confirmedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> cancelOrder(String orderId) async {
    final role = await currentRole();

    if (!['admin', 'receptionist'].contains(role)) {
      throw Exception('Permission denied');
    }

    final ref = db.collection('orders').doc(orderId);

    await db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      final data = snap.data()!;

      if (!canEditOrder(data)) {
        throw Exception('Order cannot be cancelled');
      }

      if (toAmount(data['amountPaid']) > 0) {
        throw Exception('Payment already received');
      }

      tx.update(ref, {
        'status': 'Cancelled',
        'cancelledBy': uid,
        'cancelledAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> generateFinalBill(String orderId) async {
    final role = await currentRole();

    if (!['admin', 'receptionist'].contains(role)) {
      throw Exception('Permission denied');
    }

    final orderRef = db.collection('orders').doc(orderId);

    await db.runTransaction((tx) async {
      final orderSnap = await tx.get(orderRef);

      if (!orderSnap.exists) {
        throw Exception('Order not found');
      }

      final data = orderSnap.data()!;

      if (data['finalBillGenerated'] == true) {
        throw Exception('Final bill already generated');
      }

      if (data['status'] != 'Confirmed' ||
          data['confirmed'] != true ||
          data['deliveryStatus'] == 'Delivered') {
        throw Exception('Confirm the order first');
      }

      final rawItems = data['items'];

      if (rawItems is! List || rawItems.isEmpty) {
        throw Exception('Order has no products');
      }

      final quantities = <String, int>{};
      final names = <String, String>{};

      for (final raw in rawItems) {
        final item = Map<String, dynamic>.from(raw as Map);

        final productId = textValue(item['productId']);
        final quantity = item['quantity'];

        if (productId.isEmpty ||
            quantity is! int ||
            quantity <= 0) {
          throw Exception('Invalid product quantity');
        }

        quantities[productId] =
            (quantities[productId] ?? 0) + quantity;

        names[productId] =
            textValue(item['productName'], 'Product');
      }

      final balances = <String, int>{};

      // Read all stock documents before any writes.

      for (final entry in quantities.entries) {
        final stockRef =
            db.collection('stock').doc(entry.key);

        final stockSnap = await tx.get(stockRef);

        final current =
            toAmount(stockSnap.data()?['quantity']).toInt();

        if (current < entry.value) {
          throw Exception(
            'Insufficient stock: ${names[entry.key]}. '
            'Available: $current',
          );
        }

        balances[entry.key] = current - entry.value;
      }

      // Deduct stock only once.

      for (final entry in quantities.entries) {
        final stockRef =
            db.collection('stock').doc(entry.key);

        final historyRef =
            db.collection('stock_history').doc();

        tx.set(stockRef, {
          'productId': entry.key,
          'productName': names[entry.key],
          'quantity': balances[entry.key],
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        tx.set(historyRef, {
          'productId': entry.key,
          'productName': names[entry.key],
          'type': 'OUT',
          'quantity': entry.value,
          'balance': balances[entry.key],
          'orderId': orderId,
          'reason': 'Final Billing',
          'createdBy': uid,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      tx.update(orderRef, {
        'finalBillGenerated': true,
        'stockDeducted': true,
        'finalBillBy': uid,
        'finalBillAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: currentRole(),
      builder: (context, roleSnapshot) {
        if (roleSnapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Text('${roleSnapshot.error}'),
            ),
          );
        }

        if (!roleSnapshot.hasData) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(),
            ),
          );
        }

        final role = roleSnapshot.data!;

        final manager =
            role == 'admin' || role == 'receptionist';

        if (!manager) {
          return const Scaffold(
            body: Center(child: Text('Access denied')),
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('Order Management'),
            backgroundColor: Colors.blue.shade800,
            foregroundColor: Colors.white,
          ),
          floatingActionButton:
              FloatingActionButton.extended(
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
                return Center(
                  child: Text('Error: ${snapshot.error}'),
                );
              }

              if (!snapshot.hasData) {
                return const Center(
                  child: CircularProgressIndicator(),
                );
              }

              final docs = snapshot.data!.docs.toList();

              docs.sort((a, b) {
                final ad =
                    a.data() as Map<String, dynamic>;
                final bd =
                    b.data() as Map<String, dynamic>;

                final at = ad['createdAt'];
                final bt = bd['createdAt'];

                return (bt is Timestamp
                        ? bt.millisecondsSinceEpoch
                        : 0)
                    .compareTo(
                  at is Timestamp
                      ? at.millisecondsSinceEpoch
                      : 0,
                );
              });

              if (docs.isEmpty) {
                return const Center(
                  child: Text('No Orders Found'),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(
                  12, 12, 12, 90,
                ),
                itemCount: docs.length,
                itemBuilder: (context, index) {
                  final doc = docs[index];

                  final data =
                      doc.data() as Map<String, dynamic>;

                  final status =
                      textValue(data['status'], 'Pending');

                  final billed =
                      data['finalBillGenerated'] == true;

                  final cancelled = status == 'Cancelled';

                  final delivered =
                      data['deliveryStatus'] == 'Delivered' ||
                      status == 'Delivered';

                  final editable = canEditOrder(data);

                  final items = data['items'] is List
                      ? data['items'] as List
                      : [];

                  return Card(
                    elevation: 3,
                    margin: const EdgeInsets.only(
                      bottom: 14,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          Text(
                            textValue(
                              data['orderNumber'],
                              'Order',
                            ),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Divider(),
                          Text(
                            textValue(data['retailerName']),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          Text(
                            'Shop: ${textValue(data['shopName'])}',
                          ),
                          Text(
                            'Mobile: ${textValue(data['retailerMobile'])}',
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Order Status: $status',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: cancelled
                                  ? Colors.red
                                  : status == 'Confirmed'
                                      ? Colors.green
                                      : Colors.orange,
                            ),
                          ),
                          Text(
                            'Billing: ${billed ? "Completed" : "Pending"}',
                          ),
                          Text(
                            'Payment: ${textValue(data['paymentStatus'], 'Unpaid')}',
                          ),
                          const SizedBox(height: 8),

                          if (editable)
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (status == 'Pending')
                                  ElevatedButton.icon(
                                    style:
                                        ElevatedButton.styleFrom(
                                      backgroundColor:
                                          Colors.green,
                                      foregroundColor:
                                          Colors.white,
                                    ),
                                    onPressed: () async {
                                      if (!await ask(
                                        context,
                                        'Confirm Order',
                                        'Accept this order?',
                                      )) return;

                                      await perform(
                                        context,
                                        () async {
                                          await confirmOrder(
                                            doc.id,
                                          );
                                          message(
                                            context,
                                            'Order confirmed',
                                          );
                                        },
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.check_circle,
                                    ),
                                    label: const Text(
                                      'Accept / Confirm',
                                    ),
                                  ),
                                OutlinedButton.icon(
                                  onPressed: () {
                                    showDialog(
                                      context: context,
                                      builder: (_) =>
                                          EditOrderDialog(
                                        orderId: doc.id,
                                        orderData: data,
                                      ),
                                    );
                                  },
                                  icon: const Icon(Icons.edit),
                                  label: const Text('Edit'),
                                ),
                                OutlinedButton.icon(
                                  style:
                                      OutlinedButton.styleFrom(
                                    foregroundColor: Colors.red,
                                  ),
                                  onPressed: () async {
                                    if (!await ask(
                                      context,
                                      'Cancel Order',
                                      'Cancel this order?',
                                    )) return;

                                    await perform(
                                      context,
                                      () async {
                                        await cancelOrder(
                                          doc.id,
                                        );
                                        message(
                                          context,
                                          'Order cancelled',
                                        );
                                      },
                                    );
                                  },
                                  icon: const Icon(Icons.cancel),
                                  label: const Text('Cancel'),
                                ),
                              ],
                            ),

                          const Divider(),

                          ...items.whereType<Map>().map(
                            (item) => Padding(
                              padding:
                                  const EdgeInsets.symmetric(
                                vertical: 4,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      textValue(
                                        item['productName'],
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${item['quantity']} × '
                                    '${money(item['unitPrice'])}',
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    money(item['lineTotal']),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          const Divider(),

                          amountRow(
                            'Total Amount',
                            data['totalAmount'],
                          ),
                          amountRow(
                            'Approved Payment',
                            data['amountPaid'],
                          ),
                          amountRow(
                            'Balance Due',
                            data['balanceDue'],
                          ),

                          if (!cancelled &&
                              status == 'Confirmed' &&
                              !billed &&
                              !delivered)
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: () async {
                                  if (!await ask(
                                    context,
                                    'Generate Final Bill',
                                    'Stock will be deducted. '
                                    'Order editing will be locked.',
                                  )) return;

                                  await perform(
                                    context,
                                    () async {
                                      await generateFinalBill(
                                        doc.id,
                                      );

                                      message(
                                        context,
                                        'Final bill generated',
                                      );
                                    },
                                  );
                                },
                                icon: const Icon(
                                  Icons.receipt_long,
                                ),
                                label: const Text(
                                  'Generate Final Bill',
                                ),
                              ),
                            ),

                          if (billed && !cancelled) ...[
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          InvoiceScreen(
                                        orderId: doc.id,
                                        orderData: data,
                                      ),
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.print),
                                label: const Text(
                                  'View Invoice / Print',
                                ),
                              ),
                            ),

                            Text(
                              'Delivery Boy: '
                              '${textValue(data['assignedStaffName'], 'Not Assigned')}',
                            ),

                            if (!delivered)
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    showDialog(
                                      context: context,
                                      builder: (_) =>
                                          AssignDeliveryBoyDialog(
                                        orderId: doc.id,
                                        orderData: data,
                                      ),
                                    );
                                  },
                                  icon: const Icon(
                                    Icons.delivery_dining,
                                  ),
                                  label: const Text(
                                    'Assign / Change Delivery Boy',
                                  ),
                                ),
                              ),

                            if (delivered)
                              const Text(
                                'DELIVERED SUCCESSFULLY',
                                style: TextStyle(
                                  color: Colors.green,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),

                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed:
                                    toAmount(data['balanceDue']) <= 0
                                        ? null
                                        : () {
                                            showDialog(
                                              context: context,
                                              builder: (_) =>
                                                  PaymentDialog(
                                                orderId: doc.id,
                                                orderData: data,
                                              ),
                                            );
                                          },
                                icon: const Icon(
                                  Icons.currency_rupee,
                                ),
                                label: const Text(
                                  'Receive Payment',
                                ),
                              ),
                            ),
                          ],

                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: () {
                                showDialog(
                                  context: context,
                                  builder: (_) =>
                                      PaymentHistoryDialog(
                                    orderId: doc.id,
                                  ),
                                );
                              },
                              icon: const Icon(Icons.history),
                              label: Text(
                                role == 'admin'
                                    ? 'Payment History / Approval'
                                    : 'Payment History',
                              ),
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
        );
      },
    );
  }
}

Widget amountRow(String label, dynamic value) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label),
        Text(
          money(value),
          style: const TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    ),
  );
}

// NEW ORDER SCREEN

class NewOrderScreen extends StatefulWidget {
  const NewOrderScreen({super.key});

  @override
  State<NewOrderScreen> createState() =>
      _NewOrderScreenState();
}

class _NewOrderScreenState extends State<NewOrderScreen> {
  String? retailerId;
  Map<String, dynamic>? retailer;

  final products = <String, Map<String, dynamic>>{};
  final quantities = <String, int>{};

  bool saving = false;

  double price(Map<String, dynamic> p) {
    return toAmount(
      p['wholesalePrice'] ??
          p['wholesale_price'] ??
          p['sellingPrice'] ??
          p['price'] ??
          p['mrp'],
    );
  }

  String productName(Map<String, dynamic> p) {
    return textValue(
      p['productName'] ?? p['name'] ?? p['title'],
      'Product',
    );
  }

  double get total {
    double value = 0;

    for (final e in quantities.entries) {
      final p = products[e.key];

      if (p != null) {
        value += price(p) * e.value;
      }
    }

    return value;
  }

  Future<void> saveOrder() async {
    if (saving) return;

    if (retailerId == null || retailer == null) {
      message(context, 'Select retailer');
      return;
    }

    final items = <Map<String, dynamic>>[];

    for (final e in quantities.entries) {
      if (e.value <= 0) continue;

      final p = products[e.key];

      if (p == null) continue;

      items.add({
        'productId': e.key,
        'productName': productName(p),
        'brandName': textValue(
          p['brandName'] ?? p['brand'],
        ),
        'quantity': e.value,
        'unitPrice': price(p),
        'lineTotal': price(p) * e.value,
      });
    }

    if (items.isEmpty) {
      message(context, 'Select products');
      return;
    }

    setState(() => saving = true);

    try {
      final role = await currentRole();

      final userDoc =
          await db.collection('users').doc(uid).get();

      final stamp =
          DateTime.now().millisecondsSinceEpoch;

      final r = retailer!;

      await db.collection('orders').add({
        'orderNumber': 'UA-$stamp',
        'invoiceNumber': 'UA-INV-$stamp',
        'retailerId': retailerId,
        'retailerName': textValue(
          r['name'] ?? r['retailerName'],
          'Retailer',
        ),
        'shopName': textValue(
          r['shopName'] ?? r['businessName'],
        ),
        'retailerMobile': textValue(
          r['mobile'] ??
              r['phone'] ??
              r['mobileNumber'],
        ),
        'retailerAddress': textValue(r['address']),
        'items': items,
        'totalAmount': total,
        'amountPaid': 0,
        'balanceDue': total,
        'paymentStatus': 'Unpaid',
        'status': 'Pending',
        'confirmed': false,
        'finalBillGenerated': false,
        'createdBy': uid,
        'createdByName': textValue(
          userDoc.data()?['name'],
          role,
        ),
        'createdByRole': role,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (mounted) Navigator.pop(context);
    } catch (e) {
      message(context, 'Save failed: $e');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Create New Order'),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: db.collection('retailers').snapshots(),
        builder: (context, rs) {
          if (rs.hasError) {
            return Center(child: Text('${rs.error}'));
          }

          if (!rs.hasData) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          final retailers = rs.data!.docs;

          return StreamBuilder<QuerySnapshot>(
            stream: db.collection('products').snapshots(),
            builder: (context, ps) {
              if (ps.hasError) {
                return Center(
                  child: Text('${ps.error}'),
                );
              }

              if (!ps.hasData) {
                return const Center(
                  child: CircularProgressIndicator(),
                );
              }

              products.clear();

              for (final doc in ps.data!.docs) {
                products[doc.id] =
                    doc.data() as Map<String, dynamic>;
              }

              return Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(12),
                      children: [
                        DropdownButtonFormField<String>(
                          value: retailerId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Select Retailer',
                            border: OutlineInputBorder(),
                          ),
                          items: retailers.map((doc) {
                            final r = doc.data()
                                as Map<String, dynamic>;

                            return DropdownMenuItem(
                              value: doc.id,
                              child: Text(
                                textValue(
                                  r['shopName'] ?? r['name'],
                                  'Retailer',
                                ),
                              ),
                            );
                          }).toList(),
                          onChanged: saving
                              ? null
                              : (value) {
                                  setState(() {
                                    retailerId = value;
                                    retailer = value == null
                                        ? null
                                        : retailers
                                            .firstWhere(
                                              (d) =>
                                                  d.id == value,
                                            )
                                            .data()
                                            as Map<String, dynamic>;
                                  });
                                },
                        ),
                        const SizedBox(height: 16),
                        ...products.entries.map((e) {
                          final qty = quantities[e.key] ?? 0;

                          return Card(
                            child: ListTile(
                              title: Text(
                                productName(e.value),
                              ),
                              subtitle: StreamBuilder<
                                  DocumentSnapshot>(
                                stream: db
                                    .collection('stock')
                                    .doc(e.key)
                                    .snapshots(),
                                builder: (context, ss) {
                                  final stock =
                                      ss.data?.data()
                                          as Map<String, dynamic>?;

                                  return Text(
                                    '${money(price(e.value))}\n'
                                    'Stock: ${stock?['quantity'] ?? 0}',
                                  );
                                },
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    onPressed: saving || qty <= 0
                                        ? null
                                        : () => setState(() {
                                              quantities[e.key] =
                                                  qty - 1;
                                            }),
                                    icon: const Icon(Icons.remove),
                                  ),
                                  Text('$qty'),
                                  IconButton(
                                    onPressed: saving
                                        ? null
                                        : () => setState(() {
                                              quantities[e.key] =
                                                  qty + 1;
                                            }),
                                    icon: const Icon(Icons.add),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      children: [
                        amountRow('Order Total', total),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: saving ? null : saveOrder,
                            child: Text(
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

// EDIT ORDER

class EditOrderDialog extends StatefulWidget {
  final String orderId;
  final Map<String, dynamic> orderData;

  const EditOrderDialog({
    super.key,
    required this.orderId,
    required this.orderData,
  });

  @override
  State<EditOrderDialog> createState() =>
      _EditOrderDialogState();
}

class _EditOrderDialogState extends State<EditOrderDialog> {
  late List<Map<String, dynamic>> items;
  bool saving = false;

  @override
  void initState() {
    super.initState();

    items = (widget.orderData['items'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  double get total {
    return items.fold<double>(
      0,
      (sum, item) => sum + toAmount(item['lineTotal']),
    );
  }

  Future<void> save() async {
    if (saving || items.isEmpty) return;

    setState(() => saving = true);

    try {
      final role = await currentRole();

      if (!['admin', 'receptionist'].contains(role)) {
        throw Exception('Permission denied');
      }

      final ref =
          db.collection('orders').doc(widget.orderId);

      await db.runTransaction((tx) async {
        final snap = await tx.get(ref);
        final data = snap.data()!;

        if (!canEditOrder(data)) {
          throw Exception('Order is locked');
        }

        if (data['updatedAt'] !=
            widget.orderData['updatedAt']) {
          throw Exception(
            'Order changed. Close and reopen Edit.',
          );
        }

        final paid = toAmount(data['amountPaid']);

        if (total < paid) {
          throw Exception('Total cannot be below paid amount');
        }

        final balance = total - paid;

        tx.update(ref, {
          'items': items,
          'totalAmount': total,
          'balanceDue': balance,
          'paymentStatus': balance == 0
              ? 'Paid'
              : paid > 0
                  ? 'Partially Paid'
                  : 'Unpaid',
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });

      if (mounted) Navigator.pop(context);
    } catch (e) {
      message(context, 'Edit failed: $e');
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
            ...items.map((item) {
              final qty =
                  toAmount(item['quantity']).toInt();

              final rate = toAmount(item['unitPrice']);

              return Card(
                child: ListTile(
                  title: Text(
                    textValue(item['productName']),
                  ),
                  subtitle: Text(
                    '${money(rate)}\n'
                    'Total: ${money(item['lineTotal'])}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        onPressed: saving || qty <= 1
                            ? null
                            : () => setState(() {
                                  item['quantity'] = qty - 1;
                                  item['lineTotal'] =
                                      (qty - 1) * rate;
                                }),
                        icon: const Icon(Icons.remove),
                      ),
                      Text('$qty'),
                      IconButton(
                        onPressed: saving
                            ? null
                            : () => setState(() {
                                  item['quantity'] = qty + 1;
                                  item['lineTotal'] =
                                      (qty + 1) * rate;
                                }),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                ),
              );
            }),
            amountRow('New Total', total),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving
              ? null
              : () => Navigator.pop(context),
          child: const Text('Back'),
        ),
        ElevatedButton(
          onPressed: saving ? null : save,
          child: Text(
            saving ? 'Saving...' : 'Save Changes',
          ),
        ),
      ],
    );
  }
}

// ASSIGN DELIVERY BOY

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
  String? selectedId;
  String selectedName = '';
  bool saving = false;

  Future<void> assign() async {
    if (selectedId == null || saving) return;

    setState(() => saving = true);

    try {
      final role = await currentRole();

      if (!['admin', 'receptionist'].contains(role)) {
        throw Exception('Permission denied');
      }

      final ref =
          db.collection('orders').doc(widget.orderId);

      await db.runTransaction((tx) async {
        final snap = await tx.get(ref);
        final data = snap.data()!;

        final staff = await tx.get(
          db.collection('users').doc(selectedId),
        );

        if (staff.data()?['active'] != true ||
            staff.data()?['role'] != 'delivery_boy') {
          throw Exception('Delivery Boy is inactive');
        }

        if (data['status'] != 'Confirmed' ||
            data['finalBillGenerated'] != true ||
            data['deliveryStatus'] == 'Delivered') {
          throw Exception('Cannot assign this order');
        }

        tx.update(ref, {
          'assignedStaffId': selectedId,
          'assignedStaffName': selectedName,
          'assignedAt': FieldValue.serverTimestamp(),
          'deliveryStatus': 'Assigned',
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });

      if (mounted) Navigator.pop(context);
    } catch (e) {
      message(context, 'Assignment failed: $e');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Assign Delivery Boy'),
      content: StreamBuilder<QuerySnapshot>(
        stream: db
            .collection('users')
            .where('role', isEqualTo: 'delivery_boy')
            .where('active', isEqualTo: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Text('${snapshot.error}');
          }

          if (!snapshot.hasData) {
            return const CircularProgressIndicator();
          }

          final docs = snapshot.data!.docs;

          if (docs.isEmpty) {
            return const Text('No active Delivery Boy');
          }

          return DropdownButtonFormField<String>(
            value: selectedId,
            isExpanded: true,
            items: docs.map((doc) {
              final data =
                  doc.data() as Map<String, dynamic>;

              return DropdownMenuItem(
                value: doc.id,
                child: Text(
                  textValue(data['name'], 'Delivery Boy'),
                ),
              );
            }).toList(),
            onChanged: saving
                ? null
                : (value) {
                    if (value == null) return;

                    final data = docs
                        .firstWhere((d) => d.id == value)
                        .data() as Map<String, dynamic>;

                    setState(() {
                      selectedId = value;
                      selectedName = textValue(data['name']);
                    });
                  },
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: saving
              ? null
              : () => Navigator.pop(context),
          child: const Text('Back'),
        ),
        ElevatedButton(
          onPressed: saving || selectedId == null
              ? null
              : assign,
          child: const Text('Assign Order'),
        ),
      ],
    );
  }
}

// RECEIVE PENDING PAYMENT

class PaymentDialog extends StatefulWidget {
  final String orderId;
  final Map<String, dynamic> orderData;

  const PaymentDialog({
    super.key,
    required this.orderId,
    required this.orderData,
  });

  @override
  State<PaymentDialog> createState() =>
      _PaymentDialogState();
}

class _PaymentDialogState extends State<PaymentDialog> {
  final controller = TextEditingController();

  String mode = 'Cash';
  bool saving = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> receivePayment() async {
    if (saving) return;

    final amount =
        double.tryParse(controller.text.trim());

    if (amount == null ||
        !amount.isFinite ||
        amount <= 0) {
      message(context, 'Enter valid amount');
      return;
    }

    setState(() => saving = true);

    try {
      final role = await currentRole();

      final userDoc =
          await db.collection('users').doc(uid).get();

      final orderRef =
          db.collection('orders').doc(widget.orderId);

      final paymentRef = db.collection('payments').doc();

      await db.runTransaction((tx) async {
        final snap = await tx.get(orderRef);
        final data = snap.data()!;

        if (data['finalBillGenerated'] != true ||
            data['status'] == 'Cancelled') {
          throw Exception('Final bill required');
        }

        if (amount > toAmount(data['balanceDue'])) {
          throw Exception('Amount exceeds balance');
        }

        tx.set(paymentRef, {
          'orderId': widget.orderId,
          'orderNumber': textValue(data['orderNumber']),
          'retailerName': textValue(data['retailerName']),
          'shopName': textValue(data['shopName']),
          'retailerMobile': textValue(data['retailerMobile']),
          'amountReceived': amount,
          'paymentMode': mode,
          'collectorId': uid,
          'collectorName': textValue(
            userDoc.data()?['name'],
            role,
          ),
          'collectorRole': role,
          'status': 'Pending',
          'createdAt': FieldValue.serverTimestamp(),
        });
      });

      if (mounted) {
        message(
          context,
          'Payment received. Pending Admin approval.',
        );

        Navigator.pop(context);
      }
    } catch (e) {
      message(context, 'Payment failed: $e');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Receive Payment'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            amountRow(
              'Balance Due',
              widget.orderData['balanceDue'],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: controller,
              enabled: !saving,
              keyboardType:
                  const TextInputType.numberWithOptions(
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
              value: mode,
              decoration: const InputDecoration(
                labelText: 'Payment Mode',
                border: OutlineInputBorder(),
              ),
              items: [
                'Cash',
                'UPI',
                'Bank Transfer',
                'Cheque',
              ].map((m) {
                return DropdownMenuItem(
                  value: m,
                  child: Text(m),
                );
              }).toList(),
              onChanged: saving
                  ? null
                  : (value) {
                      if (value != null) {
                        setState(() => mode = value);
                      }
                    },
            ),
            const SizedBox(height: 12),
            const Text(
              'Payment will remain Pending until Admin approval.',
              style: TextStyle(color: Colors.orange),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving
              ? null
              : () => Navigator.pop(context),
          child: const Text('Back'),
        ),
        ElevatedButton(
          onPressed: saving ? null : receivePayment,
          child: Text(
            saving ? 'Saving...' : 'Receive Payment',
          ),
        ),
      ],
    );
  }
}

// PAYMENT HISTORY AND ADMIN APPROVAL

class PaymentHistoryDialog extends StatelessWidget {
  final String orderId;

  const PaymentHistoryDialog({
    super.key,
    required this.orderId,
  });

  Future<void> reviewPayment(
    String paymentId,
    bool approve,
  ) async {
    if (await currentRole() != 'admin') {
      throw Exception('Only Admin can approve payments');
    }

    final paymentRef =
        db.collection('payments').doc(paymentId);

    await db.runTransaction((tx) async {
      final paymentSnap = await tx.get(paymentRef);

      final payment = paymentSnap.data()!;

      if (payment['status'] != 'Pending') {
        throw Exception('Payment already processed');
      }

      if (!approve) {
        tx.update(paymentRef, {
          'status': 'Rejected',
          'reviewedBy': uid,
          'reviewedAt': FieldValue.serverTimestamp(),
        });

        return;
      }

      final orderRef = db
          .collection('orders')
          .doc(textValue(payment['orderId']));

      final orderSnap = await tx.get(orderRef);
      final order = orderSnap.data()!;

      if (order['status'] == 'Cancelled' ||
          order['finalBillGenerated'] != true) {
        throw Exception('Invalid billed order');
      }

      final amount = toAmount(payment['amountReceived']);
      final paid = toAmount(order['amountPaid']);
      final total = toAmount(order['totalAmount']);

      if (amount <= 0 || paid + amount > total) {
        throw Exception('Payment exceeds remaining balance');
      }

      final newPaid = paid + amount;
      final balance = total - newPaid;

      tx.update(orderRef, {
        'amountPaid': newPaid,
        'balanceDue': balance,
        'paymentStatus': balance == 0
            ? 'Paid'
            : 'Partially Paid',
        'updatedAt': FieldValue.serverTimestamp(),
      });

      tx.update(paymentRef, {
        'status': 'Approved',
        'reviewedBy': uid,
        'reviewedAt': FieldValue.serverTimestamp(),
        'balanceAfterPayment': balance,
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Payment History'),
      content: SizedBox(
        width: double.maxFinite,
        height: 400,
        child: FutureBuilder<String>(
          future: currentRole(),
          builder: (context, roleSnapshot) {
            if (roleSnapshot.hasError) {
              return Text('${roleSnapshot.error}');
            }

            if (!roleSnapshot.hasData) {
              return const Center(
                child: CircularProgressIndicator(),
              );
            }

            final admin = roleSnapshot.data == 'admin';

            return StreamBuilder<QuerySnapshot>(
              stream: db
                  .collection('payments')
                  .where('orderId', isEqualTo: orderId)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Text('${snapshot.error}');
                }

                if (!snapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(),
                  );
                }

                final docs = snapshot.data!.docs;

                if (docs.isEmpty) {
                  return const Center(
                    child: Text('No payment records'),
                  );
                }

                return ListView(
                  children: docs.map((doc) {
                    final p =
                        doc.data() as Map<String, dynamic>;

                    final status = textValue(
                      p['status'],
                      'Legacy Record',
                    );

                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment:
                              CrossAxisAlignment.start,
                          children: [
                            Text(
                              money(p['amountReceived']),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              'Received By: '
                              '${textValue(p['collectorName'])}',
                            ),
                            Text(
                              'Mode: ${textValue(p['paymentMode'])}',
                            ),
                            Text(
                              'Status: $status',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: status == 'Pending'
                                    ? Colors.orange
                                    : status == 'Rejected'
                                        ? Colors.red
                                        : Colors.green,
                              ),
                            ),
                            if (admin && status == 'Pending')
                              Wrap(
                                spacing: 8,
                                children: [
                                  ElevatedButton(
                                    style:
                                        ElevatedButton.styleFrom(
                                      backgroundColor:
                                          Colors.green,
                                      foregroundColor:
                                          Colors.white,
                                    ),
                                    onPressed: () async {
                                      if (!await ask(
                                        context,
                                        'Approve Payment',
                                        'Approve this payment?',
                                      )) return;

                                      await perform(
                                        context,
                                        () async {
                                          await reviewPayment(
                                            doc.id,
                                            true,
                                          );

                                          message(
                                            context,
                                            'Payment approved',
                                          );
                                        },
                                      );
                                    },
                                    child: const Text('Approve'),
                                  ),
                                  OutlinedButton(
                                    onPressed: () async {
                                      if (!await ask(
                                        context,
                                        'Reject Payment',
                                        'Reject this payment?',
                                      )) return;

                                      await perform(
                                        context,
                                        () async {
                                          await reviewPayment(
                                            doc.id,
                                            false,
                                          );

                                          message(
                                            context,
                                            'Payment rejected',
                                          );
                                        },
                                      );
                                    },
                                    child: const Text('Reject'),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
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
