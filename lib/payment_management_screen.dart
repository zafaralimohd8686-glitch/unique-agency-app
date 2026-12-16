

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class PaymentManagementScreen extends StatefulWidget {
  const PaymentManagementScreen({super.key});

  @override
  State<PaymentManagementScreen> createState() =>
      _PaymentManagementScreenState();
}

class _PaymentManagementScreenState
    extends State<PaymentManagementScreen> {
  final FirebaseFirestore db = FirebaseFirestore.instance;

  static const Color navy = Color(0xFF08275D);
  static const Color gold = Color(0xFFFFD66B);

  String selectedStatus = 'All';
  String selectedStaff = 'All';
  String search = '';

  DateTime? selectedDate;

  final Set<String> processing = {};

  late Future<bool> adminAccess;

  late Stream<QuerySnapshot<Map<String, dynamic>>>
      paymentStream;

  late Stream<QuerySnapshot<Map<String, dynamic>>>
      orderStream;

  @override
  void initState() {
    super.initState();

    adminAccess = checkAdmin();

    paymentStream =
        db.collection('payments').snapshots();

    orderStream =
        db.collection('orders').snapshots();
  }

  String get uid =>
      FirebaseAuth.instance.currentUser?.uid ?? '';

  Future<bool> checkAdmin() async {
    if (uid.isEmpty) return false;

    final doc =
        await db.collection('users').doc(uid).get();

    return doc.data()?['active'] == true &&
        doc.data()?['role'] == 'admin';
  }

  double amount(dynamic value) {
    if (value is num) return value.toDouble();

    return double.tryParse(
          value?.toString() ?? '',
        ) ??
        0;
  }

  String money(dynamic value) =>
      '₹${amount(value).toStringAsFixed(2)}';

  String text(dynamic value, [String fallback = '']) {
    return value?.toString() ?? fallback;
  }

  int timeValue(dynamic value) {
    return value is Timestamp
        ? value.millisecondsSinceEpoch
        : 0;
  }

  String dateText(dynamic value) {
    if (value is! Timestamp) {
      return 'Date not available';
    }

    final d = value.toDate().toLocal();

    final hour = d.hour % 12 == 0
        ? 12
        : d.hour % 12;

    final period = d.hour >= 12 ? 'PM' : 'AM';

    return '${d.day}/${d.month}/${d.year} '
        '$hour:${d.minute.toString().padLeft(2, '0')} '
        '$period';
  }

  bool sameDate(dynamic value, DateTime date) {
    if (value is! Timestamp) return false;

    final d = value.toDate().toLocal();

    return d.year == date.year &&
        d.month == date.month &&
        d.day == date.day;
  }

  void notify(String value) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(value)),
    );
  }

  Future<void> chooseDate() async {
    final now = DateTime.now();

    final result = await showDatePicker(
      context: context,
      initialDate: selectedDate ?? now,
      firstDate: DateTime(2020),
      lastDate: now,
    );

    if (result != null && mounted) {
      setState(() => selectedDate = result);
    }
  }

  Future<bool> confirmAction(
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
                onPressed: () =>
                    Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () =>
                    Navigator.pop(ctx, true),
                child: const Text('Confirm'),
              ),
            ],
          ),
        ) ??
        false;
  }

  // ==========================================
  // ADMIN PAYMENT APPROVAL AND REJECTION
  // ==========================================

  Future<void> reviewPayment(
    String paymentId,
    bool approve,
  ) async {
    if (processing.contains(paymentId)) return;

    final confirmed = await confirmAction(
      approve ? 'Approve Payment' : 'Reject Payment',
      approve
          ? 'Approve this payment and update '
              'the retailer balance?'
          : 'Reject this payment collection?',
    );

    if (!confirmed ||
        !mounted ||
        processing.contains(paymentId)) {
      return;
    }

    setState(() => processing.add(paymentId));

    try {
      if (!await checkAdmin()) {
        throw Exception('Admin access required');
      }

      final adminId = uid;

      final paymentRef =
          db.collection('payments').doc(paymentId);

      await db.runTransaction((tx) async {
        final paymentSnap = await tx.get(paymentRef);

        final payment = paymentSnap.data();

        if (payment == null) {
          throw Exception('Payment not found');
        }

        if (payment['status'] != 'Pending') {
          throw Exception('Payment already processed');
        }

        if (!approve) {
          tx.update(paymentRef, {
            'status': 'Rejected',
            'reviewedBy': adminId,
            'reviewedAt':
                FieldValue.serverTimestamp(),
          });

          return;
        }

        final orderId = text(payment['orderId']);

        if (orderId.isEmpty) {
          throw Exception('Order ID not found');
        }

        final orderRef =
            db.collection('orders').doc(orderId);

        final orderSnap = await tx.get(orderRef);

        final order = orderSnap.data();

        if (order == null) {
          throw Exception('Order not found');
        }

        if (order['status'] == 'Cancelled' ||
            order['finalBillGenerated'] != true) {
          throw Exception('Invalid final bill');
        }

        final received =
            amount(payment['amountReceived']);

        final oldPaid =
            amount(order['amountPaid']);

        final total =
            amount(order['totalAmount']);

        if (!received.isFinite ||
            !oldPaid.isFinite ||
            !total.isFinite ||
            received <= 0 ||
            oldPaid + received > total) {
          throw Exception(
            'Payment exceeds remaining balance',
          );
        }

        final newPaid = oldPaid + received;
        final balance = total - newPaid;

        tx.update(orderRef, {
          'amountPaid': newPaid,
          'balanceDue': balance,
          'paymentStatus': balance == 0
              ? 'Paid'
              : 'Partially Paid',
          'updatedAt':
              FieldValue.serverTimestamp(),
        });

        tx.update(paymentRef, {
          'status': 'Approved',
          'reviewedBy': adminId,
          'reviewedAt':
              FieldValue.serverTimestamp(),
          'balanceAfterPayment': balance,
        });
      });

      notify(
        approve
            ? 'Payment approved successfully'
            : 'Payment rejected successfully',
      );
    } catch (e) {
      notify('Payment error: $e');
    } finally {
      if (mounted) {
        setState(() => processing.remove(paymentId));
      }
    }
  }

  // ==========================================
  // PREMIUM SUMMARY CARDS
  // ==========================================

  Widget summaryCard({
    required String title,
    required double value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      constraints: const BoxConstraints(
        minHeight: 110,
      ),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            color,
            Color.lerp(color, Colors.black, 0.25)!,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(15),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.30),
            blurRadius: 7,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            color: Colors.white,
            size: 25,
          ),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              money(value),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 23,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color statusColor(String status) {
    switch (status) {
      case 'Approved':
        return Colors.green.shade800;
      case 'Rejected':
        return Colors.red.shade800;
      case 'Pending':
        return Colors.orange.shade900;
      default:
        return Colors.grey.shade700;
    }
  }

  Widget detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 105,
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.grey,
                fontSize: 12,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '-' : value,
              style: const TextStyle(
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // INDIVIDUAL PAYMENT CARD
  // ==========================================

  Widget paymentCard(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
    Map<String, Map<String, dynamic>> orders,
  ) {
    final p = doc.data();

    final order = orders[text(p['orderId'])];

    final billed =
        order?['finalBillGenerated'] == true;

    final invoiceNumber = billed
        ? text(order?['invoiceNumber'], '-')
        : '-';

    final status =
        text(p['status'], 'Legacy Record');

    final color = statusColor(status);

    final busy = processing.contains(doc.id);

    return Card(
      elevation: 3,
      margin: const EdgeInsets.only(bottom: 13),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
      ),
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor:
                      navy.withOpacity(0.10),
                  child: const Icon(
                    Icons.currency_rupee,
                    color: navy,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    money(p['amountReceived']),
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: navy,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.10),
                    borderRadius:
                        BorderRadius.circular(20),
                  ),
                  child: Text(
                    status,
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),

            const Divider(),

            Text(
              'BILL NO. $invoiceNumber',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: navy,
                fontSize: 17,
              ),
            ),

            const SizedBox(height: 6),

            detailRow(
              'Retailer',
              text(
                p['retailerName'] ??
                    order?['retailerName'],
              ),
            ),

            detailRow(
              'Shop',
              text(
                p['shopName'] ??
                    order?['shopName'],
              ),
            ),

            detailRow(
              'Mobile',
              text(
                p['retailerMobile'] ??
                    order?['retailerMobile'],
              ),
            ),

            const Divider(),

            detailRow(
              'Collected By',
              text(p['collectorName'], 'Unknown'),
            ),

            detailRow(
              'Staff Role',
              text(p['collectorRole'])
                  .replaceAll('_', ' ')
                  .toUpperCase(),
            ),

            detailRow(
              'Payment Mode',
              text(p['paymentMode']),
            ),

            detailRow(
              'Collected At',
              dateText(p['createdAt']),
            ),

            if (status == 'Approved' ||
                status == 'Rejected')
              detailRow(
                'Reviewed At',
                dateText(p['reviewedAt']),
              ),

            if (status == 'Approved')
              detailRow(
                'Balance After',
                money(p['balanceAfterPayment']),
              ),

            if (order != null)
              detailRow(
                'Current Due',
                money(order['balanceDue']),
              ),

            if (status == 'Pending') ...[
              const SizedBox(height: 10),

              if (busy)
                const Center(
                  child: CircularProgressIndicator(),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor:
                              Colors.green.shade800,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () =>
                            reviewPayment(doc.id, true),
                        icon: const Icon(
                          Icons.check_circle,
                        ),
                        label: const Text('Approve'),
                      ),
                    ),

                    const SizedBox(width: 8),

                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red,
                        ),
                        onPressed: () =>
                            reviewPayment(doc.id, false),
                        icon: const Icon(Icons.cancel),
                        label: const Text('Reject'),
                      ),
                    ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }

  // ==========================================
  // PAYMENT DASHBOARD
  // ==========================================

  Widget dashboard(
    List<QueryDocumentSnapshot<Map<String, dynamic>>>
        payments,
    List<QueryDocumentSnapshot<Map<String, dynamic>>>
        orderDocs,
  ) {
    final orders = <String, Map<String, dynamic>>{
      for (final doc in orderDocs)
        doc.id: doc.data(),
    };

    final now = DateTime.now();

    double todayCollection = 0;
    double pendingAmount = 0;
    double approvedAmount = 0;
    double outstanding = 0;

    final staff = <String, String>{};

    for (final doc in payments) {
      final p = doc.data();

      final value = amount(p['amountReceived']);
      final status = text(p['status']);

      if (sameDate(p['createdAt'], now) &&
          ['Pending', 'Approved'].contains(status)) {
        todayCollection += value;
      }

      if (status == 'Pending') {
        pendingAmount += value;
      }

      if (status == 'Approved') {
        approvedAmount += value;
      }

      final staffId = text(p['collectorId']);

      if (staffId.isNotEmpty) {
        staff[staffId] =
            text(p['collectorName'], 'Unknown Staff');
      }
    }

    for (final doc in orderDocs) {
      final order = doc.data();

      if (order['finalBillGenerated'] == true &&
          order['status'] != 'Cancelled') {
        outstanding += amount(order['balanceDue']);
      }
    }

    final filtered = payments.where((doc) {
      final p = doc.data();

      if (selectedStatus != 'All' &&
          text(p['status']) != selectedStatus) {
        return false;
      }

      if (selectedStaff != 'All' &&
          text(p['collectorId']) != selectedStaff) {
        return false;
      }

      if (selectedDate != null &&
          !sameDate(p['createdAt'], selectedDate!)) {
        return false;
      }

      final order = orders[text(p['orderId'])];

      final searchable = [
        p['retailerName'],
        p['shopName'],
        p['retailerMobile'],
        p['collectorName'],
        p['paymentMode'],
        p['orderNumber'],
        order?['invoiceNumber'],
        order?['retailerName'],
        order?['shopName'],
      ].map((v) => text(v)).join(' ').toLowerCase();

      return searchable.contains(
        search.trim().toLowerCase(),
      );
    }).toList();

    // Newest collection always first.

    filtered.sort(
      (a, b) =>
          timeValue(b.data()['createdAt']).compareTo(
        timeValue(a.data()['createdAt']),
      ),
    );

    double filteredTotal = 0;

    for (final doc in filtered) {
      if (doc.data()['status'] != 'Rejected') {
        filteredTotal +=
            amount(doc.data()['amountReceived']);
      }
    }

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [
                navy,
                Color(0xFF164D9A),
              ],
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Column(
            children: [
              Icon(
                Icons.account_balance_wallet,
                color: gold,
                size: 40,
              ),
              SizedBox(height: 8),
              Text(
                'UNIQUE AGENCY',
                style: TextStyle(
                  color: gold,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                'PAYMENT MANAGEMENT',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 5),
              Text(
                'Arsapally, Nizamabad',
                style: TextStyle(
                  color: Colors.white70,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        Row(
          children: [
            Expanded(
              child: summaryCard(
                title: "Today's Collection",
                value: todayCollection,
                icon: Icons.currency_rupee,
                color: Colors.green.shade700,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: summaryCard(
                title: 'Pending Approval',
                value: pendingAmount,
                icon: Icons.pending_actions,
                color: Colors.orange.shade800,
              ),
            ),
          ],
        ),

        const SizedBox(height: 10),

        Row(
          children: [
            Expanded(
              child: summaryCard(
                title: 'Approved Payments',
                value: approvedAmount,
                icon: Icons.verified,
                color: Colors.blue.shade800,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: summaryCard(
                title: 'Total Outstanding',
                value: outstanding,
                icon: Icons.account_balance_wallet,
                color: Colors.red.shade800,
              ),
            ),
          ],
        ),

        const SizedBox(height: 8),

        const Text(
          'Today collection includes Pending and '
          'Approved. Other cards show all records.',
          style: TextStyle(
            color: Colors.grey,
            fontSize: 11,
          ),
        ),

        const SizedBox(height: 18),

        TextField(
          onChanged: (value) =>
              setState(() => search = value),
          decoration: InputDecoration(
            hintText: 'Search bill, retailer or staff',
            prefixIcon: const Icon(Icons.search),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),

        const SizedBox(height: 12),

        DropdownButtonFormField<String>(
          value: selectedStatus,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Payment Status',
            prefixIcon: Icon(Icons.filter_list),
            border: OutlineInputBorder(),
          ),
          items: [
            'All',
            'Pending',
            'Approved',
            'Rejected',
          ].map((value) {
            return DropdownMenuItem<String>(
              value: value,
              child: Text(value),
            );
          }).toList(),
          onChanged: (value) {
            setState(() {
              selectedStatus = value ?? 'All';
            });
          },
        ),

        const SizedBox(height: 12),

        DropdownButtonFormField<String>(
          value: selectedStaff == 'All' ||
                  staff.containsKey(selectedStaff)
              ? selectedStaff
              : 'All',
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Staff Wise Collection',
            prefixIcon: Icon(Icons.people),
            border: OutlineInputBorder(),
          ),
          items: [
            const DropdownMenuItem<String>(
              value: 'All',
              child: Text('All Staff'),
            ),
            ...staff.entries.map((entry) {
              return DropdownMenuItem<String>(
                value: entry.key,
                child: Text(
                  entry.value,
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }),
          ],
          onChanged: (value) {
            setState(() {
              selectedStaff = value ?? 'All';
            });
          },
        ),

        const SizedBox(height: 10),

        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: chooseDate,
                icon: const Icon(Icons.calendar_month),
                label: Text(
                  selectedDate == null
                      ? 'Select Date'
                      : '${selectedDate!.day}/'
                          '${selectedDate!.month}/'
                          '${selectedDate!.year}',
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () {
                setState(() {
                  selectedDate = null;
                  selectedStaff = 'All';
                  selectedStatus = 'All';
                });
              },
              child: const Text('Reset Filters'),
            ),
          ],
        ),

        const SizedBox(height: 12),

        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: navy,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment:
                CrossAxisAlignment.start,
            children: [
              Text(
                'Payment Records: ${filtered.length}',
                style: const TextStyle(
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                'Filtered Collection: '
                '${money(filteredTotal)}',
                style: const TextStyle(
                  color: gold,
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 18),

        const Text(
          'LATEST COLLECTIONS',
          style: TextStyle(
            color: navy,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),

        const SizedBox(height: 10),

        if (filtered.isEmpty)
          const Padding(
            padding: EdgeInsets.all(25),
            child: Center(
              child: Text('No payment records found'),
            ),
          ),

        ...filtered.map(
          (doc) => paymentCard(doc, orders),
        ),
      ],
    );
  }

  // ==========================================
  // MAIN SCREEN
  // ==========================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F5FA),
      appBar: AppBar(
        title: const Text('Payment Management'),
        backgroundColor: navy,
        foregroundColor: Colors.white,
      ),
      body: FutureBuilder<bool>(
        future: adminAccess,
        builder: (context, access) {
          if (access.hasError) {
            return Center(
              child: Text('Error: ${access.error}'),
            );
          }

          if (!access.hasData) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          if (access.data != true) {
            return const Center(
              child: Text('Admin Access Only'),
            );
          }

          return StreamBuilder<
              QuerySnapshot<Map<String, dynamic>>>(
            stream: paymentStream,
            builder: (context, paymentSnapshot) {
              if (paymentSnapshot.hasError) {
                return Center(
                  child: Text(
                    'Payment Error: '
                    '${paymentSnapshot.error}',
                  ),
                );
              }

              if (!paymentSnapshot.hasData) {
                return const Center(
                  child: CircularProgressIndicator(),
                );
              }

              return StreamBuilder<
                  QuerySnapshot<Map<String, dynamic>>>(
                stream: orderStream,
                builder: (context, orderSnapshot) {
                  if (orderSnapshot.hasError) {
                    return Center(
                      child: Text(
                        'Order Error: '
                        '${orderSnapshot.error}',
                      ),
                    );
                  }

                  if (!orderSnapshot.hasData) {
                    return const Center(
                      child: CircularProgressIndicator(),
                    );
                  }

                  return dashboard(
                    paymentSnapshot.data!.docs,
                    orderSnapshot.data!.docs,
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
