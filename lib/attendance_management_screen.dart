

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';

class AttendanceManagementScreen extends StatefulWidget {
  const AttendanceManagementScreen({super.key});

  @override
  State<AttendanceManagementScreen> createState() =>
      _AttendanceManagementScreenState();
}

class _AttendanceManagementScreenState
    extends State<AttendanceManagementScreen> {
  final FirebaseFirestore db = FirebaseFirestore.instance;

  bool savingLocation = false;

  String formatDate(dynamic value) {
    DateTime? date;

    if (value is Timestamp) {
      date = value.toDate();
    } else if (value is DateTime) {
      date = value;
    } else if (value is String) {
      date = DateTime.tryParse(value);
    }

    if (date == null) return '-';

    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year} '
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
  }

  Future<Position> getCurrentPosition() async {
    bool enabled = await Geolocator.isLocationServiceEnabled();

    if (!enabled) {
      throw Exception('Please turn ON your phone GPS.');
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

    return await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
      ),
    );
  }

  Future<void> saveGodownLocation() async {
    setState(() => savingLocation = true);

    try {
      final position = await getCurrentPosition();

      await db.collection('godown_settings').doc('main').set({
        'latitude': position.latitude,
        'longitude': position.longitude,
        'radiusMeters': 20,
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': FirebaseAuth.instance.currentUser!.uid,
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
        SnackBar(content: Text('Location error: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => savingLocation = false);
      }
    }
  }

  Widget sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 10),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget godownLocationCard() {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: db.collection('godown_settings').doc('main').snapshots(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data();

        return Card(
          elevation: 2,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.location_on, color: Colors.blue),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Godown GPS Location',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData)
                  const CircularProgressIndicator()
                else if (data == null)
                  const Text('Godown location not saved yet.')
                else ...[
                  Text('Latitude: ${data['latitude']}'),
                  Text('Longitude: ${data['longitude']}'),
                  Text('Attendance Radius: ${data['radiusMeters']} meters'),
                  Text('Last Updated: ${formatDate(data['updatedAt'])}'),
                ],
                const SizedBox(height: 15),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: savingLocation ? null : saveGodownLocation,
                    icon: const Icon(Icons.my_location),
                    label: Text(
                      savingLocation
                          ? 'Getting GPS Location...'
                          : 'Save Current Godown Location',
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                const Text(
                  'Admin: Stand at the actual godown before saving its GPS location.',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.black54,
                  ),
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
          return Text('Attendance error: ${snapshot.error}');
        }

        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final records = snapshot.data!.docs;

        if (records.isEmpty) {
          return const Text('No attendance records available.');
        }

        return Column(
          children: records.map((record) {
            final data = record.data();

            final name = (data['staffName'] ?? 'Unknown').toString();
            final role = (data['role'] ?? '').toString();
            final checkIn = formatDate(data['checkInAt']);
            final checkOut = formatDate(data['checkOutAt']);

            final checkInSelfie =
                (data['checkInSelfieUrl'] ?? '').toString();

            final checkOutSelfie =
                (data['checkOutSelfieUrl'] ?? '').toString();

            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(12),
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
                    Text(role),
                    const Divider(),
                    Text('Check-in: $checkIn'),
                    Text('Check-out: $checkOut'),
                    const SizedBox(height: 8),
                    if (checkInSelfie.isNotEmpty)
                      TextButton.icon(
                        onPressed: () => showSelfie(
                          context,
                          checkInSelfie,
                          'Check-in Selfie',
                        ),
                        icon: const Icon(Icons.camera_alt),
                        label: const Text('View Check-in Selfie'),
                      ),
                    if (checkOutSelfie.isNotEmpty)
                      TextButton.icon(
                        onPressed: () => showSelfie(
                          context,
                          checkOutSelfie,
                          'Check-out Selfie',
                        ),
                        icon: const Icon(Icons.camera_alt),
                        label: const Text('View Check-out Selfie'),
                      ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  void showSelfie(
    BuildContext context,
    String url,
    String title,
  ) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Image.network(
          url,
          errorBuilder: (_, __, ___) =>
              const Text('Unable to load image.'),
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

  Widget leaveRequests() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db
          .collection('leave_requests')
          .orderBy('createdAt', descending: true)
          .limit(100)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Text('Leave error: ${snapshot.error}');
        }

        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final requests = snapshot.data!.docs;

        if (requests.isEmpty) {
          return const Text('No leave requests available.');
        }

        return Column(
          children: requests.map((request) {
            final data = request.data();

            final status =
                (data['status'] ?? 'pending').toString();

            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (data['staffName'] ?? 'Unknown').toString(),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    Text('Role: ${data['role'] ?? '-'}'),
                    Text('From: ${formatDate(data['fromDate'])}'),
                    Text('To: ${formatDate(data['toDate'])}'),
                    Text('Reason: ${data['reason'] ?? '-'}'),
                    const SizedBox(height: 8),
                    Text(
                      'Status: ${status.toUpperCase()}',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: status == 'approved'
                            ? Colors.green
                            : status == 'rejected'
                                ? Colors.red
                                : Colors.orange,
                      ),
                    ),
                    if (status == 'pending') ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green,
                              ),
                              onPressed: () => updateLeaveStatus(
                                request.id,
                                'approved',
                              ),
                              child: const Text('Approve'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red,
                              ),
                              onPressed: () => updateLeaveStatus(
                                request.id,
                                'rejected',
                              ),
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
          }).toList(),
        );
      },
    );
  }

  Future<void> updateLeaveStatus(
    String id,
    String status,
  ) async {
    try {
      await db.collection('leave_requests').doc(id).update({
        'status': status,
        'reviewedAt': FieldValue.serverTimestamp(),
        'reviewedBy': FirebaseAuth.instance.currentUser!.uid,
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Attendance Management'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          godownLocationCard(),
          sectionTitle('Staff Attendance'),
          attendanceList(),
          sectionTitle('Leave Management'),
          leaveRequests(),
        ],
      ),
    );
  }
}
