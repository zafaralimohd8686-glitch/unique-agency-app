
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';

import 'stock_screen.dart';
import 'retailer_screen.dart';
import 'order_management_screen.dart';
import 'staff_management_screen.dart';
import 'payment_management_screen.dart';

const String cloudinaryCloudName = 'uq1xlf3j';
const String cloudinaryUploadPreset = 'unique_agency_products';

const List<double> marginOptions = [
  10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20,
  21, 22, 23, 24, 25, 26, 27, 28, 29, 30,
];

const Color primaryBlue = Color(0xFF1769E8);
const Color darkBlue = Color(0xFF0846A8);
const Color orangeColor = Color(0xFFFF8A00);
const Color pageBackground = Color(0xFFF4F7FC);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(const UniqueAgencyApp());
}

class UniqueAgencyApp extends StatelessWidget {
  const UniqueAgencyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Unique Agency FMCG',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: primaryBlue,
          primary: primaryBlue,
          secondary: orangeColor,
          surface: Colors.white,
        ),
        scaffoldBackgroundColor: pageBackground,
        appBarTheme: const AppBarTheme(
          backgroundColor: primaryBlue,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: false,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: primaryBlue,
            foregroundColor: Colors.white,
            elevation: 3,
            padding: const EdgeInsets.symmetric(
              horizontal: 22,
              vertical: 14,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF7F9FE),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(
              color: Color(0xFFDCE5F2),
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(
              color: primaryBlue,
              width: 1.5,
            ),
          ),
        ),
      ),
      home: const AuthCheck(),
    );
  }
}

// AUTH CHECK

class AuthCheck extends StatelessWidget {
  const AuthCheck({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        if (authSnapshot.connectionState == ConnectionState.waiting) {
          return const LoadingScreen();
        }

        final user = authSnapshot.data;

        if (user == null) {
          return const PhoneLoginScreen();
        }

        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .snapshots(),
          builder: (context, userSnapshot) {
            if (userSnapshot.connectionState == ConnectionState.waiting) {
              return const LoadingScreen();
            }

            if (userSnapshot.hasError) {
              return ErrorScreen(
                message: userSnapshot.error.toString(),
              );
            }

            if (!userSnapshot.hasData || !userSnapshot.data!.exists) {
              return const AccessDeniedScreen();
            }

            final data = userSnapshot.data!.data()!;
            final active = data['active'] == true;
            final role = (data['role'] ?? '').toString();

            if (!active || role != 'admin') {
              return const AccessDeniedScreen();
            }

            return const RoleDashboard();
          },
        );
      },
    );
  }
}

class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: CircularProgressIndicator(color: primaryBlue),
      ),
    );
  }
}

class ErrorScreen extends StatelessWidget {
  final String message;

  const ErrorScreen({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text('Error: $message'),
        ),
      ),
    );
  }
}

