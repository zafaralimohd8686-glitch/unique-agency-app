
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';

const Color creditNavy = Color(0xFF08275D);
const Color creditGold = Color(0xFFFFD66B);

String creditText(dynamic value, [String fallback = '']) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? fallback : text;
}

String creditMoney(int paise) {
  return '₹${(paise / 100).toStringAsFixed(2)}';
}

int? creditPaise(dynamic value) {
  final amount = value is num
      ? value.toDouble()
      : double.tryParse(value?.toString() ?? '');

  if (amount == null || !amount.isFinite || amount < 0) {
    return null;
  }

  return (amount * 100).round();
}

String creditDate(dynamic value) {
  if (value is! Timestamp) return 'Not available';

  final d = value.toDate().toLocal();

  return '${d.day}/${d.month}/${d.year}';
}

String creditPhone(dynamic value) {
  String phone = creditText(value)
      .replaceAll(RegExp(r'[\s()+-]'), '');

  if (phone.length == 10) {
    phone = '91$phone';
  } else if (
      phone.length == 11 &&
      phone.startsWith('0')) {
    phone = '91${phone.substring(1)}';
  }

  if (!RegExp(r'^91[6-9][0-9]{9}$')
      .hasMatch(phone)) {
    return '';
  }

  return phone;
}

// ================================================
// RETAILER ACCOUNT MODEL
// ================================================

class RetailerCreditAccount {
  final String id;

  String name;
  String shopName;
  String mobile;
  String address;

  bool contactVerified;

  int total = 0;
  int paid = 0;
  int due = 0;
  int invalidBills = 0;

  final List<Map<String, dynamic>> bills = [];

  RetailerCreditAccount({
    required this.id,
    required this.name,
    required this.shopName,
    required this.mobile,
    required this.address,
    this.contactVerified = true,
  });

  void addBill(Map<String, dynamic> data) {
    bills.add(data);

    final billTotal = creditPaise(data['totalAmount']);
    final billPaid = creditPaise(data['amountPaid']);
    final billDue = creditPaise(data['balanceDue']);

    if (billTotal == null ||
        billPaid == null ||
        billDue == null ||
        billPaid > billTotal ||
        (billTotal - billPaid - billDue).abs() > 1) {
      invalidBills++;
      return;
    }

    total += billTotal;
    paid += billPaid;
    due += billDue;
  }
}

// ================================================
// RETAILER CREDIT SCREEN
// ================================================

class RetailerCreditScreen extends StatefulWidget {
  const RetailerCreditScreen({super.key});

  @override
  State<RetailerCreditScreen> createState() =>
      _RetailerCreditScreenState();
}

