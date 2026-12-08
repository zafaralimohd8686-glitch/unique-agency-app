
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class RetailerScreen extends StatelessWidget {
  const RetailerScreen({super.key});

  final FirebaseFirestore db = FirebaseFirestore.instance;

  Future<void> saveRetailer({
    required String name,
    required String shopName,
    required String mobile,
    required String address,
  }) async {
    await db.collection('retailers').add({
      'name': name.trim(),
      'shopName': shopName.trim(),
      'mobile': mobile.trim(),
      'address': address.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteRetailer(String id) async {
    await db.collection('retailers').doc(id).delete();
  }

  void openRetailerForm(BuildContext context) {
    final nameController = TextEditingController();
    final shopController = TextEditingController();
    final mobileController = TextEditingController();
    final addressController = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add New Retailer'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'Retailer Name',
                ),
              ),
              TextField(
                controller: shopController,
                decoration: const InputDecoration(
                  labelText: 'Shop Name',
                ),
              ),
              TextField(
                controller: mobileController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Mobile Number',
                ),
              ),
              TextField(
                controller: addressController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Full Shop Address',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (nameController.text.trim().isEmpty ||
                  shopController.text.trim().isEmpty ||
                  mobileController.text.trim().isEmpty ||
                  addressController.text.trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Please fill all details'),
                  ),
                );
                return;
              }

              if (mobileController.text.trim().length != 10) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Enter a valid 10 digit mobile number'),
                  ),
                );
                return;
              }

              try {
                await saveRetailer(
                  name: nameController.text,
                  shopName: shopController.text,
                  mobile: mobileController.text,
                  address: addressController.text,
                );

                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext);
                }

                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Retailer saved successfully'),
                    ),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Error: $e')),
                  );
                }
              } finally {
                nameController.dispose();
                shopController.dispose();
                mobileController.dispose();
                addressController.dispose();
              }
            },
            child: const Text('Save Retailer'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Retailer Management'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openRetailerForm(context),
        icon: const Icon(Icons.person_add),
        label: const Text('Add Retailer'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db.collection('retailers')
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

          final retailers = snapshot.data!.docs;

          if (retailers.isEmpty) {
            return const Center(
              child: Text('No Retailers Added Yet'),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 90),
            itemCount: retailers.length,
            itemBuilder: (context, index) {
              final retailer = retailers[index];
              final data = retailer.data();

              return Card(
                margin: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                child: ListTile(
                  leading: const CircleAvatar(
                    child: Icon(Icons.store),
                  ),
                  title: Text(
                    (data['shopName'] ?? '').toString(),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(
                    'Name: ${data['name'] ?? ''}\n'
                    'Mobile: ${data['mobile'] ?? ''}\n'
                    'Address: ${data['address'] ?? ''}',
                  ),
                  isThreeLine: true,
                  trailing: IconButton(
                    icon: const Icon(
                      Icons.delete,
                      color: Colors.red,
                    ),
                    onPressed: () async {
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          title: const Text('Delete Retailer?'),
                          content: const Text(
                            'Are you sure you want to delete this retailer?',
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
                        ),
                      );

                      if (confirm == true) {
                        try {
                          await deleteRetailer(retailer.id);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Retailer deleted'),
                              ),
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
                    },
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