class AccessDeniedScreen extends StatelessWidget {
  const AccessDeniedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Access Denied')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock, size: 60, color: Colors.red),
              const SizedBox(height: 15),
              const Text(
                'Your account is not authorised as Admin.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () => FirebaseAuth.instance.signOut(),
                child: const Text('Logout'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ADMIN LOGIN

class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  final phoneController = TextEditingController(text: '8686999094');
  final passwordController = TextEditingController();

  bool loading = false;
  bool hidePassword = true;
  String? errorMessage;

  @override
  void dispose() {
    phoneController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Future<void> login() async {
    final phone = phoneController.text.trim();
    final password = passwordController.text;

    if (phone != '8686999094') {
      setState(() => errorMessage = 'Invalid Admin Mobile Number.');
      return;
    }

    if (password.isEmpty) {
      setState(() => errorMessage = 'Please enter your password.');
      return;
    }

    setState(() {
      loading = true;
      errorMessage = null;
    });

    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: 'admin8686999094@uniqueagency.app',
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        errorMessage = e.message ?? 'Login failed.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        errorMessage = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [darkBlue, primaryBlue, Color(0xFF65ACFF)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Container(
              padding: const EdgeInsets.all(25),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(25),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 25,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [darkBlue, primaryBlue],
                      ),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: const Icon(
                      Icons.storefront_rounded,
                      size: 55,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'UNIQUE AGENCY',
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.bold,
                      color: darkBlue,
                    ),
                  ),
                  const Text(
                    'FMCG Distribution Admin',
                    style: TextStyle(color: Colors.black54),
                  ),
                  const SizedBox(height: 30),
                  TextField(
                    controller: phoneController,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Admin Mobile Number',
                      prefixIcon: Icon(Icons.phone),
                    ),
                  ),
                  const SizedBox(height: 15),
                  TextField(
                    controller: passwordController,
                    obscureText: hidePassword,
                    decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon: const Icon(Icons.lock),
                      suffixIcon: IconButton(
                        onPressed: () {
                          setState(() => hidePassword = !hidePassword);
                        },
                        icon: Icon(
                          hidePassword
                              ? Icons.visibility
                              : Icons.visibility_off,
                        ),
                      ),
                    ),
                  ),
                  if (errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      errorMessage!,
                      style: const TextStyle(color: Colors.red),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: loading ? null : login,
                      child: loading
                          ? const CircularProgressIndicator(
                              color: Colors.white,
                            )
                          : const Text(
                              'LOGIN',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ADMIN DASHBOARD

class RoleDashboard extends StatelessWidget {
  const RoleDashboard({super.key});

  Widget statCard({
    required String title,
    required IconData icon,
    required Color color,
    required String collection,
  }) {
    return Expanded(
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance.collection(collection).snapshots(),
        builder: (context, snapshot) {
          final count = snapshot.hasData
              ? snapshot.data!.docs.length.toString()
              : '...';

          return Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.13),
                  blurRadius: 13,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: color, size: 23),
                ),
                const SizedBox(height: 10),
                Text(
                  count,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF172B4D),
                  ),
                ),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Colors.black54,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget dashboardCard(
    BuildContext context, {
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    final isPayment = title == 'Payments';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(21),
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(21),
          border: Border.all(
            color: isPayment
                ? const Color(0xFFD4AF37)
                : color.withValues(alpha: 0.12),
          ),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.13),
              blurRadius: 15,
              offset: const Offset(0, 7),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 53,
              height: 53,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [color, color.withValues(alpha: 0.65)],
                ),
                borderRadius: BorderRadius.circular(17),
              ),
              child: Icon(
                icon,
                color: isPayment
                    ? const Color(0xFFFFD66B)
                    : Colors.white,
                size: 28,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: Color(0xFF172B4D),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: Colors.black54),
            ),
            const SizedBox(height: 9),
            Row(
              children: [
                Text(
                  'Open',
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(width: 5),
                Icon(Icons.arrow_forward_rounded, size: 15, color: color),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 25),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color(0xFF073B91),
                      Color(0xFF1769E8),
                      Color(0xFF54A4FF),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(30),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.25),
                            ),
                          ),
                          child: const Icon(
                            Icons.storefront_rounded,
                            color: Colors.white,
                            size: 29,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'UNIQUE AGENCY',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 19,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1,
                                ),
                              ),
                              Text(
                                'FMCG Distribution • Admin Panel',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Logout',
                          onPressed: () => FirebaseAuth.instance.signOut(),
                          icon: const Icon(
                            Icons.logout_rounded,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 25),
                    const Text(
                      'Welcome Back, Admin 👋',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Manage your business from one place.',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    const SizedBox(height: 20),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(15),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.25),
                        ),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.dashboard_customize_rounded,
                            color: Colors.white,
                            size: 27,
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Your Business Control Center',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.arrow_forward_ios,
                            color: Colors.white,
                            size: 15,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 22, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Business Overview',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF172B4D),
                      ),
                    ),
                    const SizedBox(height: 13),
                    Row(
                      children: [
                        statCard(
                          title: 'Products',
                          icon: Icons.inventory_2_rounded,
                          color: primaryBlue,
                          collection: 'products',
                        ),
                        const SizedBox(width: 10),
                        statCard(
                          title: 'Brands',
                          icon: Icons.business_rounded,
                          color: orangeColor,
                          collection: 'brands',
                        ),
                        const SizedBox(width: 10),
                        statCard(
                          title: 'Retailers',
                          icon: Icons.people_alt_rounded,
                          color: const Color(0xFF159D75),
                          collection: 'retailers',
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    const Text(
                      'Management Services',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF172B4D),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Select a section to manage your agency',
                      style: TextStyle(color: Colors.black54, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 25),
              sliver: SliverLayoutBuilder(
                builder: (context, constraints) {
                  final columns =
                      constraints.crossAxisExtent > 600 ? 3 : 2;

                  return SliverGrid(
                    gridDelegate:
                        SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: 13,
                      mainAxisSpacing: 13,
                      childAspectRatio: 0.95,
                    ),
                    delegate: SliverChildListDelegate([
                      dashboardCard(
                        context,
                        title: 'Products',
                        subtitle: 'Manage products',
                        icon: Icons.inventory_2_rounded,
                        color: primaryBlue,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const ProductScreen(),
                          ),
                        ),
                      ),
                      dashboardCard(
                        context,
                        title: 'Brands',
                        subtitle: 'Manage brands',
                        icon: Icons.business_rounded,
                        color: orangeColor,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const BrandScreen(),
                          ),
                        ),
                      ),
                      dashboardCard(
                        context,
                        title: 'Stock',
                        subtitle: 'Stock management',
                        icon: Icons.warehouse_rounded,
                        color: const Color(0xFF159D75),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => StockScreen()),
                        ),
                      ),
                      dashboardCard(
                        context,
                        title: 'Retailers',
                        subtitle: 'Retailer details',
                        icon: Icons.people_alt_rounded,
                        color: const Color(0xFF7655D9),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => RetailerScreen()),
                        ),
                      ),
                      dashboardCard(
                        context,
                        title: 'Orders',
                        subtitle: 'Order management',
                        icon: Icons.shopping_cart_rounded,
                        color: const Color(0xFFE65C75),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const OrderManagementScreen(),
                          ),
                        ),
                      ),

                      // NEW PAYMENT MANAGEMENT

                      dashboardCard(
                        context,
                        title: 'Payments',
                        subtitle: 'Collection & Approval',
                        icon: Icons.account_balance_wallet_rounded,
                        color: const Color(0xFF08275D),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                const PaymentManagementScreen(),
                          ),
                        ),
                      ),

                      dashboardCard(
                        context,
                        title: 'Staff',
                        subtitle: 'Manage team',
                        icon: Icons.badge_rounded,
                        color: const Color(0xFF008CBA),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const StaffManagementScreen(),
                          ),
                        ),
                      ),
                      dashboardCard(
                        context,
                        title: 'Attendance & GPS',
                        subtitle: 'Staff attendance',
                        icon: Icons.location_on_rounded,
                        color: const Color(0xFF159D75),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                const AttendanceManagementScreen(),
                          ),
                        ),
                      ),
                      dashboardCard(
                        context,
                        title: 'Leave Management',
                        subtitle: 'Approve staff leave',
                        icon: Icons.event_available_rounded,
                        color: const Color(0xFF7655D9),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                const AttendanceManagementScreen(),
                          ),
                        ),
                      ),
                      dashboardCard(
                        context,
                        title: 'Reports',
                        subtitle: 'Business reports',
                        icon: Icons.analytics_rounded,
                        color: orangeColor,
                        onTap: () => showComingSoon(context, 'Reports'),
                      ),
                    ]),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void showComingSoon(BuildContext context, String feature) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text('$feature will be added in the next update.'),
    ),
  );
}