class _RetailerCreditScreenState
    extends State<RetailerCreditScreen> {

  final db = FirebaseFirestore.instance;

  final searchController = TextEditingController();

  String search = '';

  String selectedFilter = 'Outstanding';

  bool reminderLoading = false;

  String? adminUid;

  Stream<DocumentSnapshot<Map<String, dynamic>>>?
      adminStream;

  late Stream<QuerySnapshot<Map<String, dynamic>>>
      orderStream;

  late Stream<QuerySnapshot<Map<String, dynamic>>>
      retailerStream;

  @override
  void initState() {
    super.initState();

    adminUid = FirebaseAuth.instance.currentUser?.uid;

    if (adminUid != null) {
      adminStream = db
          .collection('users')
          .doc(adminUid)
          .snapshots(includeMetadataChanges: true);
    }

    orderStream = db
        .collection('orders')
        .where('finalBillGenerated', isEqualTo: true)
        .snapshots(includeMetadataChanges: true);

    retailerStream = db
        .collection('retailers')
        .snapshots(includeMetadataChanges: true);
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  bool verified(SnapshotMetadata metadata) {
    return !metadata.isFromCache &&
        !metadata.hasPendingWrites;
  }

  void notify(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> verifyAdmin() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;

    if (uid == null || uid != adminUid) {
      throw Exception('Please login again');
    }

    final admin = await db
        .collection('users')
        .doc(uid)
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 15));

    final data = admin.data();

    if (!verified(admin.metadata) ||
        data == null ||
        data['active'] != true ||
        data['role'] != 'admin' ||
        FirebaseAuth.instance.currentUser?.uid != uid) {
      throw Exception('Admin access required');
    }
  }

  RetailerCreditAccount accountFromRetailer(
    String id,
    Map<String, dynamic> data,
  ) {
    return RetailerCreditAccount(
      id: id,
      name: creditText(
        data['name'] ?? data['retailerName'],
        'Retailer',
      ),
      shopName: creditText(
        data['shopName'] ?? data['businessName'],
        'Retailer Shop',
      ),
      mobile: creditText(
        data['mobile'] ??
            data['phone'] ??
            data['mobileNumber'],
      ),
      address: creditText(data['address']),
    );
  }

  bool validFinalBill(Map<String, dynamic> data) {
    return data['finalBillGenerated'] == true &&
        data['status'] != 'Cancelled';
  }

  // ================================================
  // CALCULATE SHOP-WISE CREDIT
  // ================================================

  List<RetailerCreditAccount> calculateAccounts(
    List<QueryDocumentSnapshot<Map<String, dynamic>>>
        retailers,
    List<QueryDocumentSnapshot<Map<String, dynamic>>>
        orders,
  ) {
    final accounts = <String, RetailerCreditAccount>{};

    for (final retailer in retailers) {
      accounts[retailer.id] = accountFromRetailer(
        retailer.id,
        retailer.data(),
      );
    }

    for (final order in orders) {
      final data = order.data();

      if (!validFinalBill(data)) continue;

      final retailerId = creditText(data['retailerId']);

      final key = retailerId.isEmpty
          ? 'missing-${order.id}'
          : retailerId;

      final account = accounts.putIfAbsent(
        key,
        () => RetailerCreditAccount(
          id: key,
          name: creditText(
            data['retailerName'],
            'Unknown Retailer',
          ),
          shopName: creditText(
            data['shopName'],
            'Unlinked Retailer',
          ),
          mobile: creditText(data['retailerMobile']),
          address: creditText(data['retailerAddress']),
          contactVerified: false,
        ),
      );

      account.addBill({
        ...data,
        'documentId': order.id,
      });
    }

    final list = accounts.values.toList();

    for (final account in list) {
      account.bills.sort((a, b) {
        final x = a['createdAt'];
        final y = b['createdAt'];

        if (x is Timestamp && y is Timestamp) {
          return y.compareTo(x);
        }

        return 0;
      });
    }

    list.sort((a, b) {
      final comparison = b.due.compareTo(a.due);

      if (comparison != 0) return comparison;

      return a.shopName
          .toLowerCase()
          .compareTo(b.shopName.toLowerCase());
    });

    return list;
  }

  // ================================================
  // FRESH SERVER CREDIT FOR PAYMENT REMINDER
  // ================================================

  Future<RetailerCreditAccount> loadLatestAccount(
    String retailerId,
  ) async {
    await verifyAdmin();

    final retailer = await db
        .collection('retailers')
        .doc(retailerId)
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 15));

    if (!retailer.exists ||
        retailer.data() == null ||
        !verified(retailer.metadata)) {
      throw Exception('Retailer record not verified');
    }

    final account = accountFromRetailer(
      retailerId,
      retailer.data()!,
    );

    final orders = await db
        .collection('orders')
        .where('retailerId', isEqualTo: retailerId)
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 15));

    if (!verified(orders.metadata)) {
      throw Exception('Payment balance not verified');
    }

    for (final doc in orders.docs) {
      final data = doc.data();

      if (validFinalBill(data)) {
        account.addBill({
          ...data,
          'documentId': doc.id,
        });
      }
    }

    if (account.invalidBills > 0) {
      throw Exception(
        'Some bill amounts are inconsistent. '
        'Please review the account first.',
      );
    }

    if (account.due <= 0) {
      throw Exception('No outstanding balance');
    }

    await verifyAdmin();

    return account;
  }

  // ================================================
  // PAYMENT REMINDER MESSAGE
  // ================================================

  String reminderMessage(
    RetailerCreditAccount account,
  ) {
    return 'UNIQUE AGENCY\n'
        'PAYMENT REMINDER\n\n'
        'Dear ${account.shopName},\n\n'
        'Retailer: ${account.name}\n'
        'Statement Date: '
        '${creditDate(Timestamp.now())}\n\n'
        'Total Bill Amount: '
        '${creditMoney(account.total)}\n'
        'Payment Received: '
        '${creditMoney(account.paid)}\n'
        'Outstanding Balance: '
        '${creditMoney(account.due)}\n\n'
        'Kindly clear your outstanding payment '
        'at the earliest.\n\n'
        'Thank you for your cooperation.\n\n'
        'UNIQUE AGENCY\n'
        'Arsapally, Nizamabad.';
  }

  // ================================================
  // WHATSAPP AND SMS REMINDERS
  // ================================================

  Future<void> sendReminder(
    RetailerCreditAccount shownAccount,
    String method,
  ) async {
    if (reminderLoading) return;

    if (!shownAccount.contactVerified) {
      notify('Retailer contact is not verified');
      return;
    }

    setState(() => reminderLoading = true);

    try {
      final account = await loadLatestAccount(
        shownAccount.id,
      );

      final phone = creditPhone(account.mobile);

      if (phone.isEmpty && method != 'copy') {
        throw Exception(
          'Please update the retailer mobile number',
        );
      }

      if (!mounted) return;

      final message = reminderMessage(account);

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text(
            'Confirm Payment Reminder',
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Mobile: ${account.mobile}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Divider(),
                SelectableText(message),
                const SizedBox(height: 12),
                const Text(
                  'Please check the amount and '
                  'recipient before continuing.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, false),
              child: const Text('CANCEL'),
            ),
            ElevatedButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, true),
              child: Text(
                method == 'copy'
                    ? 'COPY'
                    : method == 'sms'
                        ? 'OPEN SMS'
                        : 'OPEN WHATSAPP',
              ),
            ),
          ],
        ),
      );

      if (confirmed != true || !mounted) return;

      // Recheck in case a payment was approved
      // while the reminder preview was open.

      final latest = await loadLatestAccount(
        shownAccount.id,
      );

      if (latest.total != account.total ||
          latest.paid != account.paid ||
          latest.due != account.due ||
          latest.mobile != account.mobile ||
          latest.shopName != account.shopName ||
          latest.name != account.name) {
        notify(
          'Account details changed. '
          'Please open the reminder again.',
        );
        return;
      }

      if (!mounted) return;

      if (method == 'copy') {
        await Clipboard.setData(
          ClipboardData(text: message),
        );

        notify('Reminder message copied');
        return;
      }

      Uri uri;

      if (method == 'sms') {
        uri = Uri(
          scheme: 'sms',
          path: '+$phone',
          query: 'body=${Uri.encodeComponent(message)}',
        );
      } else {
        uri = Uri.https(
          'wa.me',
          '/$phone',
          {'text': message},
        );
      }

      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!opened) {
        throw Exception(
          'Unable to open messaging application',
        );
      }

      notify(
        'Reminder prepared. '
        'Press Send in your messaging app.',
      );

    } catch (e) {
      notify(e.toString());
    } finally {
      if (mounted) {
        setState(() => reminderLoading = false);
      }
    }
  }

  // ================================================
  // SUMMARY CARD
  // ================================================

  Widget summaryCard(
    String title,
    int amount,
    Color color,
    IconData icon,
  ) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 27),
            const SizedBox(height: 9),
            Text(
              title,
              style: const TextStyle(
                fontSize: 12,
                color: Colors.blueGrey,
              ),
            ),
            const SizedBox(height: 5),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                creditMoney(amount),
                style: TextStyle(
                  color: color,
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget amountRow(
    String label,
    String amount,
    Color color,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: 5,
      ),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              amount,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ================================================
  // RETAILER BILL HISTORY
  // ================================================

  Future<void> showBillHistory(
    RetailerCreditAccount account,
  ) async {
    try {
      await verifyAdmin();

      if (!mounted) return;

      if (!account.contactVerified) {
        notify('Please review the unlinked retailer');
        return;
      }

      final retailer = await db
          .collection('retailers')
          .doc(account.id)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 15));

      final snapshot = await db
          .collection('orders')
          .where(
            'retailerId',
            isEqualTo: account.id,
          )
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 15));

      if (!verified(snapshot.metadata) ||
          !verified(retailer.metadata) ||
          retailer.data() == null) {
        throw Exception('Account not verified');
      }

      final latest = accountFromRetailer(
        account.id,
        retailer.data()!,
      );

      for (final doc in snapshot.docs) {
        final data = doc.data();

        if (validFinalBill(data)) {
          latest.addBill(data);
        }
      }

      latest.bills.sort((a, b) {
        final x = a['createdAt'];
        final y = b['createdAt'];

        if (x is Timestamp && y is Timestamp) {
          return y.compareTo(x);
        }

        return 0;
      });

      await verifyAdmin();

      if (!mounted) return;

      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(latest.shopName),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Invoice History',
                    style: TextStyle(
                      color: creditNavy,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),

                  if (latest.invalidBills > 0)
                    const Text(
                      'Some bill amounts need review.',
                      style: TextStyle(color: Colors.red),
                    ),

                  if (latest.bills.isEmpty)
                    const Text('No final bills found'),

                  ...latest.bills.map((bill) {
                    final total = creditPaise(
                      bill['totalAmount'],
                    );

                    final paid = creditPaise(
                      bill['amountPaid'],
                    );

                    final due = creditPaise(
                      bill['balanceDue'],
                    );

                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment:
                              CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Invoice: ${creditText(
                                bill['invoiceNumber'],
                                creditText(
                                  bill['orderNumber'],
                                  'Not available',
                                ),
                              )}',
                              style: const TextStyle(
                                fontWeight:
                                    FontWeight.bold,
                              ),
                            ),
                            Text(
                              'Date: ${creditDate(
                                bill['createdAt'],
                              )}',
                            ),
                            const Divider(),
                            Text(
                              'Bill: ${total == null
                                  ? 'Invalid amount'
                                  : creditMoney(total)}',
                            ),
                            Text(
                              'Paid: ${paid == null
                                  ? 'Invalid amount'
                                  : creditMoney(paid)}',
                            ),
                            Text(
                              'Balance: ${due == null
                                  ? 'Invalid amount'
                                  : creditMoney(due)}',
                              style: TextStyle(
                                fontWeight:
                                    FontWeight.bold,
                                color: (due ?? 1) > 0
                                    ? Colors.red
                                    : Colors.green,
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
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext),
              child: const Text('CLOSE'),
            ),
          ],
        ),
      );

    } catch (e) {
      notify(e.toString());
    }
  }

  // ================================================
  // INDIVIDUAL RETAILER CREDIT CARD
  // ================================================

  Widget retailerCard(
    RetailerCreditAccount account,
  ) {
    final color = account.due > 0
        ? Colors.red.shade700
        : Colors.green.shade700;

    final canRemind =
        account.due > 0 &&
        account.invalidBills == 0 &&
        account.contactVerified &&
        !reminderLoading;

    return Card(
      elevation: 3,
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor:
                      creditNavy.withOpacity(0.1),
                  child: const Icon(
                    Icons.storefront_rounded,
                    color: creditNavy,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      Text(
                        account.shopName,
                        style: const TextStyle(
                          color: creditNavy,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(account.name),
                      Text(account.mobile),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 8),

            if (account.address.isNotEmpty)
              Text(
                account.address,
                style: const TextStyle(
                  color: Colors.blueGrey,
                ),
              ),

            const Divider(),

            amountRow(
              'Total Bill Amount',
              creditMoney(account.total),
              creditNavy,
            ),

            amountRow(
              'Payment Received',
              creditMoney(account.paid),
              Colors.green.shade700,
            ),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withOpacity(0.08),
                borderRadius:
                    BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Text(
                    'Outstanding Balance',
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    creditMoney(account.due),
                    style: TextStyle(
                      color: color,
                      fontSize: 27,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 10),

            Text(
              'Final Bills: ${account.bills.length}',
            ),

            if (account.invalidBills > 0)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Account incomplete: review '
                  'inconsistent bill amounts.',
                  style: TextStyle(
                    color: Colors.red,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),

            if (!account.contactVerified)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Retailer record missing. '
                  'Reminders disabled.',
                  style: TextStyle(
                    color: Colors.orange,
                  ),
                ),
              ),

            const SizedBox(height: 12),

            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: account.contactVerified
                    ? () => showBillHistory(account)
                    : null,
                icon: const Icon(Icons.receipt_long),
                label: const Text('VIEW BILL HISTORY'),
              ),
            ),

            if (canRemind) ...[
              const SizedBox(height: 6),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () =>
                      sendReminder(account, 'whatsapp'),
                  icon: const Icon(
                    Icons.chat_rounded,
                  ),
                  label: const Text(
                    'WHATSAPP REMINDER',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        const Color(0xFF128C4A),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.all(13),
                  ),
                ),
              ),

              const SizedBox(height: 6),

              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () =>
                          sendReminder(account, 'sms'),
                      icon: const Icon(Icons.sms),
                      label: const Text('SMS'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: creditNavy,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          sendReminder(account, 'copy'),
                      icon: const Icon(Icons.copy),
                      label: const Text('COPY'),
                    ),
                  ),
                ],
              ),
            ] else if (
                account.due == 0 &&
                account.invalidBills == 0 &&
                account.bills.isNotEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(8),
                  child: Text(
                    'PAYMENT CLEARED',
                    style: TextStyle(
                      color: Colors.green,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ================================================
  // OFFLINE PROTECTION
  // ================================================

  Widget offlineScreen() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 65,
              color: Colors.orange,
            ),
            SizedBox(height: 15),
            Text(
              'Waiting for Firebase verification',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: creditNavy,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
            SizedBox(height: 10),
            Text(
              'Turn ON internet to verify '
              'the latest retailer credit balances.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  // ================================================
  // CREDIT DASHBOARD
  // ================================================

  Widget creditDashboard() {
    return StreamBuilder<
        QuerySnapshot<Map<String, dynamic>>>(
      stream: retailerStream,
      builder: (context, retailerSnapshot) {
        if (retailerSnapshot.hasError) {
          return Center(
            child: Text(
              'Retailer error: '
              '${retailerSnapshot.error}',
            ),
          );
        }

        if (!retailerSnapshot.hasData) {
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
                  'Credit error: ${orderSnapshot.error}',
                ),
              );
            }

            if (!orderSnapshot.hasData) {
              return const Center(
                child: CircularProgressIndicator(),
              );
            }

            if (!verified(
                  retailerSnapshot.data!.metadata,
                ) ||
                !verified(
                  orderSnapshot.data!.metadata,
                )) {
              return offlineScreen();
            }

            final accounts = calculateAccounts(
              retailerSnapshot.data!.docs,
              orderSnapshot.data!.docs,
            );

            int total = 0;
            int paid = 0;
            int due = 0;
            int creditRetailers = 0;
            int invalidBills = 0;

            for (final account in accounts) {
              total += account.total;
              paid += account.paid;
              due += account.due;
              invalidBills += account.invalidBills;

              if (account.due > 0) {
                creditRetailers++;
              }
            }

            final filtered = accounts.where((account) {
              final matchesSearch =
                  account.shopName
                      .toLowerCase()
                      .contains(search) ||
                  account.name
                      .toLowerCase()
                      .contains(search) ||
                  account.mobile.contains(search);

              if (!matchesSearch) return false;

              if (selectedFilter == 'Outstanding') {
                return account.due > 0 ||
                    account.invalidBills > 0;
              }

              if (selectedFilter == 'Cleared') {
                return account.due == 0 &&
                    account.invalidBills == 0 &&
                    account.bills.isNotEmpty;
              }

              return true;
            }).toList();

            return ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        creditNavy,
                        Color(0xFF2458A5),
                      ],
                    ),
                    borderRadius:
                        BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'UNIQUE AGENCY',
                        style: TextStyle(
                          color: creditGold,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Total Outstanding Credit',
                        style: TextStyle(
                          color: Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          creditMoney(due),
                          style: const TextStyle(
                            color: creditGold,
                            fontSize: 33,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '$creditRetailers accounts '
                        'with recorded outstanding credit',
                        style: const TextStyle(
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                if (invalidBills > 0)
                  Card(
                    color: Colors.orange.shade100,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        '$invalidBills inconsistent bills '
                        'excluded from totals. '
                        'Please review the accounts.',
                      ),
                    ),
                  ),

                Row(
                  children: [
                    Expanded(
                      child: summaryCard(
                        'Total Final Bills',
                        total,
                        Colors.blue.shade800,
                        Icons.receipt_long,
                      ),
                    ),
                    Expanded(
                      child: summaryCard(
                        'Payment Received',
                        paid,
                        Colors.green.shade700,
                        Icons.payments_rounded,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                const Text(
                  'Only final invoices and recorded '
                  'approved payments are included.',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.blueGrey,
                  ),
                ),

                const SizedBox(height: 15),

                TextField(
                  controller: searchController,
                  onChanged: (value) {
                    setState(() {
                      search = value
                          .trim()
                          .toLowerCase();
                    });
                  },
                  decoration: InputDecoration(
                    hintText:
                        'Search shop, retailer or mobile',
                    prefixIcon:
                        const Icon(Icons.search),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius:
                          BorderRadius.circular(12),
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                DropdownButtonFormField<String>(
                  value: selectedFilter,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Filter Accounts',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'Outstanding',
                      child: Text(
                        'Outstanding Credit',
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'All',
                      child: Text('All Retailers'),
                    ),
                    DropdownMenuItem(
                      value: 'Cleared',
                      child: Text('Payment Cleared'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() {
                        selectedFilter = value;
                      });
                    }
                  },
                ),

                const SizedBox(height: 16),

                Text(
                  '${filtered.length} Retailer Accounts',
                  style: const TextStyle(
                    color: creditNavy,
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                  ),
                ),

                const SizedBox(height: 12),

                if (filtered.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(30),
                    child: Center(
                      child: Text(
                        'No matching credit accounts',
                      ),
                    ),
                  ),

                ...filtered.map(retailerCard),

                const SizedBox(height: 20),

                const Center(
                  child: Text(
                    'UNIQUE AGENCY • NIZAMABAD',
                    style: TextStyle(
                      color: Colors.blueGrey,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                ),

                const SizedBox(height: 20),
              ],
            );
          },
        );
      },
    );
  }

  // ================================================
  // ADMIN ACCESS
  // ================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEDF2FA),
      appBar: AppBar(
        backgroundColor: creditNavy,
        foregroundColor: Colors.white,
        title: const Text('Retailer Credit'),
        actions: [
          if (reminderLoading)
            const Padding(
              padding: EdgeInsets.all(15),
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
            ),
        ],
      ),
      body: StreamBuilder<User?>(
        stream:
            FirebaseAuth.instance.authStateChanges(),
        builder: (context, authSnapshot) {
          final user = FirebaseAuth.instance.currentUser;

          if (user == null || user.uid != adminUid) {
            return const Center(
              child: Text('Please login again'),
            );
          }

          return StreamBuilder<
              DocumentSnapshot<Map<String, dynamic>>>(
            stream: adminStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Center(
                  child: Text(
                    'Unable to verify Admin access',
                  ),
                );
              }

              if (!snapshot.hasData) {
                return const Center(
                  child: CircularProgressIndicator(),
                );
              }

              final data = snapshot.data!.data();

              if (data == null ||
                  data['active'] != true ||
                  data['role'] != 'admin') {
                return const Center(
                  child: Text('Admin access only'),
                );
              }

              if (!verified(
                snapshot.data!.metadata,
              )) {
                return offlineScreen();
              }

              return creditDashboard();
            },
          );
        },
      ),
    );
  }
}

