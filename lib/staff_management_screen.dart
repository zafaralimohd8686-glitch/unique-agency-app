
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class StaffManagementScreen extends StatelessWidget {
  const StaffManagementScreen({super.key});

  String roleName(String role) {
    switch (role) {
      case 'receptionist':
        return 'Receptionist';
      case 'salesman':
        return 'Salesman';
      case 'delivery_boy':
        return 'Delivery Boy';
      case 'admin':
        return 'Admin';
      default:
        return role.isEmpty ? 'Not Assigned' : role;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Staff Management'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  'Unable to load staff.\n${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(
              child: Text('No staff accounts found.'),
            );
          }

          final staffList = snapshot.data!.docs.where((doc) {
            final data = doc.data();
            final role = (data['role'] ?? '').toString();

            return [
              'receptionist',
              'salesman',
              'delivery_boy',
            ].contains(role);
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

              final name =
                  (data['name'] ?? 'Staff Member').toString();

              final phone =
                  (data['phone'] ?? '').toString();

              final role =
                  (data['role'] ?? '').toString();

              final active = data['active'] == true;

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  contentPadding: const EdgeInsets.all(12),
                  leading: CircleAvatar(
                    backgroundColor:
                        active ? Colors.green : Colors.grey,
                    child: const Icon(
                      Icons.person,
                      color: Colors.white,
                    ),
                  ),
                  title: Text(
                    name,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Mobile: $phone'),
                        Text('Role: ${roleName(role)}'),
                        const SizedBox(height: 5),
                        Text(
                          active ? 'Status: Active' : 'Status: Inactive',
                          style: TextStyle(
                            color: active
                                ? Colors.green
                                : Colors.red,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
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

