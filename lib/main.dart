
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

void main() async {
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

class AuthCheck extends StatelessWidget {
  const AuthCheck({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingScreen();
        }
        if (snapshot.hasData) {
          return const RoleDashboard();
        }
        return const LoginScreen();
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

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final phoneController = TextEditingController();
  final otpController = TextEditingController();

  String verificationId = '';
  bool otpSent = false;
  bool loading = false;

  void showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> sendOTP() async {
    final phone = phoneController.text.trim();

    if (phone.length != 10) {
      showMessage('Enter valid 10 digit mobile number');
      return;
    }

    setState(() => loading = true);

    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: '+91$phone',
        verificationCompleted: (credential) async {
          await FirebaseAuth.instance.signInWithCredential(credential);
        },
        verificationFailed: (error) {
          showMessage(error.message ?? 'OTP failed');
        },
        codeSent: (id, token) {
          if (!mounted) return;
          setState(() {
            verificationId = id;
            otpSent = true;
          });
          showMessage('OTP sent successfully');
        },
        codeAutoRetrievalTimeout: (id) {
          verificationId = id;
        },
        timeout: const Duration(seconds: 60),
      );
    } catch (e) {
      showMessage(e.toString());
    }

    if (mounted) setState(() => loading = false);
  }

  Future<void> verifyOTP() async {
    if (otpController.text.trim().length != 6) {
      showMessage('Enter valid OTP');
      return;
    }

    setState(() => loading = true);

    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: verificationId,
        smsCode: otpController.text.trim(),
      );
      await FirebaseAuth.instance.signInWithCredential(credential);
    } catch (e) {
      showMessage('OTP verification failed: $e');
    }

    if (mounted) setState(() => loading = false);
  }

  @override
  void dispose() {
    phoneController.dispose();
    otpController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.blue.shade50,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(25),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(25),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.icecream,
                      size: 65, color: Colors.blue),
                  const SizedBox(height: 15),
                  const Text(
                    'UNIQUE AGENCY',
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Text('FMCG DISTRIBUTION APP'),
                  const SizedBox(height: 30),
                  TextField(
                    controller: phoneController,
                    keyboardType: TextInputType.phone,
                    maxLength: 10,
                    decoration: const InputDecoration(
                      labelText: 'Mobile Number',
                      prefixText: '+91 ',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (otpSent)
                    TextField(
                      controller: otpController,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      decoration: const InputDecoration(
                        labelText: 'Enter OTP',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: loading
                          ? null
                          : (otpSent ? verifyOTP : sendOTP),
                      child: loading
                          ? const CircularProgressIndicator()
                          : Text(otpSent ? 'VERIFY OTP' : 'SEND OTP'),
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


class RoleDashboard extends StatelessWidget {
  const RoleDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) return const LoginScreen();

    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingScreen();
        }

        if (snapshot.hasError ||
            !snapshot.hasData ||
            !snapshot.data!.exists) {
          return const Scaffold(
            body: Center(child: Text('Account details not found')),
          );
        }

        final data = snapshot.data!.data() as Map<String, dynamic>;

        if (data['active'] != true || data['role'] != 'admin') {
          return const Scaffold(
            body: Center(child: Text('Admin access required')),
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('UNIQUE AGENCY ADMIN'),
            actions: [
              IconButton(
                icon: const Icon(Icons.logout),
                onPressed: () async {
                  await FirebaseAuth.instance.signOut();
                },
              ),
            ],
          ),
          body: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                color: Colors.blue.shade50,
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Welcome, Admin!',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 5),
                    Text('Unique Agency FMCG Distribution'),
                  ],
                ),
              ),
              Expanded(
                child: GridView.count(
                  padding: const EdgeInsets.all(12),
                  crossAxisCount: 2,
                  childAspectRatio: 1.15,
                  children: [
                    dashboardCard(
                      context,
                      Icons.inventory_2,
                      'Products',
                      const ProductScreen(),
                    ),
                    dashboardCard(
                      context,
                      Icons.business,
                      'Brand Management',
                      const BrandScreen(),
                    ),
                    dashboardCard(
                      context,
                      Icons.warehouse,
                      'Stock Management',
                      null,
                    ),
                    dashboardCard(
                      context,
                      Icons.store,
                      'Retailers',
                      null,
                    ),
                    dashboardCard(
                      context,
                      Icons.shopping_cart,
                      'Orders',
                      null,
                    ),
                    dashboardCard(
                      context,
                      Icons.people,
                      'Staff Management',
                      null,
                    ),
                    dashboardCard(
                      context,
                      Icons.bar_chart,
                      'Reports',
                      null,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget dashboardCard(
    BuildContext context,
    IconData icon,
    String title,
    Widget? page,
  ) {
    return Card(
      elevation: 3,
      child: InkWell(
        onTap: () {
          if (page == null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('$title module coming soon')),
            );
          } else {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => page),
            );
          }
        },
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 42, color: Colors.blue),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// BRAND MANAGEMENT

class BrandScreen extends StatelessWidget {
  const BrandScreen({super.key});

  Future<void> openBrandDialog(
    BuildContext context, {
    String? id,
    String? oldName,
  }) async {
    final controller = TextEditingController(text: oldName ?? '');

    await showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(id == null ? 'Add New Brand' : 'Edit Brand'),
        content: TextField(
          controller: controller,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Company / Brand Name',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final name = controller.text.trim();

              if (name.isEmpty) return;

              final collection =
                  FirebaseFirestore.instance.collection('brands');

              if (id == null) {
                await collection.add({
                  'name': name,
                  'createdAt': FieldValue.serverTimestamp(),
                });
              } else {
                await collection.doc(id).update({
                  'name': name,
                  'updatedAt': FieldValue.serverTimestamp(),
                });
              }

              if (dialogContext.mounted) {
                Navigator.pop(dialogContext);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    controller.dispose();
  }

  Future<void> deleteBrand(
    BuildContext context,
    String id,
  ) async {
    final products = await FirebaseFirestore.instance
        .collection('products')
        .where('brandId', isEqualTo: id)
        .limit(1)
        .get();

    if (products.docs.isNotEmpty) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This brand has products. Delete those products first.'),
        ),
      );
      return;
    }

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
      appBar: AppBar(
        title: const Text('Brand Management'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Add Brand',
            onPressed: () => openBrandDialog(context),
          ),
        ],
      ),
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
            return const Center(
              child: Text('No brands added yet. Tap + to add a brand.'),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: brands.length,
            itemBuilder: (context, index) {
              final brand = brands[index];
              final name = brand.data()['name'] ?? '';

              return Card(
                child: ListTile(
                  leading: const Icon(Icons.business, color: Colors.blue),
                  title: Text(name.toString()),
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'edit') {
                        openBrandDialog(
                          context,
                          id: brand.id,
                          oldName: name.toString(),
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
      floatingActionButton: FloatingActionButton(
        onPressed: () => openBrandDialog(context),
        child: const Icon(Icons.add),
      ),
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

  Future<void> deleteProduct(
    BuildContext context,
    String id,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Product?'),
        content: const Text('Are you sure you want to delete this product?'),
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
                return Center(
                  child: Text('Error: ${productSnapshot.error}'),
                );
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

                  return Card(
                    child: ListTile(
                      isThreeLine: true,
                      leading: const Icon(
                        Icons.inventory_2,
                        color: Colors.blue,
                      ),
                      title: Text(data['name'] ?? ''),
                      subtitle: Text(
                        'Brand: ${data['brandName'] ?? ''}\n'
                        'MRP: ₹${data['mrp']} | Wholesale: ₹${data['wholesalePrice']}\n'
                        'Margin: ₹${data['margin']} (${data['marginPercent']}%)',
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
  final nameController = TextEditingController();
  final mrpController = TextEditingController();
  final wholesaleController = TextEditingController();
  final descriptionController = TextEditingController();

  String? selectedBrandId;
  bool saving = false;

  double get mrp => double.tryParse(mrpController.text) ?? 0;
  double get wholesale =>
      double.tryParse(wholesaleController.text) ?? 0;
  double get margin => mrp - wholesale;
  double get marginPercent =>
      mrp > 0 ? (margin / mrp) * 100 : 0;

  @override
  void initState() {
    super.initState();

    final data = widget.oldData;

    if (data != null) {
      nameController.text = data['name'] ?? '';
      mrpController.text = '${data['mrp'] ?? ''}';
      wholesaleController.text =
          '${data['wholesalePrice'] ?? ''}';
      descriptionController.text = data['description'] ?? '';
      selectedBrandId = data['brandId'];
    } else if (widget.brands.isNotEmpty) {
      selectedBrandId = widget.brands.first.id;
    }
  }

  Future<void> saveProduct() async {
    final name = nameController.text.trim();

    if (name.isEmpty ||
        selectedBrandId == null ||
        mrp <= 0 ||
        wholesale < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter valid product details.'),
        ),
      );
      return;
    }

    if (wholesale > mrp) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Wholesale price cannot exceed MRP.'),
        ),
      );
      return;
    }

    setState(() => saving = true);

    try {
      final brand = widget.brands.firstWhere(
        (item) => item.id == selectedBrandId,
      );

      final productData = {
        'name': name,
        'brandId': brand.id,
        'brandName': brand.data()['name'],
        'mrp': mrp,
        'wholesalePrice': wholesale,
        'margin': margin,
        'marginPercent':
            double.parse(marginPercent.toStringAsFixed(2)),
        'description': descriptionController.text.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

      final collection =
          FirebaseFirestore.instance.collection('products');

      if (widget.productId == null) {
        await collection.add({
          ...productData,
          'createdAt': FieldValue.serverTimestamp(),
        });
      } else {
        await collection.doc(widget.productId).update(productData);
      }

      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Save failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  void dispose() {
    nameController.dispose();
    mrpController.dispose();
    wholesaleController.dispose();
    descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.productId == null ? 'Add Product' : 'Edit Product',
      ),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'Product Name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: selectedBrandId,
                decoration: const InputDecoration(
                  labelText: 'Company / Brand',
                  border: OutlineInputBorder(),
                ),
                items: widget.brands.map((brand) {
                  return DropdownMenuItem<String>(
                    value: brand.id,
                    child: Text(brand.data()['name'] ?? ''),
                  );
                }).toList(),
                onChanged: (value) {
                  setState(() => selectedBrandId = value);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: mrpController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'MRP (₹)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: wholesaleController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Wholesale Price (₹)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                color: Colors.blue.shade50,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Text(
                        'Product Margin: ₹${margin.toStringAsFixed(2)}',
                      ),
                      Text(
                        'Margin Percentage: '
                        '${marginPercent.toStringAsFixed(2)}%',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descriptionController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Product Introduction / Description',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: saving ? null : saveProduct,
          child: saving
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save Product'),
        ),
      ],
    );
  }
}