// BRAND MANAGEMENT

class BrandScreen extends StatelessWidget {
  const BrandScreen({super.key});

  Future<void> openBrandDialog(
    BuildContext context, {
    String? brandId,
    String? oldName,
  }) async {
    await showDialog(
      context: context,
      builder: (_) => BrandFormDialog(
        brandId: brandId,
        oldName: oldName,
      ),
    );
  }

  Future<void> deleteBrand(BuildContext context, String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Brand?'),
        content: const Text('Are you sure you want to delete this brand?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await FirebaseFirestore.instance
          .collection('brands')
          .doc(id)
          .delete();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Brand Management')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('brands')
            .orderBy('name')
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final brands = snapshot.data!.docs;

          if (brands.isEmpty) {
            return const Center(child: Text('No brands added yet.'));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: brands.length,
            itemBuilder: (context, index) {
              final brand = brands[index];
              final name = (brand.data()['name'] ?? '').toString();

              return Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFFEAF1FF),
                    child: Icon(Icons.business, color: primaryBlue),
                  ),
                  title: Text(name),
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'edit') {
                        openBrandDialog(
                          context,
                          brandId: brand.id,
                          oldName: name,
                        );
                      } else if (value == 'delete') {
                        deleteBrand(context, brand.id);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openBrandDialog(context),
        backgroundColor: primaryBlue,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add Brand'),
      ),
    );
  }
}

