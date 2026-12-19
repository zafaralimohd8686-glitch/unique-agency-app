
import 'dart:async';

import 'package:flutter/material.dart';
import 'retailer_bridge_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:video_player/video_player.dart';
import 'package:url_launcher/url_launcher.dart';

import 'main.dart' as existing;
import 'stock_screen.dart';
import 'retailer_screen.dart';
import 'retailer_credit_screen.dart';
import 'order_management_screen.dart';
import 'staff_management_screen.dart';
import 'payment_management_screen.dart';
import 'advertisement_management_screen.dart';
import 'whatsapp_management_screen.dart';
import 'staff_gps_tracking_screen.dart';
import 'reports_screen.dart';
import 'office_invoices.dart';
import 'admin_foreground_alerts.dart';

const Color adminNavy = Color(0xFF08275D);
const Color adminGold = Color(0xFFFFD66B);
const Color adminBackground = Color(0xFFF1F5FC);


Future<void> showAgencyAppUpdates(BuildContext context) async {
  const build = String.fromEnvironment('UA_BUILD_NUMBER', defaultValue: 'Legacy build');
  final downloadPage = Uri.parse('https://github.com/zafaralimohd8686-glitch/unique-agency-app/actions');
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('App Updates'),
      content: const Text('Installed build: $build\n\nOpen the official build page and download the latest approved signed Admin APK.\n\nInstall over your existing app once permanent signing is configured. Do not uninstall or clear app data as part of routine updates. Finish any unsaved work first.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close')),
        ElevatedButton.icon(
          icon: const Icon(Icons.system_update_alt),
          label: const Text('Open Download Page'),
          onPressed: () async {
            try {
              if (!await launchUrl(downloadPage, mode: LaunchMode.externalApplication)) {
                throw Exception('Cannot open browser');
              }
            } catch (_) {
              if (dialogContext.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Unable to open download page. Contact Admin.')));
              }
            }
          },
        ),
      ],
    ),
  );
}

// ==================================================
// PREMIUM ADMIN DASHBOARD
// ==================================================

class AdminDashboard extends StatelessWidget {
  const AdminDashboard({super.key});

