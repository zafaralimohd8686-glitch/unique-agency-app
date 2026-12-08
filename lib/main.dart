
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;

import 'stock_screen.dart';
import 'retailer_screen.dart';
import 'order_management_screen.dart';
import 'staff_management_screen.dart';

const String cloudinaryCloudName = 'uq1xlf3j';
const String cloudinaryUploadPreset = 'unique_agency_products';

const List<double> marginOptions = [
  10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20,
  21, 22, 23, 24, 25, 26, 27, 28, 29, 30,
];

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
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: const AuthCheck(),
    );
  }
}

// --------------------------------------------------
// AUTH CHECK
// --------------------------------------------------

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
      body: Center(child: CircularProgressIndicator()),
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

// --------------------------------------------------
// MOBILE NUMBER + PASSWORD LOGIN
// --------------------------------------------------

class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  final phoneController = TextEditingController(
    text: '8686999094',
  );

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
      setState(() {
        errorMessage = 'Invalid Admin Mobile Number.';
      });
      return;
    }

    if (password.isEmpty) {
      setState(() {
        errorMessage = 'Please enter your password.';
      });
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
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.store,
                    size: 65,
                    color: Colors.blue,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'UNIQUE AGENCY',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Text('FMCG Distribution App'),
                  const SizedBox(height: 28),
                  TextField(
                    controller: phoneController,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Admin Mobile Number',
                      prefixIcon: Icon(Icons.phone),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 15),
                  TextField(
                    controller: passwordController,
                    obscureText: hidePassword,
                    decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon: const Icon(Icons.lock),
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        onPressed: () {
                          setState(() {
                            hidePassword = !hidePassword;
                          });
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
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: loading ? null : login,
                      child: loading
                          ? const CircularProgressIndicator()
                          : const Text('Login'),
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

// --------------------------------------------------
// ADMIN DASHBOARD
// --------------------------------------------------

class RoleDashboard extends StatelessWidget {
  const RoleDashboard({super.key});

  Widget dashboardCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 42, color: Colors.blue),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Unique Agency FMCG'),
        actions: [
          IconButton(
            tooltip: 'Logout',
            onPressed: () => FirebaseAuth.instance.signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: GridView.count(
          crossAxisCount: 2,
          childAspectRatio: 1.15,
          children: [
            dashboardCard(
              context,
              title: 'Product Management',
              icon: Icons.inventory_2,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const ProductScreen(),
                  ),
                );
              },
            ),
            dashboardCard(
              context,
              title: 'Brand Management',
              icon: Icons.business,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const BrandScreen(),
                  ),
                );
              },
            ),
            dashboardCard(
              context,
              title: 'Stock Management',
              icon: Icons.warehouse,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => StockScreen(),
                  ),
                );
              },
            ),
            dashboardCard(
              context,
              title: 'Retailers',
              icon: Icons.people,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => RetailerScreen(),
                  ),
                );
              },
            ),
            dashboardCard(
              context,
              title: 'Orders',
              icon: Icons.shopping_cart,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const OrderManagementScreen(),
                  ),
                );
              },
            ),
            dashboardCard(
              context,
              title: 'Staff Management',
              icon: Icons.badge,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const StaffManagementScreen(),
                  ),
                );
              },
            ),
            dashboardCard(
              context,
              title: 'Reports',
              icon: Icons.bar_chart,
              onTap: () {
                showComingSoon(context, 'Reports');
              },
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

// --------------------------------------------------
// BRAND MANAGEMENT
// --------------------------------------------------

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
        content: const Text(
          'Are you sure you want to delete this brand?',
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
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          final brands = snapshot.data!.docs;

          if (brands.isEmpty) {
            return const Center(
              child: Text('No brands added yet.'),
            );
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
                    child: Icon(Icons.business),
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
                      PopupMenuItem(
                        value: 'edit',
                        child: Text('Edit'),
                      ),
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
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openBrandDialog(context),
        icon: const Icon(Icons.add),
        label: const Text('Add Brand'),
      ),
    );
  }
}

class BrandFormDialog extends StatefulWidget {
  final String? brandId;
  final String? oldName;

