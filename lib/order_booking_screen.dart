

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

double _toAmount(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0.0;
}

String _text(dynamic value, [String fallback = '']) {
  if (value == null) return fallback;
  return value.toString();
}

String _money(dynamic value) {
  return '₹${_toAmount(value).toStringAsFixed(2)}';
}

class OrderBookingScreen extends StatefulWidget {
  const OrderBookingScreen({super.key});

  @override
  State<OrderBookingScreen> createState() =>
      _OrderBookingScreenState();
}

class _OrderBookingScreenState extends State<OrderBookingScreen> {
  final FirebaseFirestore db = FirebaseFirestore.instance;

  String? selectedRetailerId;
  Map<String, dynamic>? selectedRetailer;

  final Map<String, int> quantities = {};

  bool saving = false;

  double _productPrice(Map<String, dynamic> product) {
    return _toAmount(
      product['wholesalePrice'] ??
          product['wholesale_price'] ??
          product['sellingPrice'] ??
          product['price'] ??
          product['mrp'],
    );
  }

  String _productName(Map<String, dynamic> product) {
    return _text(
      product['name'] ??
          product['productName'] ??
          product['title'],
      'Product',
    );
  }

  double _totalAmount(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> products,
  ) {
    double total = 0;

    for (final doc in products) {
      final quantity = quantities[doc.id] ?? 0;

      if (quantity > 0) {
        total += _productPrice(doc.data()) * quantity;
      }
    }

    return total;
  }

