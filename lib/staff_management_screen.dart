
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class StaffManagementScreen extends StatefulWidget {
  const StaffManagementScreen({super.key});

  @override
  State<StaffManagementScreen> createState() =>
      _StaffManagementScreenState();
}

class _StaffManagementScreenState
    extends State<StaffManagementScreen> {
  final FirebaseFirestore db = FirebaseFirestore.instance;

  final List<String> roles = [
    'receptionist',
    'salesman',
    'delivery_boy',
  ];

  String roleName(String role) {
    switch (role) {
      case 'receptionist':
        return 'Receptionist';
      case 'salesman':
        return 'Salesman';
      case 'delivery_boy':
        return 'Delivery Boy';
      default:
        return role;
    }
  }

  Future<void> openStaffForm({
    String? uid,
    Map<String, dynamic>? data,
  }) async {
    final isEdit = data != null;

    final uidController =
        TextEditingController(text: uid ?? '');
    final nameController = TextEditingController(
        text: data?['name']?.toString() ?? '');
    final phoneController = TextEditingController(
        text: data?['phone']?.toString() ?? '');

    String selectedRole =
        roles.contains(data?['role'])
            ? data!['role'] as String
            : 'salesman';

    final formKey = GlobalKey<FormState>();

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(isEdit ? 'Edit Staff' : 'Add Staff'),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!isEdit)
                        TextFormField(
                          controller: uidController,
                          decoration: const InputDecoration(
                            labelText: 'Firebase Auth UID',
                            hintText: 'Enter staff UID',
                          ),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                                  ? 'UID is required'
                                  : null,
                        ),
                      TextFormField(
                        controller: nameController,
                        decoration: const InputDecoration(
                          labelText: 'Staff Name',
                        ),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                                ? 'Name is required'
                                : null,
                      ),
                      TextFormField(
                        controller: phoneController,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Mobile Number',
                        ),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                                ? 'Mobile number is required'
                                : null,
                      ),
                      const SizedBox(height: 15),
                      DropdownButtonFormField<String>(
                        value: selectedRole,
                        decoration: const InputDecoration(
                          labelText: 'Select Role',
                        ),
                        items: roles.map((role) {
                          return DropdownMenuItem(
                            value: role,
                            child: Text(roleName(role)),
                          );
                        }).toList(),
                        onChanged: (value) {
                          if (value != null) {
                            setDialogState(() {
                              selectedRole = value;
                            });
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () =>
                      Navigator.pop(dialogContext, false),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    if (formKey.currentState!.validate()) {
                      Navigator.pop(dialogContext, true);
                    }
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    if (result == true) {
      final staffUid = isEdit ? uid! : uidController.text.trim();

      try {
        await db.collection('users').doc(staffUid).set({
          'name': nameController.text.trim(),
          'phone': phoneController.text.trim(),
          'role': selectedRole,
          'active': data?['active'] ?? true,
        }, SetOptions(merge: true));

        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isEdit ? 'Staff updated successfully' :
                  'Staff details added successfully',
            ),
          ),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }

    uidController.dispose();
    nameController.dispose();
    phoneController.dispose();
  }

  Future<void> changeStatus(String uid, bool active) async {
    try {
      await db.collection('users').doc(uid).update({
        'active': active,
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Status update failed: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Staff Management'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openStaffForm(),
        icon: const Icon(Icons.person_add),
        label: const Text('Add Staff'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db.collection('users').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text('Unable to load staff: ${snapshot.error}'),
            );
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          final staffList = snapshot.data!.docs.where((doc) {
            final role = doc.data()['role']?.toString() ?? '';
            return roles.contains(role);
          }).toList();

          if (staffList.isEmpty) {
            return const Center(
              child: Text('No staff accounts found.'),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: staffList.length,
            itemBuilder: (context, index) {
              final staff = staffList[index];
              final data = staff.data();
              final active = data['active'] == true;

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor:
                        active ? Colors.green : Colors.grey,
                    child: const Icon(
                      Icons.person,
                      color: Colors.white,
                    ),
                  ),
                  title: Text(
                    data['name']?.toString() ?? 'Staff Member',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(
                    'Mobile: ${data['phone'] ?? ''}\n'
                    'Role: ${roleName(data['role'] ?? '')}\n'
                    'Status: ${active ? 'Active' : 'Inactive'}',
                  ),
                  isThreeLine: true,
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'edit') {
                        openStaffForm(
                          uid: staff.id,
                          data: data,
                        );
                      }
                      if (value == 'status') {
                        changeStatus(staff.id, !active);
                      }
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: 'edit',
                        child: Text('Edit Staff'),
                      ),
                      PopupMenuItem(
                        value: 'status',
                        child: Text(
                          active ? 'Deactivate' : 'Activate',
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
  }
}