  const BrandFormDialog({
    super.key,
    this.brandId,
    this.oldName,
  });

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
    nameController = TextEditingController(
      text: widget.oldName ?? '',
    );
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
      title: Text(
        widget.brandId == null ? 'Add Brand' : 'Edit Brand',
      ),
      content: Form(
        key: formKey,
        child: TextFormField(
          controller: nameController,
          decoration: const InputDecoration(
            labelText: 'Brand Name',
            border: OutlineInputBorder(),
          ),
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

// --------------------------------------------------
// PRODUCT MANAGEMENT
// --------------------------------------------------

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

  Future<void> deleteProduct(
    BuildContext context,
    String id,
  ) async {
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
      return const CircleAvatar(
        child: Icon(Icons.inventory_2),
      );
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
            return Center(
              child: Text('Error: ${brandSnapshot.error}'),
            );
          }

          if (!brandSnapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          final brands = brandSnapshot.data!.docs;

          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('products')
                .orderBy('name')
                .snapshots(),
            builder: (context, productSnapshot) {
              if (productSnapshot.hasError) {
                return Center(
                  child: Text('Error: ${productSnapshot.error}'),
                );
              }

              if (!productSnapshot.hasData) {
                return const Center(
                  child: CircularProgressIndicator(),
                );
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
                      data['marginRate'] ??
                      data['marginPercent'] ??
                      0;

                  return Card(
                    child: ListTile(
                      isThreeLine: true,
                      leading: productImage(
                        data['imageUrl']?.toString(),
                      ),
                      title: Text(
                        (data['name'] ?? '').toString(),
                      ),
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
                          PopupMenuItem(
                            value: 'edit',
                            child: Text('Edit'),
                          ),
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
              const SnackBar(
                content: Text('Please add a brand first.'),
              ),
            );
            return;
          }

          openProductDialog(context, brandSnapshot.docs);
        },
        icon: const Icon(Icons.add),
        label: const Text('Add Product'),
      ),
    );
  }
}

// --------------------------------------------------
// PRODUCT FORM - MRP + MARGIN RATE
// --------------------------------------------------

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
  State<ProductFormDialog> createState() =>
      _ProductFormDialogState();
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

  double get mrp =>
      double.tryParse(mrpController.text.trim()) ?? 0;

  double get dp {
    if (mrp <= 0) return 0;
    return mrp / (1 + selectedMarginRate / 100);
  }

  double get marginAmount => mrp - dp;

  double get roundedDp =>
      double.parse(dp.toStringAsFixed(2));

  double get roundedMargin =>
      double.parse(marginAmount.toStringAsFixed(2));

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

    final oldDp =
        oldDpValue is num ? oldDpValue.toDouble() : 0.0;

    final savedRateValue = old['marginRate'];

    final savedRate = savedRateValue is num
        ? savedRateValue.toDouble()
        : null;

    if (savedRate != null &&
        marginOptions.contains(savedRate)) {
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
        SnackBar(
          content: Text('Image selection failed: $e'),
        ),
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
        await http.MultipartFile.fromPath(
          'file',
          selectedImage!.path,
        ),
      );

      final streamedResponse = await request.send();
      final response =
          await http.Response.fromStream(streamedResponse);

      final result = jsonDecode(response.body);

      if (response.statusCode < 200 ||
          response.statusCode >= 300) {
        throw Exception(
          result['error']?['message'] ??
              'Cloudinary upload failed.',
        );
      }

      final uploadedUrl =
          result['secure_url']?.toString();

      if (uploadedUrl == null || uploadedUrl.isEmpty) {
        throw Exception('Image URL was not returned.');
      }

      return uploadedUrl;
    } finally {
      if (mounted) {
        setState(() => uploading = false);
      }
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
        const SnackBar(
          content: Text('Please select a brand.'),
        ),
      );
      return;
    }

    setState(() => saving = true);

    try {
      final uploadedImageUrl =
          await uploadImageToCloudinary();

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

        await FirebaseFirestore.instance
            .collection('products')
            .add(data);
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
        border: const OutlineInputBorder(),
        filled: true,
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
      title: Text(
        isEditing ? 'Edit Product' : 'Add Product',
      ),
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
                                  errorBuilder: (
                                    context,
                                    error,
                                    stackTrace,
                                  ) {
                                    return const Icon(
                                      Icons.broken_image,
                                      size: 45,
                                    );
                                  },
                                ),
                              )
                            : const Column(
                                mainAxisAlignment:
                                    MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.add_a_photo,
                                    size: 38,
                                  ),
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
                  label: const Text(
                    'Select Image from Gallery',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Product Name',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null ||
                        value.trim().isEmpty) {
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
                    border: OutlineInputBorder(),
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
                                : (selected.first.data()['name'] ??
                                        '')
                                    .toString();
                          });
                        },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: mrpController,
                  keyboardType:
                      const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'MRP',
                    prefixText: 'Rs. ',
                    border: OutlineInputBorder(),
                  ),
                  validator: validateMrp,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<double>(
                  value: selectedMarginRate,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Distributor Margin (%)',
                    border: OutlineInputBorder(),
                  ),
                  items: marginOptions.map((rate) {
                    return DropdownMenuItem<double>(
                      value: rate,
                      child: Text(
                        '${rate.toStringAsFixed(0)}%',
                      ),
                    );
                  }).toList(),
                  onChanged: saving
                      ? null
                      : (value) {
                          if (value == null) return;

                          setState(() {
                            selectedMarginRate = value;
                          });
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
                    color: Colors.blue.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Colors.blue.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Automatic Margin Calculation',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                        ),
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
                      const Text(
                        'Margin Amount = MRP minus DP',
                      ),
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
                    border: OutlineInputBorder(),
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
          onPressed: saving || uploading
              ? null
              : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: saving || uploading
              ? null
              : saveProduct,
          child: saving || uploading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                  ),
                )
              : Text(
                  isEditing ? 'Update Product' : 'Save Product',
                ),
        ),
      ],
    );
  }
}