  Future<void> saveOrder(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> products,
  ) async {
    if (selectedRetailerId == null || selectedRetailer == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a retailer'),
        ),
      );
      return;
    }

    final selectedItems = <Map<String, dynamic>>[];

    for (final doc in products) {
      final quantity = quantities[doc.id] ?? 0;

      if (quantity <= 0) continue;

      final product = doc.data();
      final price = _productPrice(product);

      selectedItems.add({
        'productId': doc.id,
        'productName': _productName(product),
        'brandName': _text(
          product['brandName'] ?? product['brand'],
        ),
        'quantity': quantity,
        'unitPrice': price,
        'lineTotal': price * quantity,
      });
    }

    if (selectedItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please add at least one product'),
        ),
      );
      return;
    }

    setState(() => saving = true);

    try {
      final user = FirebaseAuth.instance.currentUser;

      if (user == null) {
        throw Exception('Please login again');
      }

      final userSnapshot =
          await db.collection('users').doc(user.uid).get();

      final userData = userSnapshot.data() ?? {};

      final staffName = _text(
        userData['name'],
        user.phoneNumber ?? user.email ?? 'Staff',
      );

      final total = _totalAmount(products);

      final timestamp =
          DateTime.now().millisecondsSinceEpoch;

      final orderNumber = 'UA-$timestamp';
      final invoiceNumber = 'UA-INV-$timestamp';

      final retailer = selectedRetailer!;

      final orderRef = db.collection('orders').doc();

      await orderRef.set({
        'orderNumber': orderNumber,
        'invoiceNumber': invoiceNumber,

        'retailerId': selectedRetailerId,

        'retailerName': _text(
          retailer['name'] ?? retailer['retailerName'],
          'Retailer',
        ),

        'shopName': _text(
          retailer['shopName'] ?? retailer['businessName'],
        ),

        'retailerMobile': _text(
          retailer['mobile'] ??
              retailer['phone'] ??
              retailer['mobileNumber'],
        ),

        'retailerAddress': _text(retailer['address']),

        'items': selectedItems,

        'totalAmount': total,
        'amountPaid': 0,
        'balanceDue': total,

        'paymentStatus': 'Unpaid',
        'status': 'Pending',

        'createdBy': user.uid,
        'createdByName': staffName,
        'createdByRole': _text(userData['role']),

        'confirmed': false,

        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Order booked successfully. Waiting for confirmation.',
          ),
        ),
      );

      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Order booking failed: $e'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Book New Order'),
        backgroundColor: Colors.blue.shade800,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<
          QuerySnapshot<Map<String, dynamic>>>(
        stream: db.collection('products').snapshots(),
        builder: (context, productSnapshot) {
          if (productSnapshot.hasError) {
            return Center(
              child: Text(
                'Products error: ${productSnapshot.error}',
              ),
            );
          }

          if (!productSnapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          final products = productSnapshot.data!.docs;

          return StreamBuilder<
              QuerySnapshot<Map<String, dynamic>>>(
            stream: db.collection('retailers').snapshots(),
            builder: (context, retailerSnapshot) {
              if (retailerSnapshot.hasError) {
                return Center(
                  child: Text(
                    'Retailers error: ${retailerSnapshot.error}',
                  ),
                );
              }

              if (!retailerSnapshot.hasData) {
                return const Center(
                  child: CircularProgressIndicator(),
                );
              }

              final retailers = retailerSnapshot.data!.docs;

              final selectedStillExists = retailers.any(
                (doc) => doc.id == selectedRetailerId,
              );

              if (!selectedStillExists &&
                  selectedRetailerId != null) {
                selectedRetailerId = null;
                selectedRetailer = null;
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
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        const SizedBox(height: 10),

                        DropdownButtonFormField<String>(
                          value: selectedRetailerId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            hintText: 'Choose Retailer',
                          ),
                          items: retailers.map((doc) {
                            final retailer = doc.data();

                            return DropdownMenuItem<String>(
                              value: doc.id,
                              child: Text(
                                _text(
                                  retailer['shopName'],
                                  _text(
                                    retailer['name'],
                                    'Retailer',
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                          onChanged: saving
                              ? null
                              : (value) {
                                  setState(() {
                                    selectedRetailerId = value;

                                    selectedRetailer = value == null
                                        ? null
                                        : retailers
                                            .firstWhere(
                                              (doc) => doc.id == value,
                                            )
                                            .data();
                                  });
                                },
                        ),

                        if (selectedRetailer != null) ...[
                          const SizedBox(height: 10),
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Name: ${_text(selectedRetailer!['name'])}',
                                  ),
                                  Text(
                                    'Shop: ${_text(selectedRetailer!['shopName'])}',
                                  ),
                                  Text(
                                    'Mobile: ${_text(selectedRetailer!['mobile'])}',
                                  ),
                                  Text(
                                    'Address: ${_text(selectedRetailer!['address'])}',
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],

                        const SizedBox(height: 22),

                        const Text(
                          'Select Products and Quantity',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        const SizedBox(height: 10),

                        if (products.isEmpty)
                          const Padding(
                            padding: EdgeInsets.all(20),
                            child: Text('No products available'),
                          ),

                        ...products.map((doc) {
                          final product = doc.data();
                          final quantity = quantities[doc.id] ?? 0;
                          final price = _productPrice(product);

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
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
                                            fontSize: 16,
                                          ),
                                        ),
                                        Text(
                                          _text(
                                            product['brandName'] ??
                                                product['brand'],
                                          ),
                                        ),
                                        Text(
                                          'Price: ${_money(price)}',
                                        ),
                                        Text(
                                          'Total: ${_money(price * quantity)}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  IconButton(
                                    onPressed: saving || quantity <= 0
                                        ? null
                                        : () {
                                            setState(() {
                                              quantities[doc.id] =
                                                  quantity - 1;
                                            });
                                          },
                                    icon: const Icon(
                                      Icons.remove_circle_outline,
                                    ),
                                  ),

                                  Text(
                                    '$quantity',
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),

                                  IconButton(
                                    onPressed: saving
                                        ? null
                                        : () {
                                            setState(() {
                                              quantities[doc.id] =
                                                  quantity + 1;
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
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      border: Border(
                        top: BorderSide(
                          color: Colors.grey.shade300,
                        ),
                      ),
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
                              _money(_totalAmount(products)),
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
                            onPressed: saving
                                ? null
                                : () => saveOrder(products),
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
