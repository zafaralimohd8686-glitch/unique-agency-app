
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class StaffGpsTrackingScreen extends StatefulWidget {
  const StaffGpsTrackingScreen({super.key});

  @override
  State<StaffGpsTrackingScreen> createState() =>
      _StaffGpsTrackingScreenState();
}

class _StaffGpsTrackingScreenState
    extends State<StaffGpsTrackingScreen> {
  final db = FirebaseFirestore.instance;

  static const navy = Color(0xFF08275D);

  Timer? timer;
  String roleFilter = 'All';

  late Stream<QuerySnapshot<Map<String, dynamic>>>
      locationStream;

  @override
  void initState() {
    super.initState();

    locationStream =
        db.collection('staff_live_locations').snapshots();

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

  double number(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '') ?? 0;
  }

  String dateText(dynamic v) {
    if (v is! Timestamp) return 'Not available';

    final d = v.toDate();

    return '${d.day}/${d.month}/${d.year} '
        '${d.hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')}';
  }

  String gpsStatus(Map<String, dynamic> data) {
    if (data['trackingActive'] != true) {
      return 'Inactive';
    }

    final updated = data['updatedAt'];

    if (updated is! Timestamp) {
      return 'No GPS Update';
    }

    final age = DateTime.now().difference(
      updated.toDate(),
    );

    if (age.isNegative ||
        age > const Duration(minutes: 3)) {
      return 'Signal Lost / Stale';
    }

    return 'Recent GPS';
  }

  Color statusColor(String status) {
    if (status == 'Recent GPS') {
      return Colors.green.shade700;
    }

    if (status == 'Inactive') {
      return Colors.grey.shade700;
    }

    return Colors.orange.shade800;
  }

  Widget counter(
    String title,
    int count,
    Color color,
    IconData icon,
  ) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Icon(icon, color: color, size: 28),
              const SizedBox(height: 7),
              Text(
                '$count',
                style: TextStyle(
                  color: color,
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget staffCard(
    Map<String, dynamic> data,
  ) {
    final status = gpsStatus(data);
    final color = statusColor(status);

    final name =
        data['staffName']?.toString() ?? 'Staff';

    final role =
        data['role']?.toString() ?? '';

    final distance =
        number(data['distanceMeters']) / 1000;

    final latitude = data['latitude'];
    final longitude = data['longitude'];

    return Card(
      elevation: 3,
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: color.withOpacity(0.12),
                  child: Icon(
                    Icons.location_on,
                    color: color,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: navy,
                        ),
                      ),
                      Text(
                        role
                            .replaceAll('_', ' ')
                            .toUpperCase(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(),
            Text(
              status,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Distance: ${distance.toStringAsFixed(2)} km',
              style: const TextStyle(
                fontSize: 22,
                color: navy,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Last Update: ${dateText(data['updatedAt'])}',
            ),
            if (status == 'Recent GPS') ...[
              const SizedBox(height: 8),
              Text(
                'Speed: '
                '${number(data['speedKmh']).toStringAsFixed(1)} km/h',
              ),
              Text(
                'GPS Accuracy: '
                '${number(data['accuracy']).toStringAsFixed(1)} m',
              ),
              if (latitude is num && longitude is num)
                Text(
                  'Coordinates: '
                  '${latitude.toStringAsFixed(6)}, '
                  '${longitude.toStringAsFixed(6)}',
                ),
            ] else
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Live location unavailable.',
                  style: TextStyle(color: Colors.grey),
                ),
              ),
            const SizedBox(height: 8),
            const Text(
              'Distance is approximate.',
              style: TextStyle(
                color: Colors.grey,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget gpsDashboard() {
    return StreamBuilder<
        QuerySnapshot<Map<String, dynamic>>>(
      stream: locationStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text(
              'GPS Error: ${snapshot.error}',
            ),
          );
        }

        if (!snapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(),
          );
        }

        final all = snapshot.data!.docs
            .map((doc) => doc.data())
            .toList();

        all.sort(
          (a, b) => (a['staffName'] ?? '')
              .toString()
              .compareTo(
                (b['staffName'] ?? '').toString(),
              ),
        );

        final active = all.where(
          (d) => gpsStatus(d) == 'Recent GPS',
        ).length;

        final inactive = all.where(
          (d) => gpsStatus(d) == 'Inactive',
        ).length;

        final stale =
            all.length - active - inactive;

        final filtered = all.where((d) {
          return roleFilter == 'All' ||
              d['role'] == roleFilter;
        }).toList();

        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            const Text(
              'STAFF GPS MONITORING',
              style: TextStyle(
                color: navy,
                fontSize: 21,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                counter(
                  'Recent GPS',
                  active,
                  Colors.green,
                  Icons.gps_fixed,
                ),
                counter(
                  'Inactive',
                  inactive,
                  Colors.grey,
                  Icons.gps_off,
                ),
                counter(
                  'Stale',
                  stale,
                  Colors.orange,
                  Icons.warning_amber,
                ),
              ],
            ),
            const SizedBox(height: 15),
            DropdownButtonFormField<String>(
              value: roleFilter,
              decoration: const InputDecoration(
                labelText: 'Filter Staff Role',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'All',
                  child: Text('All Staff'),
                ),
                DropdownMenuItem(
                  value: 'delivery_boy',
                  child: Text('Delivery Boys'),
                ),
                DropdownMenuItem(
                  value: 'salesman',
                  child: Text('Marketing / Sales Staff'),
                ),
                DropdownMenuItem(
                  value: 'receptionist',
                  child: Text('Receptionists'),
                ),
              ],
              onChanged: (v) {
                if (v != null) {
                  setState(() => roleFilter = v);
                }
              },
            ),
            const SizedBox(height: 15),
            if (snapshot.data!.metadata.isFromCache)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'Offline cached data. '
                  'Live GPS cannot be verified.',
                  style: TextStyle(color: Colors.orange),
                ),
              ),
            if (filtered.isEmpty)
              const Padding(
                padding: EdgeInsets.all(25),
                child: Center(
                  child: Text(
                    'No GPS records available',
                  ),
                ),
              ),
            ...filtered.map(staffCard),
            const SizedBox(height: 10),
            const Center(
              child: Text(
                'Duty hours monitoring only',
                style: TextStyle(color: Colors.grey),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: const Color(0xFFEDF2FA),
      appBar: AppBar(
        title: const Text('Staff GPS Tracking'),
        backgroundColor: navy,
        foregroundColor: Colors.white,
      ),
      body: user == null
          ? const Center(
              child: Text('Please login again'),
            )
          : StreamBuilder<
              DocumentSnapshot<Map<String, dynamic>>>(
              stream: db
                  .collection('users')
                  .doc(user.uid)
                  .snapshots(),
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
                    data['role'] != 'admin' ||
                    data['active'] != true) {
                  return const Center(
                    child: Text('Admin access only'),
                  );
                }

                return gpsDashboard();
              },
            ),
    );
  }
}