class BrandFormDialog extends StatefulWidget {
  final String? brandId;
  final String? oldName;

  const BrandFormDialog({super.key, this.brandId, this.oldName});

  @override
  State<BrandFormDialog> createState() => _BrandFormDialogState();
}

class _BrandFormDialogState extends State<BrandFormDialog> {
  final formKey = GlobalKey<FormState>();
  late final TextEditingController nameController;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    nameController = TextEditingController(text: widget.oldName ?? '');
  }

  @override
  void dispose() {
    nameController.dispose();
    super.dispose();
  }

  Future<void> saveBrand() async {
    if (!formKey.currentState!.validate()) return;

    setState(() => saving = true);

    try {
      final data = {
        'name': nameController.text.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

      if (widget.brandId == null) {
        await FirebaseFirestore.instance.collection('brands').add({
          ...data,
          'createdAt': FieldValue.serverTimestamp(),
        });
      } else {
        await FirebaseFirestore.instance
            .collection('brands')
            .doc(widget.brandId)
            .update(data);
      }

      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.brandId == null ? 'Add Brand' : 'Edit Brand'),
      content: Form(
        key: formKey,
        child: TextFormField(
          controller: nameController,
          decoration: const InputDecoration(labelText: 'Brand Name'),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'Please enter brand name.';
            }
            return null;
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: saving ? null : saveBrand,
          child: saving
              ? const CircularProgressIndicator()
              : const Text('Save'),
        ),
      ],
    );
  }
}

// PRODUCT MANAGEMENT

class ProductScreen extends StatelessWidget {
  const ProductScreen({super.key});

  Future<void> openProductDialog(
    BuildContext context,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> brands, {
    String? productId,
    Map<String, dynamic>? oldData,
  }) async {
    await showDialog(
      context: context,
      builder: (_) => ProductFormDialog(
        brands: brands,
        productId: productId,
        oldData: oldData,
      ),
    );
  }

  Future<void> deleteProduct(BuildContext context, String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Product?'),
        content: const Text(
          'Are you sure you want to delete this product?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await FirebaseFirestore.instance
          .collection('products')
          .doc(id)
          .delete();
    }
  }

