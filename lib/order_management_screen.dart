
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class OrderManagementScreen extends StatelessWidget {
  const OrderManagementScreen({super.key});

  final FirebaseFirestore db = FirebaseFirestore.instance;

  String money(dynamic value) {
    final amount = value is num ? value.toDouble() : 0.0;
    return '₹${amount.toStringAsFixed(2)}';
  }

  Future<void> updateStatus(
    BuildContext context,
    String orderId,
    String status,
  ) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      await db.collection('orders').doc(orderId).update({
        'status': status,
        'updatedAt': FieldValue.serverTimestamp(),
        'statusUpdatedBy': user?.uid ?? '',
      });

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Order status updated: $status')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  Future<void> addOrder(BuildContext context) async {
    await showDialog(
      context: context,
      builder: (_) => const NewOrderDialog(),
    );
  }

  Future<void> collectPayment(
    BuildContext context,
    String orderId,
    Map<String, dynamic> order,
  ) async {
    await showDialog(
      context: context,
      builder: (_) => PaymentDialog(
        orderId: orderId,
        order: order,
      ),
    );
  }

  Color statusColor(String status) {
    switch (status) {
      case 'Picked Up':
        return Colors.orange;
      case 'Delivered':
        return Colors.green;
      case 'Cancelled':
        return Colors.red;
      default:
        return Colors.blue;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Order Management'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => addOrder(context),
        icon: const Icon(Icons.add_shopping_cart),
        label: const Text('New Order'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db.collection('orders')
            .orderBy('createdAt', descending: true)
            .snapshots(),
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

          final orders = snapshot.data!.docs;

          if (orders.isEmpty) {
            return const Center(
              child: Text('No orders available.'),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.only(
              left: 10,
              right: 10,
              top: 10,
              bottom: 90,
            ),
            itemCount: orders.length,
            itemBuilder: (context, index) {
              final doc = orders[index];
              final data = doc.data();

              final status =
                  (data['status'] ?? 'Pending').toString();

              final total = data['totalAmount'] ?? 0;
              final paid = data['amountPaid'] ?? 0;
              final balance = data['balanceDue'] ?? total;

              final paymentStatus =
                  (data['paymentStatus'] ?? 'Unpaid').toString();

              final items = data['items'] is List
                  ? data['items'] as List
                  : [];

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.receipt_long,
                            color: Colors.blue,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Order: ${data['orderNumber'] ?? doc.id}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          PopupMenuButton<String>(
                            onSelected: (value) {
                              updateStatus(
                                context,
                                doc.id,
                                value,
                              );
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'Pending',
                                child: Text('Pending'),
                              ),
                              PopupMenuItem(
                                value: 'Picked Up',
                                child: Text('Pickup Order'),
                              ),
                              PopupMenuItem(
                                value: 'Delivered',
                                child: Text('Delivered Order'),
                              ),
                              PopupMenuItem(
                                value: 'Cancelled',
                                child: Text('Cancel Order'),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const Divider(),
                      Text(
                        'Shop: ${data['shopName'] ?? ''}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text('Retailer: ${data['retailerName'] ?? ''}'),
                      Text('Mobile: ${data['retailerMobile'] ?? ''}'),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor(status).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          status,
                          style: TextStyle(
                            color: statusColor(status),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Order Items',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      ...items.map((item) {
                        final map = Map<String, dynamic>.from(item);
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Text(
                            '${map['productName'] ?? ''}  x ${map['quantity'] ?? 0}'
                            '  =  ${money(map['lineTotal'])}',
                          ),
                        );
                      }),
                      const Divider(),
                      Text('Total Bill: ${money(total)}'),
                      Text(
                        'Amount Paid: ${money(paid)}',
                        style: const TextStyle(color: Colors.green),
                      ),
                      Text(
                        'Balance Due: ${money(balance)}',
                        style: const TextStyle(
                          color: Colors.red,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text('Payment: $paymentStatus'),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (status == 'Pending')
                            ElevatedButton.icon(
                              onPressed: () => updateStatus(
                                context,
                                doc.id,
                                'Picked Up',
                              ),
                              icon: const Icon(Icons.inventory),
                              label: const Text('Pickup Order'),
                            ),
                          if (status == 'Picked Up')
                            ElevatedButton.icon(
                              onPressed: () => updateStatus(
                                context,
                                doc.id,
                                'Delivered',
                              ),
                              icon: const Icon(Icons.check_circle),
                              label: const Text('Delivered'),
                            ),
                          if (paymentStatus != 'Paid' &&
                              status != 'Cancelled')
                            OutlinedButton.icon(
                              onPressed: () => collectPayment(
                                context,
                                doc.id,
                                data,
                              ),
                              icon: const Icon(Icons.payments),
                              label: const Text('Collect Payment'),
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
}

// --------------------------------------------------
// NEW ORDER FORM
// --------------------------------------------------

class NewOrderDialog extends StatefulWidget {
  const NewOrderDialog({super.key});

  @override
  State<NewOrderDialog> createState() => _NewOrderDialogState();
}

class _NewOrderDialogState extends State<NewOrderDialog> {
  final db = FirebaseFirestore.instance;

  String? selectedRetailerId;
  Map<String, dynamic>? selectedRetailer;

  final Map<String, int> quantities = {};

  bool saving = false;

  double get totalAmount {
    double total = 0;

    for (final entry in quantities.entries) {
      final price = 0.0;
      total += price * entry.value;
    }

    return total;
  }

  Future<void> saveOrder(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> products,
  ) async {
    if (selectedRetailer == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a retailer.')),
      );
      return;
    }

    final selectedItems = <Map<String, dynamic>>[];
    double total = 0;

    for (final product in products) {
      final quantity = quantities[product.id] ?? 0;

      if (quantity <= 0) continue;

      final data = product.data();
      final priceValue =
          data['distributorPrice'] ?? data['wholesalePrice'] ?? 0;
      final price = priceValue is num ? priceValue.toDouble() : 0.0;

      final lineTotal = price * quantity;
      total += lineTotal;

      selectedItems.add({
        'productId': product.id,
        'productName': data['name'] ?? '',
        'brandName': data['brandName'] ?? '',
        'quantity': quantity,
        'unitPrice': price,
        'lineTotal': double.parse(lineTotal.toStringAsFixed(2)),
      });
    }

    if (selectedItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select at least one product.')),
      );
      return;
    }

    setState(() => saving = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      final orderRef = db.collection('orders').doc();

      final orderNumber =
          'UA-${DateTime.now().millisecondsSinceEpoch}';

      await orderRef.set({
        'orderNumber': orderNumber,
        'retailerId': selectedRetailerId,
        'retailerName': selectedRetailer!['name'] ?? '',
        'shopName': selectedRetailer!['shopName'] ?? '',
        'retailerMobile': selectedRetailer!['mobile'] ?? '',
        'retailerAddress': selectedRetailer!['address'] ?? '',
        'items': selectedItems,
        'totalAmount': double.parse(total.toStringAsFixed(2)),
        'amountPaid': 0.0,
        'balanceDue': double.parse(total.toStringAsFixed(2)),
        'paymentStatus': 'Unpaid',
        'status': 'Pending',
        'createdByUid': user?.uid ?? '',
        'createdByName': 'Admin',
        'createdByRole': 'admin',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      Navigator.pop(context);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Order created: $orderNumber')),
      );
    } catch (e) {
      if (!mounted) return;

      setState(() => saving = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Order save failed: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Create New Order'),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: db.collection('retailers')
                    .orderBy('createdAt', descending: true)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const LinearProgressIndicator();
                  }

                  final retailers = snapshot.data!.docs;

                  if (retailers.isEmpty) {
                    return const Text('Please add a retailer first.');
                  }

                  return DropdownButtonFormField<String>(
                    value: selectedRetailerId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Select Retailer',
                      border: OutlineInputBorder(),
                    ),
                    items: retailers.map((retailer) {
                      final data = retailer.data();

                      return DropdownMenuItem<String>(
                        value: retailer.id,
                        child: Text(
                          '${data['shopName'] ?? ''} - ${data['mobile'] ?? ''}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: saving
                        ? null
                        : (value) {
                            setState(() {
                              selectedRetailerId = value;

                              final found = retailers.where(
                                (r) => r.id == value,
                              );

                              selectedRetailer =
                                  found.isEmpty ? null : found.first.data();
                            });
                          },
                  );
                },
              ),
              const SizedBox(height: 15),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Select Products and Quantity',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 8),
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: db.collection('products')
                    .orderBy('name')
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Text('Product error: ${snapshot.error}');
                  }

                  if (!snapshot.hasData) {
                    return const CircularProgressIndicator();
                  }

                  final products = snapshot.data!.docs;

                  if (products.isEmpty) {
                    return const Text('No products available.');
                  }

                  return Column(
                    children: products.map((product) {
                      final data = product.data();
                      final priceValue =
                          data['distributorPrice'] ??
                          data['wholesalePrice'] ??
                          0;
                      final price = priceValue is num
                          ? priceValue.toDouble()
                          : 0.0;
                      final quantity = quantities[product.id] ?? 0;

                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      (data['name'] ?? '').toString(),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      'Brand: ${data['brandName'] ?? ''}',
                                    ),
                                    Text(
                                      'Wholesale: ₹${price.toStringAsFixed(2)}',
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                onPressed: saving || quantity == 0
                                    ? null
                                    : () {
                                        setState(() {
                                          quantities[product.id] =
                                              quantity - 1;
                                        });
                                      },
                                icon: const Icon(Icons.remove_circle_outline),
                              ),
                              Text(
                                '$quantity',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              IconButton(
                                onPressed: saving
                                    ? null
                                    : () {
                                        setState(() {
                                          quantities[product.id] =
                                           