  void openScreen(BuildContext context, Widget screen) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => screen),
    );
  }

  Future<void> logout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Logout'),
        content: const Text(
          'Are you sure you want to logout?',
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
            child: const Text('Logout'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await FirebaseAuth.instance.signOut();
    }
  }

  Widget action(
    BuildContext context,
    String title,
    IconData icon,
    Color color,
    Widget screen,
  ) {
    return AdminPremiumAction(
      title: title,
      icon: icon,
      color: color,
      onTap: () => openScreen(context, screen),
    );
  }

  Widget header(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(15, 18, 15, 20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF041631),
            adminNavy,
            Color(0xFF2458A5),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: const BorderRadius.vertical(
          bottom: Radius.circular(26),
        ),
        boxShadow: [
          BoxShadow(
            color: adminNavy.withOpacity(0.25),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFFFFE9A7),
                      Color(0xFFD6A72D),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Image.asset(
                    'admin_app_icon.png',
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.icecream_rounded,
                      color: adminNavy,
                      size: 38,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'UNIQUE AGENCY ADMIN',
                        style: TextStyle(
                          color: adminGold,
                          fontSize: 23,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                    Text(
                      'FMCG Distribution 鈥� Admin',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                      ),
                    ),
                    Text(
                      'Arsapally, Nizamabad',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'App Updates',
                onPressed: () => showAgencyAppUpdates(context),
                icon: const Icon(Icons.system_update_alt, color: adminGold),
              ),
              IconButton(
                tooltip: 'Logout',
                onPressed: () => logout(context),
                icon: const Icon(
                  Icons.logout_rounded,
                  color: adminGold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Text(
            'Welcome Back, Admin',
            style: TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 5),
          const Text(
            'Your Business Control Center',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AdminForegroundAlerts(child: Scaffold(
      backgroundColor: adminBackground,
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            header(context),

            const Padding(
              padding: EdgeInsets.fromLTRB(12, 15, 12, 0),
              child: AdminLiveAdvertisement(),
            ),

            const Padding(
              padding: EdgeInsets.fromLTRB(15, 20, 15, 10),
              child: Text(
                'Live Business Overview',
                style: TextStyle(
                  color: adminNavy,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: AdminLiveCounters(),
            ),

            const Padding(
              padding: EdgeInsets.fromLTRB(15, 22, 15, 12),
              child: Text(
                'Management Services',
                style: TextStyle(
                  color: adminNavy,
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final columns =
                      constraints.maxWidth > 700 ? 4 : 3;

                  return GridView.count(
                    crossAxisCount: columns,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.95,
                    shrinkWrap: true,
                    physics:
                        const NeverScrollableScrollPhysics(),
                    children: [

                      action(
                        context,
                        'Products',
                        Icons.inventory_2_rounded,
                        const Color(0xFF1769E8),
                        const existing.ProductScreen(),
                      ),

                      action(
                        context,
                        'Brands',
                        Icons.business_rounded,
                        const Color(0xFFF49A19),
                        const existing.BrandScreen(),
                      ),

                      action(
                        context,
                        'Stock',
                        Icons.warehouse_rounded,
                        const Color(0xFF159D75),
                        StockScreen(),
                      ),

                      action(
                        context,
                        'Retailers',
                        Icons.people_alt_rounded,
                        const Color(0xFF8963E8),
                        RetailerScreen(),
                      ),

                      action(
                        context,
                        'Retailer Complaints',
                        Icons.support_agent_rounded,
                        const Color(0xFFE27918),
                        const RetailerBridgeScreen(),
                      ),

                      action(
                        context,
                        'Sales Invoices',
                        Icons.shopping_cart_rounded,
                        const Color(0xFFE65C75),
                        const OrderManagementScreen(),
                      ),

                      action(context,'Purchase Invoices',Icons.inventory_2_rounded,const Color(0xFF008B91),const PurchaseInvoicesScreen()),
                      action(context,'Invoice Audit',Icons.history_rounded,const Color(0xFF8755C5),const InvoiceAuditScreen()),
                      action(
                        context,
                        'Payments',
                        Icons.account_balance_wallet_rounded,
                        const Color(0xFF173E80),
                        const PaymentManagementScreen(),
                      ),

                      action(
                        context,
                        'Retailer Credit',
                        Icons.account_balance_wallet_rounded,
                        const Color(0xFFB8860B),
                        const RetailerCreditScreen(),
                      ),

                      action(
                        context,
                        'Staff',
                        Icons.badge_rounded,
                        const Color(0xFF009CC1),
                        const StaffManagementScreen(),
                      ),

                      action(
                        context,
                        'Attendance',
                        Icons.fingerprint_rounded,
                        const Color(0xFF249E91),
                        const existing.AttendanceManagementScreen(),
                      ),

                      action(
                        context,
                        'Leave',
                        Icons.event_available_rounded,
                        const Color(0xFF7955D9),
                        const existing.AttendanceManagementScreen(),
                      ),

                      action(
                        context,
                        'Advertisement',
                        Icons.campaign_rounded,
                        const Color(0xFFD842A2),
                        const AdvertisementManagementScreen(),
                      ),

                      action(
                        context,
                        'Reports',
                        Icons.analytics_rounded,
                        const Color(0xFFE88918),
                        const ReportsScreen(),
                      ),

                      action(
                        context,
                        'Godown GPS',
                        Icons.location_on_rounded,
                        const Color(0xFF4279B9),
                        const existing.AttendanceManagementScreen(),
                      ),

                      action(context, 'WhatsApp Management', Icons.chat_rounded, const Color(0xFF128C7E), const WhatsAppManagementScreen()),

                      // STAFF GPS TRACKING

                      action(
                        context,
                        'Staff GPS Tracking',
                        Icons.gps_fixed_rounded,
                        const Color(0xFF168B55),
                        const StaffGpsTrackingScreen(),
                      ),

                    ],
                  );
                },
              ),
            ),

            const SizedBox(height: 25),

            const Center(
              child: Text(
                'UNIQUE AGENCY ADMIN\nFMCG Distribution System',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: adminNavy,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            const SizedBox(height: 25),
          ],
        ),
      ),
    ));
  }
}

// ==================================================
// PREMIUM 3D ACTION BUTTON
// ==================================================

class AdminPremiumAction extends StatefulWidget {
  final String title;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const AdminPremiumAction({
    super.key,
    required this.title,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  State<AdminPremiumAction> createState() =>
      _AdminPremiumActionState();
}

class _AdminPremiumActionState
    extends State<AdminPremiumAction> {

  bool pressed = false;

  @override
  Widget build(BuildContext context) {
    final darkColor =
        Color.lerp(widget.color, Colors.black, 0.38)!;

    final lightColor =
        Color.lerp(widget.color, Colors.white, 0.25)!;

    return Semantics(
      button: true,
      label: widget.title,
      child: GestureDetector(
        onTapDown: (_) {
          setState(() => pressed = true);
        },
        onTapUp: (_) {
          setState(() => pressed = false);
        },
        onTapCancel: () {
          setState(() => pressed = false);
        },
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          transform: Matrix4.translationValues(
            0,
            pressed ? 5 : 0,
            0,
          ),
          padding: EdgeInsets.only(
            bottom: pressed ? 2 : 7,
          ),
          decoration: BoxDecoration(
            color: darkColor,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: darkColor.withOpacity(0.3),
                blurRadius: pressed ? 3 : 9,
                offset: Offset(0, pressed ? 2 : 6),
              ),
            ],
          ),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  lightColor,
                  widget.color,
                  darkColor,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Colors.white.withOpacity(0.35),
              ),
            ),
            child: Stack(
              children: [
                Positioned(
                  top: 3,
                  left: 5,
                  right: 5,
                  child: Container(
                    height: 30,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.white.withOpacity(0.22),
                          Colors.transparent,
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                      borderRadius:
                          BorderRadius.circular(16),
                    ),
                  ),
                ),

                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(7),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 49,
                            height: 49,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: [
                                  Colors.white.withOpacity(0.4),
                                  Colors.white.withOpacity(0.08),
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              border: Border.all(
                                color: Colors.white30,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black
                                      .withOpacity(0.15),
                                  blurRadius: 5,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Icon(
                              widget.icon,
                              size: 29,
                              color: widget.title == 'Payments'
                                  ? adminGold
                                  : Colors.white,
                            ),
                          ),
                          const SizedBox(height: 9),
                          Text(
                            widget.title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              shadows: [
                                Shadow(
                                  color: Colors.black38,
                                  offset: Offset(0, 1),
                                  blurRadius: 3,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ==================================================
// LIVE BUSINESS COUNTERS
// ==================================================

class AdminLiveCounters extends StatefulWidget {
  const AdminLiveCounters({super.key});

  @override
  State<AdminLiveCounters> createState() =>
      _AdminLiveCountersState();
}

class _AdminLiveCountersState
    extends State<AdminLiveCounters> {

  late final Stream<QuerySnapshot<Map<String, dynamic>>>
      orderStream;

  late final Stream<QuerySnapshot<Map<String, dynamic>>>
      paymentStream;

  Timer? timer;

  @override
  void initState() {
    super.initState();

    final db = FirebaseFirestore.instance;

    orderStream = db.collection('orders').snapshots();

    paymentStream = db
        .collection('payments')
        .where('status', isEqualTo: 'Pending')
        .snapshots();

    timer = Timer.periodic(
      const Duration(minutes: 1),
      (_) {
        if (mounted) setState(() {});
      },
    );
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  bool isToday(dynamic value) {
    if (value is! Timestamp) return false;

    final date = value.toDate().toLocal();
    final now = DateTime.now();

    return date.year == now.year &&
        date.month == now.month &&
        date.day == now.day;
  }

  Widget counter(
    String title,
    String number,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Colors.white,
            Color(0xFFF4F7FF),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: color.withOpacity(0.15),
        ),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.12),
            blurRadius: 9,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              color: color,
              size: 25,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              mainAxisAlignment:
                  MainAxisAlignment.center,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    number,
                    style: TextStyle(
                      color: color,
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                Text(
                  title,
                  maxLines: 2,
                  style: const TextStyle(
                    color: adminNavy,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<
        QuerySnapshot<Map<String, dynamic>>>(
      stream: orderStream,
      builder: (context, orderSnapshot) {

        final orders =
            orderSnapshot.data?.docs ?? [];

        final ready = orderSnapshot.hasData &&
            !orderSnapshot.hasError;

        final today = orders.where((doc) {
          return isToday(doc.data()['createdAt']);
        }).length;

        final pending = orders.where((doc) {
          return doc.data()['status'] == 'Pending';
        }).length;

        final bills = orders.where((doc) {
          final data = doc.data();

          return data['finalBillGenerated'] == true &&
              data['status'] != 'Cancelled';
        }).length;

        return StreamBuilder<
            QuerySnapshot<Map<String, dynamic>>>(
          stream: paymentStream,
          builder: (context, paymentSnapshot) {

            final paymentCount =
                paymentSnapshot.hasData &&
                        !paymentSnapshot.hasError
                    ? paymentSnapshot.data!.docs.length
                        .toString()
                    : '鈥�';

            return Column(
              children: [
                GridView.count(
                  crossAxisCount: 2,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 1.8,
                  shrinkWrap: true,
                  physics:
                      const NeverScrollableScrollPhysics(),
                  children: [
                    counter(
                      "Today's Orders",
                      ready ? today.toString() : '鈥�',
                      Icons.shopping_cart_rounded,
                      const Color(0xFF1769E8),
                    ),
                    counter(
                      'Pending Orders',
                      ready ? pending.toString() : '鈥�',
                      Icons.pending_actions_rounded,
                      const Color(0xFFE58A00),
                    ),
                    counter(
                      'Final Bills',
                      ready ? bills.toString() : '鈥�',
                      Icons.receipt_long_rounded,
                      const Color(0xFF159D75),
                    ),
                    counter(
                      'Pending Payments',
                      paymentCount,
                      Icons.account_balance_wallet_rounded,
                      const Color(0xFF7955D9),
                    ),
                  ],
                ),

                if (orderSnapshot.hasError ||
                    paymentSnapshot.hasError)
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: Text(
                      'Unable to load some live counters.',
                      style: TextStyle(
                        color: Colors.red,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

// ==================================================
// LIVE ADVERTISEMENT BANNER
// ==================================================

class AdminLiveAdvertisement extends StatefulWidget {
  const AdminLiveAdvertisement({super.key});

  @override
  State<AdminLiveAdvertisement> createState() =>
      _AdminLiveAdvertisementState();
}

class _AdminLiveAdvertisementState
    extends State<AdminLiveAdvertisement> {

  late final Stream<
      DocumentSnapshot<Map<String, dynamic>>> adStream;

  Timer? timer;

  @override
  void initState() {
    super.initState();

    adStream = FirebaseFirestore.instance
        .collection('offers')
        .doc('live_announcement')
        .snapshots();

    timer = Timer.periodic(
      const Duration(seconds: 30),
      (_) {
        if (mounted) setState(() {});
      },
    );
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  bool validUrl(String value) {
    final uri = Uri.tryParse(value);

    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty;
  }

  bool isLive(Map<String, dynamic> data) {
    if (data['enabled'] != true) return false;

    final now = DateTime.now();

    final start = data['startAt'];
    final expiry = data['expiryAt'];

    if (start is Timestamp &&
        now.isBefore(start.toDate())) {
      return false;
    }

    if (expiry is Timestamp &&
        !now.isBefore(expiry.toDate())) {
      return false;
    }

    return true;
  }

  Widget textBanner(String title) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Color(0xFF08275D),
            Color(0xFF503A91),
            Color(0xFF2458A5),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.icecream_rounded,
                color: adminGold,
                size: 55,
              ),
              const SizedBox(height: 12),
              Text(
                title.isEmpty
                    ? 'UNIQUE AGENCY'
                    : title,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: adminGold,
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 5),
              const Text(
                'FMCG Distribution 鈥� Nizamabad',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget imageBanner(String url) {
    return Image.network(
      url,
      width: double.infinity,
      height: double.infinity,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) {
        return textBanner('UNIQUE AGENCY');
      },
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;

        return const Center(
          child: CircularProgressIndicator(
            color: adminGold,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<
        DocumentSnapshot<Map<String, dynamic>>>(
      stream: adStream,
      builder: (context, snapshot) {

        final data = snapshot.data?.data() ?? {};

        final live = !snapshot.hasError &&
            isLive(data);

        final type = live
            ? (data['type'] ?? 'text').toString()
            : 'text';

        final title = live
            ? (data['title'] ?? '').toString()
            : 'UNIQUE AGENCY';

        final message = live
            ? (data['message'] ?? '').toString()
            : 'Welcome to Unique Agency 鈥� Arsapally, Nizamabad';

        final mediaUrl =
            (data['mediaUrl'] ?? '').toString();

        final urls = data['imageUrls'] is List
            ? (data['imageUrls'] as List)
                .whereType<String>()
                .where(validUrl)
                .toList()
            : <String>[];

        Widget banner;

        if (type == 'image' && validUrl(mediaUrl)) {
          banner = imageBanner(mediaUrl);

        } else if (
            type == 'video' && validUrl(mediaUrl)) {

          banner = AdminBannerVideo(
            key: ValueKey(mediaUrl),
            url: mediaUrl,
          );

        } else if (
            type == 'slideshow' && urls.isNotEmpty) {

          banner = AdminBannerSlideshow(
            key: ValueKey(urls.join('|')),
            urls: urls,
          );

        } else {
          banner = textBanner(title);
        }

        return Container(
          decoration: BoxDecoration(
            color: adminNavy,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: adminGold,
              width: 2,
            ),
            boxShadow: [
              BoxShadow(
                color: adminNavy.withOpacity(0.25),
                blurRadius: 13,
                offset: const Offset(0, 7),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Column(
              children: [
                SizedBox(
                  height: 220,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      banner,

                      Positioned(
                        top: 10,
                        left: 10,
                        child: Container(
                          padding:
                              const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: adminGold,
                            borderRadius:
                                BorderRadius.circular(20),
                          ),
                          child: Text(
                            live
                                ? 'LIVE ADVERTISEMENT'
                                : 'WELCOME',
                            style: const TextStyle(
                              color: adminNavy,
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                Container(
                  height: 38,
                  width: double.infinity,
                  color: adminGold,
                  child: Row(
                    children: [
                      const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 10,
                        ),
                        child: Icon(
                          Icons.campaign_rounded,
                          color: adminNavy,
                          size: 22,
                        ),
                      ),
                      Expanded(
                        child: AdminScrollingText(
                          key: ValueKey(message),
                          message: message.isEmpty
                              ? 'UNIQUE AGENCY'
                              : message,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ==================================================
// ANIMATED SCROLLING TEXT
// ==================================================

class AdminScrollingText extends StatefulWidget {
  final String message;

  const AdminScrollingText({
    super.key,
    required this.message,
  });

  @override
  State<AdminScrollingText> createState() =>
      _AdminScrollingTextState();
}

class _AdminScrollingTextState
    extends State<AdminScrollingText>
    with SingleTickerProviderStateMixin {

  late final AnimationController controller;

  static const TextStyle messageStyle = TextStyle(
    color: adminNavy,
    fontSize: 14,
    fontWeight: FontWeight.w800,
  );

  @override
  void initState() {
    super.initState();

    final seconds =
        (widget.message.length * 0.16 + 6)
            .clamp(8, 90)
            .toInt();

    controller = AnimationController(
      vsync: this,
      duration: Duration(seconds: seconds),
    )..repeat();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {

        final painter = TextPainter(
          text: TextSpan(
            text: widget.message,
            style: messageStyle,
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();

        final textWidth = painter.width + 20;
        painter.dispose();

        return ClipRect(
          child: AnimatedBuilder(
            animation: controller,
            builder: (context, child) {

              final distance =
                  constraints.maxWidth + textWidth;

              final left = constraints.maxWidth -
                  distance * controller.value;

              return Stack(
                children: [
                  Positioned(
                    left: left,
                    top: 0,
                    bottom: 0,
                    width: textWidth,
                    child: child!,
                  ),
                ],
              );
            },
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                widget.message,
                maxLines: 1,
                softWrap: false,
                style: messageStyle,
              ),
            ),
          ),
        );
      },
    );
  }
}

// ==================================================
// AUTOMATIC PHOTO SLIDESHOW
// ==================================================

class AdminBannerSlideshow extends StatefulWidget {
  final List<String> urls;

  const AdminBannerSlideshow({
    super.key,
    required this.urls,
  });

  @override
  State<AdminBannerSlideshow> createState() =>
      _AdminBannerSlideshowState();
}

class _AdminBannerSlideshowState
    extends State<AdminBannerSlideshow> {

  int current = 0;
  Timer? timer;

  @override
  void initState() {
    super.initState();

    timer = Timer.periodic(
      const Duration(seconds: 5),
      (_) {
        if (!mounted || widget.urls.isEmpty) return;

        setState(() {
          current =
              (current + 1) % widget.urls.length;
        });
      },
    );
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.urls.isEmpty) {
      return const Center(
        child: Text(
          'No advertisement images',
          style: TextStyle(color: Colors.white),
        ),
      );
    }

    final url = widget.urls[current];

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 650),
      child: SizedBox.expand(
        key: ValueKey(url),
        child: Image.network(
          url,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) {
            return const Center(
              child: Icon(
                Icons.broken_image_rounded,
                color: adminGold,
                size: 45,
              ),
            );
          },
        ),
      ),
    );
  }
}

// ==================================================
// AUTO PLAY VIDEO ADVERTISEMENT
// ==================================================

class AdminBannerVideo extends StatefulWidget {
  final String url;

  const AdminBannerVideo({
    super.key,
    required this.url,
  });

  @override
  State<AdminBannerVideo> createState() =>
      _AdminBannerVideoState();
}

class _AdminBannerVideoState
    extends State<AdminBannerVideo>
    with WidgetsBindingObserver {

  VideoPlayerController? controller;

  bool ready = false;
  bool failed = false;
  bool muted = true;
  bool manuallyPaused = false;
  bool appActive = true;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    initializeVideo();
  }

  Future<void> initializeVideo() async {
    try {
      final player =
          VideoPlayerController.networkUrl(
        Uri.parse(widget.url),
      );

      controller = player;

      await player.initialize();

      if (!mounted) return;

      await player.setLooping(true);
      await player.setVolume(0);

      if (!mounted) return;

      if (appActive) {
        await player.play();
      }

      if (!mounted) return;

      setState(() => ready = true);

    } catch (e) {
      if (!mounted) return;

      setState(() => failed = true);
    }
  }

  @override
  void didChangeAppLifecycleState(
    AppLifecycleState state,
  ) {
    appActive = state == AppLifecycleState.resumed;

    final player = controller;

    if (player == null ||
        !player.value.isInitialized) {
      return;
    }

    if (appActive && !manuallyPaused) {
      player.play();
    } else {
      player.pause();
    }
  }

  Future<void> toggleSound() async {
    final player = controller;

    if (player == null || !ready) return;

    final nextMuted = !muted;

    await player.setVolume(nextMuted ? 0 : 1);

    if (!mounted) return;

    setState(() => muted = nextMuted);
  }

  Future<void> togglePlayback() async {
    final player = controller;

    if (player == null || !ready) return;

    if (player.value.isPlaying) {
      await player.pause();
      manuallyPaused = true;
    } else {
      await player.play();
      manuallyPaused = false;
    }

    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = controller;

    if (failed) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.video_library_rounded,
              color: adminGold,
              size: 45,
            ),
            SizedBox(height: 10),
            Text(
              'Video unavailable',
              style: TextStyle(color: Colors.white),
            ),
          ],
        ),
      );
    }

    if (!ready || player == null) {
      return const Center(
        child: CircularProgressIndicator(
          color: adminGold,
        ),
      );
    }

    final routeVisible =
        ModalRoute.of(context)?.isCurrent ?? true;

    if (!routeVisible && player.value.isPlaying) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) player.pause();
      });
    } else if (
        routeVisible &&
        appActive &&
        !manuallyPaused &&
        !player.value.isPlaying) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) player.play();
      });
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        Center(
          child: AspectRatio(
            aspectRatio: player.value.aspectRatio,
            child: VideoPlayer(player),
          ),
        ),

        Positioned(
          bottom: 8,
          right: 8,
          child: Row(
            children: [
              Container(
                decoration: const BoxDecoration(
                  color: Colors.black54,
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  onPressed: togglePlayback,
                  icon: Icon(
                    player.value.isPlaying
                        ? Icons.pause
                        : Icons.play_arrow,
                    color: Colors.white,
                  ),
                ),
              ),

              const SizedBox(width: 7),

              Container(
                decoration: const BoxDecoration(
                  color: Colors.black54,
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  onPressed: toggleSound,
                  icon: Icon(
                    muted
                        ? Icons.volume_off
                        : Icons.volume_up,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