  Widget productImage(String? imageUrl) {
    if (imageUrl == null || imageUrl.isEmpty) {
      return const CircleAvatar(child: Icon(Icons.inventory_2));
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(
        imageUrl,
        width: 60,
        height: 60,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return const SizedBox(
            width: 60,
            height: 60,
            child: Icon(Icons.broken_image),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Product Management')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('brands')
            .orderBy('name')
            .snapshots(),
        builder: (context, brandSnapshot) {
          if (brandSnapshot.hasError) {
            return Center(child: Text('Error: ${brandSnapshot.error}'));
          }

          if (!brandSnapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final brands = brandSnapshot.data!.docs;

          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('products')
                .orderBy('name')
                .snapshots(),
            builder: (context, productSnapshot) {
              if (productSnapshot.hasError) {
                return Center(child: Text('Error: ${productSnapshot.error}'));
              }

              if (!productSnapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final products = productSnapshot.data!.docs;

              if (products.isEmpty) {
                return const Center(
                  child: Text('No products added yet. Tap + to add.'),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: products.length,
                itemBuilder: (context, index) {
                  final product = products[index];
                  final data = product.data();

                  final mrp = data['mrp'] ?? 0;
                  final dp = data['distributorPrice'] ??
                      data['wholesalePrice'] ??
                      0;
                  final marginValue = data['margin'] ?? 0;
                  final marginPercentValue =
                      data['marginRate'] ?? data['marginPercent'] ?? 0;

                  return Card(
                    child: ListTile(
                      isThreeLine: true,
                      leading: productImage(data['imageUrl']?.toString()),
                      title: Text((data['name'] ?? '').toString()),
                      subtitle: Text(
                        'Brand: ${data['brandName'] ?? ''}\n'
                        'MRP: Rs. $mrp | DP: Rs. $dp\n'
                        'Distributor Margin: Rs. $marginValue '
                        '(${marginPercentValue}%)',
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) {
                          if (value == 'edit') {
                            openProductDialog(
                              context,
                              brands,
                              productId: product.id,
                              oldData: data,
                            );
                          } else if (value == 'delete') {
                            deleteProduct(context, product.id);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete'),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final brandSnapshot = await FirebaseFirestore.instance
              .collection('brands')
              .orderBy('name')
              .get();

          if (!context.mounted) return;

          if (brandSnapshot.docs.isEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Please add a brand first.')),
            );
            return;
          }

          openProductDialog(context, brandSnapshot.docs);
        },
        backgroundColor: primaryBlue,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add Product'),
      ),
    );
  }
}

// PRODUCT FORM

class ProductFormDialog extends StatefulWidget {
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> brands;
  final String? productId;
  final Map<String, dynamic>? oldData;

  const ProductFormDialog({
    super.key,
    required this.brands,
    this.productId,
    this.oldData,
  });

  @override
  State<ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends State<ProductFormDialog> {
  final formKey = GlobalKey<FormState>();

  late final TextEditingController nameController;
  late final TextEditingController mrpController;
  late final TextEditingController descriptionController;

  String? selectedBrandId;
  String? selectedBrandName;
  String? imageUrl;
  XFile? selectedImage;

  double selectedMarginRate = 16;
  bool saving = false;
  bool uploading = false;

  double get mrp => double.tryParse(mrpController.text.trim()) ?? 0;

  double get dp {
    if (mrp <= 0) return 0;
    return mrp / (1 + selectedMarginRate / 100);
  }

  double get marginAmount => mrp - dp;

  double get roundedDp => double.parse(dp.toStringAsFixed(2));
  double get roundedMargin => double.parse(marginAmount.toStringAsFixed(2));

  double nearestAllowedMargin(double value) {
    var nearest = marginOptions.first;
    var smallestDifference = (value - nearest).abs();

    for (final option in marginOptions) {
      final difference = (value - option).abs();
      if (difference < smallestDifference) {
        nearest = option;
        smallestDifference = difference;
      }
    }
    return nearest;
  }

  @override
  void initState() {
    super.initState();

    final old = widget.oldData ?? {};

    nameController = TextEditingController(
      text: (old['name'] ?? '').toString(),
    );
    mrpController = TextEditingController(
      text: old['mrp']?.toString() ?? '',
    );
    descriptionController = TextEditingController(
      text: (old['description'] ?? '').toString(),
    );

    imageUrl = old['imageUrl']?.toString();
    selectedBrandId = old['brandId']?.toString();
    selectedBrandName = old['brandName']?.toString();

    if (selectedBrandId == null && widget.brands.isNotEmpty) {
      selectedBrandId = widget.brands.first.id;
      selectedBrandName =
          (widget.brands.first.data()['name'] ?? '').toString();
    }

    final oldMrpValue = old['mrp'];
    final oldMrp =
        oldMrpValue is num ? oldMrpValue.toDouble() : 0.0;

    final oldDpValue =
        old['distributorPrice'] ?? old['wholesalePrice'];
    final oldDp = oldDpValue is num ? oldDpValue.toDouble() : 0.0;

    final savedRateValue = old['marginRate'];
    final savedRate =
        savedRateValue is num ? savedRateValue.toDouble() : null;

    if (savedRate != null && marginOptions.contains(savedRate)) {
      selectedMarginRate = savedRate;
    } else if (oldMrp > 0 && oldDp > 0) {
      final estimatedRate = ((oldMrp / oldDp) - 1) * 100;
      selectedMarginRate = nearestAllowedMargin(estimatedRate);
    }
  }

  @override
  void dispose() {
    nameController.dispose();
    mrpController.dispose();
    descriptionController.dispose();
    super.dispose();
  }

  Future<void> pickProductImage() async {
    try {
      final picker = ImagePicker();
      final image = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 1200,
      );

      if (image == null) return;
      setState(() => selectedImage = image);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Image selection failed: $e')),
      );
    }
  }

  Future<String> uploadImageToCloudinary() async {
    if (selectedImage == null) return imageUrl ?? '';

    setState(() => uploading = true);

    try {
      final uri = Uri.parse(
        'https://api.cloudinary.com/v1_1/'
        '$cloudinaryCloudName/image/upload',
      );

      final request = http.MultipartRequest('POST', uri);
      request.fields['upload_preset'] = cloudinaryUploadPreset;
      request.files.add(
        await http.MultipartFile.fromPath('file', selectedImage!.path),
      );

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      final result = jsonDecode(response.body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(
          result['error']?['message'] ?? 'Cloudinary upload failed.',
        );
      }

      final uploadedUrl = result['secure_url']?.toString();
      if (uploadedUrl == null || uploadedUrl.isEmpty) {
        throw Exception('Image URL was not returned.');
      }
      return uploadedUrl;
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  String? validateMrp(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter MRP.';
    }

    final number = double.tryParse(value.trim());
    if (number == null || number <= 0) {
      return 'Enter a valid MRP greater than 0.';
    }
    return null;
  }

  Future<void> saveProduct() async {
    if (!formKey.currentState!.validate()) return;

    if (selectedBrandId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a brand.')),
      );
      return;
    }

    setState(() => saving = true);

    try {
      final uploadedImageUrl = await uploadImageToCloudinary();

      final data = <String, dynamic>{
        'name': nameController.text.trim(),
        'brandId': selectedBrandId,
        'brandName': selectedBrandName ?? '',
        'mrp': double.parse(mrp.toStringAsFixed(2)),
        'distributorPrice': roundedDp,
        'wholesalePrice': roundedDp,
        'marginRate': selectedMarginRate,
        'margin': roundedMargin,
        'marginPercent': selectedMarginRate,
        'description': descriptionController.text.trim(),
        'imageUrl': uploadedImageUrl,
        'updatedAt': FieldValue.serverTimestamp(),
        'basePrice': FieldValue.delete(),
      };

      if (widget.productId == null) {
        data.remove('basePrice');
        data['createdAt'] = FieldValue.serverTimestamp();
        await FirebaseFirestore.instance.collection('products').add(data);
      } else {
        await FirebaseFirestore.instance
            .collection('products')
            .doc(widget.productId)
            .update(data);
      }

      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Product save failed: $e'),
          duration: const Duration(seconds: 6),
        ),
      );
    }
  }

  Widget readOnlyAmountField({
    required String label,
    required double amount,
  }) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        prefixText: 'Rs. ',
      ),
      child: Text(
        amount.toStringAsFixed(2),
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.productId != null;

    return AlertDialog(
      title: Text(isEditing ? 'Edit Product' : 'Add Product'),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: saving ? null : pickProductImage,
                  child: Container(
                    width: 130,
                    height: 130,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: selectedImage != null
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.file(
                              File(selectedImage!.path),
                              fit: BoxFit.cover,
                            ),
                          )
                        : imageUrl != null && imageUrl!.isNotEmpty
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.network(
                                  imageUrl!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) {
                                    return const Icon(
                                      Icons.broken_image,
                                      size: 45,
                                    );
                                  },
                                ),
                              )
                            : const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.add_a_photo, size: 38),
                                  SizedBox(height: 6),
                                  Text('Product Image'),
                                ],
                              ),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: saving ? null : pickProductImage,
                  icon: const Icon(Icons.photo_library),
                  label: const Text('Select Image from Gallery'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Product Name',
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter product name.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: selectedBrandId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Select Brand',
                  ),
                  items: widget.brands.map((brand) {
                    final brandName =
                        (brand.data()['name'] ?? '').toString();
                    return DropdownMenuItem<String>(
                      value: brand.id,
                      child: Text(brandName),
                    );
                  }).toList(),
                  onChanged: saving
                      ? null
                      : (value) {
                          setState(() {
                            selectedBrandId = value;
                            final selected = widget.brands
                                .where((brand) => brand.id == value)
                                .toList();
                            selectedBrandName = selected.isEmpty
                                ? ''
                                : (selected.first.data()['name'] ?? '')
                                    .toString();
                          });
                        },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: mrpController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'MRP',
                    prefixText: 'Rs. ',
                  ),
                  validator: validateMrp,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<double>(
                  value: selectedMarginRate,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Distributor Margin (%)',
                  ),
                  items: marginOptions.map((rate) {
                    return DropdownMenuItem<double>(
                      value: rate,
                      child: Text('${rate.toStringAsFixed(0)}%'),
                    );
                  }).toList(),
                  onChanged: saving
                      ? null
                      : (value) {
                          if (value == null) return;
                          setState(() => selectedMarginRate = value);
                        },
                ),
                const SizedBox(height: 12),
                readOnlyAmountField(
                  label: 'Dealer Purchasing Price (DP)',
                  amount: roundedDp,
                ),
                const SizedBox(height: 12),
                readOnlyAmountField(
                  label: 'Distributor Margin Amount',
                  amount: roundedMargin,
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: primaryBlue.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: primaryBlue.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Automatic Margin Calculation',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Selected Margin: '
                        '${selectedMarginRate.toStringAsFixed(0)}%',
                      ),
                      const Text(
                        'DP = MRP divided by '
                        '(1 + Margin Rate divided by 100)',
                      ),
                      const Text('Margin Amount = MRP minus DP'),
                      const SizedBox(height: 5),
                      Text(
                        'Example: MRP Rs. 240 at 16% gives '
                        'DP Rs. ${(240 / 1.16).toStringAsFixed(2)}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: descriptionController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Product Description',
                  ),
                ),
                if (uploading) ...[
                  const SizedBox(height: 15),
                  const LinearProgressIndicator(),
                  const SizedBox(height: 5),
                  const Text('Uploading product image...'),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving || uploading ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: saving || uploading ? null : saveProduct,
          child: saving || uploading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(isEditing ? 'Update Product' : 'Save Product'),
        ),
      ],
    );
  }
}

// --------------------------------------------------
// ATTENDANCE, GODOWN GPS AND LEAVE MANAGEMENT
// --------------------------------------------------

class AttendanceManagementScreen extends StatefulWidget {
  const AttendanceManagementScreen({super.key});

  @override
  State<AttendanceManagementScreen> createState() =>
      _AttendanceManagementScreenState();
}

class _AttendanceManagementScreenState
    extends State<AttendanceManagementScreen> {
  bool savingLocation = false;

  final FirebaseFirestore db = FirebaseFirestore.instance;

  Future<void> saveGodownLocation() async {
    setState(() => savingLocation = true);

    try {
      final serviceEnabled =
          await Geolocator.isLocationServiceEnabled();

      if (!serviceEnabled) {
        throw Exception('Please switch on GPS/location on this phone.');
      }

      LocationPermission permission =
          await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw Exception('Location permission is required.');
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      final admin = FirebaseAuth.instance.currentUser;

      if (admin == null) {
        throw Exception('Admin is not logged in.');
      }

      await db.collection('godown_settings').doc('main').set({
        'latitude': position.latitude,
        'longitude': position.longitude,
        'radiusMeters': 20,
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': admin.uid,
      });

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Godown GPS location saved successfully.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('GPS Error: $e')),
      );
    } finally {
      if (mounted) setState(() => savingLocation = false);
    }
  }

  String dateText(dynamic value) {
    if (value == null) return 'Not available';

    DateTime? date;

    if (value is Timestamp) {
      date = value.toDate();
    } else if (value is DateTime) {
      date = value;
    } else {
      date = DateTime.tryParse(value.toString());
    }

    if (date == null) return value.toString();

    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    final y = date.year.toString();

    final h = date.hour.toString().padLeft(2, '0');
    final min = date.minute.toString().padLeft(2, '0');

    return '$d-$m-$y  $h:$min';
  }

  void showSelfie(String? url, String title) {
    if (url == null || url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$title selfie not available.')),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Image.network(
          url,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) {
            return const Text('Unable to load selfie image.');
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> updateLeaveStatus(
    String leaveId,
    String status,
  ) async {
    try {
      final admin = FirebaseAuth.instance.currentUser;
      if (admin == null) throw Exception('Admin not logged in.');

      await db.collection('leave_requests').doc(leaveId).update({
        'status': status,
        'reviewedAt': FieldValue.serverTimestamp(),
        'reviewedBy': admin.uid,
      });

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Leave request $status.')),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Update failed: $e')),
      );
    }
  }

  Widget sectionTitle(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 20, 14, 8),
      child: Row(
        children: [
          Icon(icon, color: primaryBlue),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget godownLocationCard() {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: db.collection('godown_settings').doc('main').snapshots(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data();

        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.location_on, color: primaryBlue),
                    SizedBox(width: 8),
                    Text(
                      'Godown GPS Location',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (data == null)
                  const Text('Godown location has not been saved yet.')
                else ...[
                  Text('Latitude: ${data['latitude'] ?? '-'}'),
                  Text('Longitude: ${data['longitude'] ?? '-'}'),
                  Text('Attendance allowed radius: '
                      '${data['radiusMeters'] ?? 20} meters'),
                  Text('Last updated: ${dateText(data['updatedAt'])}'),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: savingLocation ? null : saveGodownLocation,
                    icon: savingLocation
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.my_location),
                    label: Text(
                      savingLocation
                          ? 'Getting GPS Location...'
                          : 'Save Current Godown Location',
                    ),
                  ),
                ),
                const Text(
                  'Save this location while physically present at the godown.',
                  style: TextStyle(fontSize: 11, color: Colors.black54),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget attendanceList() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db
          .collection('attendance')
          .orderBy('checkInAt', descending: true)
          .limit(100)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Text('Attendance error: ${snapshot.error}'),
          );
        }

        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final records = snapshot.data!.docs;

        if (records.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Text('No attendance records found yet.'),
          );
        }

        return ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: records.length,
          itemBuilder: (context, index) {
            final doc = records[index];
            final data = doc.data();

            final staffName =
                (data['staffName'] ?? data['name'] ?? 'Staff').toString();
            final role = (data['role'] ?? '').toString();
            final checkIn = data['checkInAt'];
            final checkOut = data['checkOutAt'];

            final inSelfie =
                data['checkInSelfieUrl']?.toString();
            final outSelfie =
                data['checkOutSelfieUrl']?.toString();

            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const CircleAvatar(
                          child: Icon(Icons.person),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                staffName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(role),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.fingerprint,
                          color: primaryBlue,
                        ),
                      ],
                    ),
                    const Divider(),
                    Text('Check-in: ${dateText(checkIn)}'),
                    Text('Check-out: ${dateText(checkOut)}'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => showSelfie(
                            inSelfie,
                            'Check-in Selfie',
                          ),
                          icon: const Icon(Icons.camera_alt),
                          label: const Text('Check-in Selfie'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => showSelfie(
                            outSelfie,
                            'Check-out Selfie',
                          ),
                          icon: const Icon(Icons.camera_alt),
                          label: const Text('Check-out Selfie'),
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
    );
  }

  Widget leaveRequestsList() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db
          .collection('leave_requests')
          .orderBy('createdAt', descending: true)
          .limit(100)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Text('Leave requests error: ${snapshot.error}'),
          );
        }

        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final requests = snapshot.data!.docs;

        if (requests.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Text('No leave requests found.'),
          );
        }

        return ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: requests.length,
          itemBuilder: (context, index) {
            final doc = requests[index];
            final data = doc.data();

            final name =
                (data['staffName'] ?? data['name'] ?? 'Staff').toString();
            final reason = (data['reason'] ?? 'No reason given').toString();
            final status =
                (data['status'] ?? 'pending').toString().toLowerCase();

            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              child: Padding(
                padding: const EdgeInsets.all(13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text('From: ${dateText(data['fromDate'])}'),
                    Text('To: ${dateText(data['toDate'])}'),
                    const SizedBox(height: 5),
                    Text('Reason: $reason'),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Text('Status: '),
                        Text(
                          status.toUpperCase(),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: status == 'approved'
                                ? Colors.green
                                : status == 'rejected'
                                    ? Colors.red
                                    : orangeColor,
                          ),
                        ),
                      ],
                    ),
                    if (status == 'pending') ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () =>
                                  updateLeaveStatus(doc.id, 'approved'),
                              child: const Text('Approve'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () =>
                                  updateLeaveStatus(doc.id, 'rejected'),
                              child: const Text('Reject'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Attendance & Leave Management'),
      ),
      body: ListView(
        children: [
          sectionTitle('Godown Location Setup', Icons.location_on),
          godownLocationCard(),
          sectionTitle('Staff Attendance Records', Icons.fact_check),
          attendanceList(),
          sectionTitle('Staff Leave Requests', Icons.event_note),
          leaveRequestsList(),
          const SizedBox(height: 30),
        ],
      ),
    );
  }
}
