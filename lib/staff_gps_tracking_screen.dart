
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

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

  final MapController mapController = MapController();

  Timer? timer;

  String roleFilter = 'All';

  bool refreshing = false;
  bool showMap = true;
  bool mapReady = false;

  late Stream<QuerySnapshot<Map<String, dynamic>>>
      locationStream;

  late Stream<QuerySnapshot<Map<String, dynamic>>>
      attendanceStream;

  late Stream<QuerySnapshot<Map<String, dynamic>>>
      usersStream;

  Stream<DocumentSnapshot<Map<String, dynamic>>>?
      adminStream;

  @override
  void initState() {
    super.initState();

    final user = FirebaseAuth.instance.currentUser;

    if (user != null) {
      adminStream = db
          .collection('users')
          .doc(user.uid)
          .snapshots(
            includeMetadataChanges: true,
          );
    }

    initializeStreams();

    timer = Timer.periodic(
      const Duration(seconds: 15),
      (_) {
        if (mounted) setState(() {});
      },
    );
  }

  void initializeStreams() {
    locationStream = db
        .collection('staff_live_locations')
        .snapshots(
          includeMetadataChanges: true,
        );

    attendanceStream = db
        .collection('attendance')
        .where(
          'checkInAt',
          isGreaterThan: Timestamp.fromDate(
            DateTime.now().subtract(
              const Duration(hours: 24),
            ),
          ),
        )
        .snapshots(
          includeMetadataChanges: true,
        );

    usersStream = db
        .collection('users')
        .where('active', isEqualTo: true)
        .snapshots(
          includeMetadataChanges: true,
        );
  }

  @override
  void dispose() {
    timer?.cancel();
    mapController.dispose();
    super.dispose();
  }

  double number(dynamic v) {
    if (v is num) return v.toDouble();

    return double.tryParse(
          v?.toString() ?? '',
        ) ??
        0;
  }

  String dateText(dynamic v) {
    if (v is! Timestamp) {
      return 'Not available';
    }

    final d = v.toDate().toLocal();

    return '${d.day}/${d.month}/${d.year} '
        '${d.hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')}';
  }

  Future<void> refreshGps() async {
    if (refreshing) return;

    setState(() => refreshing = true);

    try {
      await db
          .collection('staff_live_locations')
          .get(
            const GetOptions(
              source: Source.server,
            ),
          )
          .timeout(
            const Duration(seconds: 15),
          );

      if (!mounted) return;

      setState(() {
        mapReady = false;
        initializeStreams();
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Firebase server connection successful',
          ),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Server connection failed: $e',
          ),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => refreshing = false);
      }
    }
  }

  bool validDuty(
    Map<String, dynamic>? attendance,
    String uid,
  ) {
    if (attendance == null) return false;

    if (attendance['staffId'] != uid) {
      return false;
    }

    if (attendance['checkOutAt'] != null) {
      return false;
    }

    final checkIn = attendance['checkInAt'];

    if (checkIn is! Timestamp) {
      return false;
    }

    final age = DateTime.now().difference(
      checkIn.toDate(),
    );

    return !age.isNegative &&
        age < const Duration(hours: 24);
  }

  bool validCoordinates(
    Map<String, dynamic> data,
  ) {
    final lat = data['latitude'];
    final lng = data['longitude'];

    return lat is num &&
        lng is num &&
        lat.isFinite &&
        lng.isFinite &&
        lat >= -85 &&
        lat <= 85 &&
        lng >= -180 &&
        lng <= 180;
  }

  LatLng locationPoint(
    Map<String, dynamic> data,
  ) {
    return LatLng(
      number(data['latitude']),
      number(data['longitude']),
    );
  }

  String gpsStatus(
    Map<String, dynamic> data,
    Map<String, dynamic>? attendance,
    bool serverVerified,
  ) {
    if (!serverVerified) {
      return 'Offline / Unverified';
    }

    final uid =
        data['staffId']?.toString() ?? '';

    if (!validDuty(attendance, uid)) {
      return 'Inactive';
    }

    if (attendance?['role'] != data['role']) {
      return 'Inactive';
    }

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

    if (!validCoordinates(data)) {
      return 'No GPS Update';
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

  Color roleColor(String role) {
    switch (role) {
      case 'delivery_boy':
        return Colors.blue.shade700;

      case 'salesman':
        return Colors.orange.shade800;

      case 'receptionist':
        return Colors.purple.shade700;

      default:
        return Colors.green.shade700;
    }
  }

  IconData roleIcon(String role) {
    switch (role) {
      case 'delivery_boy':
        return Icons.delivery_dining;

      case 'salesman':
        return Icons.directions_bike;

      case 'receptionist':
        return Icons.person_pin_circle;

      default:
        return Icons.location_on;
    }
  }

  Widget counter(
    String title,
    int count,
    Color color,
    IconData icon,
  ) {
    return Expanded(
      child: Card(
        elevation: 2,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Icon(
                icon,
                color: color,
                size: 28,
              ),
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
                style: const TextStyle(
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget connectionBanner(
    bool serverVerified,
  ) {
    final color = serverVerified
        ? Colors.green.shade700
        : Colors.orange.shade800;

    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.09),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: color.withOpacity(0.3),
        ),
      ),
      child: Row(
        children: [
          Icon(
            serverVerified
                ? Icons.cloud_done_rounded
                : Icons.cloud_off_rounded,
            color: color,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              serverVerified
                  ? 'Firebase server data verified'
                  : 'Waiting for server verification. '
                      'Cached data only.',
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> openMapAttribution() async {
    try {
      final opened = await launchUrl(
        Uri.parse(
          'https://www.openstreetmap.org/copyright',
        ),
        mode: LaunchMode.externalApplication,
      );

      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Unable to open map attribution',
            ),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Unable to open map attribution',
          ),
        ),
      );
    }
  }

  void focusAllStaff(
    List<Map<String, dynamic>> activeStaff,
  ) {
    if (!mapReady || activeStaff.isEmpty) {
      return;
    }

    final points = activeStaff
        .map(locationPoint)
        .toList();

    final first = points.first;

    final sameLocation = points.every(
      (p) =>
          p.latitude == first.latitude &&
          p.longitude == first.longitude,
    );

    if (points.length == 1 || sameLocation) {
      mapController.move(first, 16);
      return;
    }

    mapController.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(points),
        padding: const EdgeInsets.all(60),
        maxZoom: 17,
      ),
    );
  }

  void focusStaff(
    Map<String, dynamic> data,
  ) {
    if (!mapReady ||
        !showMap ||
        !validCoordinates(data)) {
      return;
    }

    mapController.move(
      locationPoint(data),
      17,
    );
  }

  Widget mapLegend(
    String title,
    Color color,
    IconData icon,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          color: color,
          size: 17,
        ),
        const SizedBox(width: 4),
        Text(
          title,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget liveMap(
    List<Map<String, dynamic>> activeStaff,
    bool serverVerified,
  ) {
    final markers = activeStaff.map((data) {
      final name =
          data['staffName']?.toString() ??
              'Staff';

      final role =
          data['role']?.toString() ?? '';

      final color = roleColor(role);

      return Marker(
        point: locationPoint(data),
        width: 120,
        height: 76,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              constraints: const BoxConstraints(
                maxWidth: 118,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius:
                    BorderRadius.circular(8),
                border: Border.all(
                  color: color,
                ),
              ),
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white,
                  width: 3,
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 5,
                  ),
                ],
              ),
              child: Icon(
                roleIcon(role),
                color: Colors.white,
                size: 24,
              ),
            ),
          ],
        ),
      );
    }).toList();

    final initialPoint = activeStaff.isNotEmpty
        ? locationPoint(activeStaff.first)
        : const LatLng(18.6725, 78.0941);

    return Card(
      elevation: 3,
      margin: const EdgeInsets.only(bottom: 15),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.map_rounded,
                  color: navy,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'LIVE STAFF MAP',
                    style: TextStyle(
                      color: navy,
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: showMap
                      ? 'Hide Map'
                      : 'Show Map',
                  onPressed: () {
                    setState(() {
                      showMap = !showMap;
                      mapReady = false;
                    });
                  },
                  icon: Icon(
                    showMap
                        ? Icons.visibility_off
                        : Icons.visibility,
                    color: navy,
                  ),
                ),
              ],
            ),

            Text(
              '${activeStaff.length} staff with '
              'recent verified GPS',
              style: const TextStyle(
                color: Colors.grey,
                fontSize: 12,
              ),
            ),

            const SizedBox(height: 10),

            if (showMap && serverVerified)
              SizedBox(
                height: 330,
                child: ClipRRect(
                  borderRadius:
                      BorderRadius.circular(12),
                  child: Stack(
                    children: [
                      FlutterMap(
                        mapController: mapController,
                        options: MapOptions(
                          initialCenter: initialPoint,
                          initialZoom:
                              activeStaff.isNotEmpty
                                  ? 15
                                  : 12,
                          minZoom: 3,
                          maxZoom: 19,
                          onMapReady: () {
                            if (!mounted) return;

                            mapReady = true;

                            WidgetsBinding.instance
                                .addPostFrameCallback(
                              (_) {
                                if (mounted &&
                                    mapReady &&
                                    showMap) {
                                  focusAllStaff(
                                    activeStaff,
                                  );
                                }
                              },
                            );
                          },
                        ),
                        children: [
                          TileLayer(
                            urlTemplate:
                                'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName:
                                'com.uniqueagency.app',
                            maxNativeZoom: 19,
                          ),

                          MarkerLayer(
                            markers: markers,
                          ),
                        ],
                      ),

                      Positioned(
                        right: 10,
                        top: 10,
                        child: Material(
                          color: Colors.white,
                          elevation: 3,
                          borderRadius:
                              BorderRadius.circular(10),
                          child: Column(
                            children: [
                              IconButton(
                                tooltip: 'Show All Staff',
                                onPressed: () =>
                                    focusAllStaff(
                                  activeStaff,
                                ),
                                icon: const Icon(
                                  Icons.my_location,
                                  color: navy,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Zoom In',
                                onPressed: () {
                                  if (!mapReady) return;

                                  final camera =
                                      mapController.camera;

                                  mapController.move(
                                    camera.center,
                                    (camera.zoom + 1)
                                        .clamp(3.0, 19.0)
                                        .toDouble(),
                                  );
                                },
                                icon: const Icon(
                                  Icons.add,
                                  color: navy,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Zoom Out',
                                onPressed: () {
                                  if (!mapReady) return;

                                  final camera =
                                      mapController.camera;

                                  mapController.move(
                                    camera.center,
                                    (camera.zoom - 1)
                                        .clamp(3.0, 19.0)
                                        .toDouble(),
                                  );
                                },
                                icon: const Icon(
                                  Icons.remove,
                                  color: navy,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      if (activeStaff.isEmpty)
                        Positioned(
                          top: 12,
                          left: 10,
                          right: 65,
                          child: Container(
                            padding:
                                const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius:
                                  BorderRadius.circular(9),
                            ),
                            child: const Text(
                              'No active staff GPS available',
                              style: TextStyle(
                                fontSize: 12,
                                color: navy,
                                fontWeight:
                                    FontWeight.bold,
                              ),
                            ),
                          ),
                        ),

                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Material(
                          color: Colors.white,
                          child: InkWell(
                            onTap: openMapAttribution,
                            child: const Padding(
                              padding: EdgeInsets.all(5),
                              child: Text(
                                '© OpenStreetMap contributors',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Colors.black87,
                                  decoration:
                                      TextDecoration.underline,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            if (showMap && !serverVerified)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(
                  child: Text(
                    'Map hidden until server '
                    'data is verified.',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),

            const SizedBox(height: 12),

            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                mapLegend(
                  'Delivery',
                  Colors.blue.shade700,
                  Icons.delivery_dining,
                ),
                mapLegend(
                  'Marketing',
                  Colors.orange.shade800,
                  Icons.directions_bike,
                ),
                mapLegend(
                  'Receptionist',
                  Colors.purple.shade700,
                  Icons.person_pin_circle,
                ),
              ],
            ),

            const SizedBox(height: 8),

            const Text(
              'Only recent, verified duty locations '
              'are displayed. GPS updates may be delayed.',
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

  Widget staffCard(
    Map<String, dynamic> data,
    Map<String, dynamic>? attendance,
    bool serverVerified,
  ) {
    final status = gpsStatus(
      data,
      attendance,
      serverVerified,
    );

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
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor:
                      color.withOpacity(0.12),
                  child: Icon(
                    roleIcon(role),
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
                          fontWeight:
                              FontWeight.bold,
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

            Row(
              children: [
                Icon(
                  status == 'Recent GPS'
                      ? Icons.gps_fixed
                      : Icons.gps_off,
                  color: color,
                  size: 18,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    status,
                    style: TextStyle(
                      color: color,
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            Text(
              'Recorded Distance: '
              '${distance.toStringAsFixed(2)} km',
              style: const TextStyle(
                fontSize: 21,
                color: navy,
                fontWeight: FontWeight.w900,
              ),
            ),

            const SizedBox(height: 8),

            Text(
              'Last Update: '
              '${dateText(data['updatedAt'])}',
            ),

            if (attendance != null) ...[
              const SizedBox(height: 5),

              Text(
                'Check-in: '
                '${dateText(attendance['checkInAt'])}',
              ),

              if (attendance['checkOutAt'] != null)
                Text(
                  'Check-out: '
                  '${dateText(attendance['checkOutAt'])}',
                ),
            ],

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

              if (latitude is num &&
                  longitude is num)
                Text(
                  'Coordinates: '
                  '${latitude.toStringAsFixed(6)}, '
                  '${longitude.toStringAsFixed(6)}',
                ),

              const SizedBox(height: 12),

              if (showMap)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: navy,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () {
                      focusStaff(data);

                      final scrollable =
                          Scrollable.maybeOf(context);

                      scrollable?.position.animateTo(
                        0,
                        duration:
                            const Duration(milliseconds: 400),
                        curve: Curves.easeOut,
                      );
                    },
                    icon: const Icon(
                      Icons.location_searching,
                    ),
                    label: const Text(
                      'Locate Staff on Map',
                    ),
                  ),
                ),
            ] else
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Live location unavailable.',
                  style: TextStyle(
                    color: Colors.grey,
                  ),
                ),
              ),

            const SizedBox(height: 8),

            const Text(
              'Recorded distance is approximate.',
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
      stream: usersStream,
      builder: (context, usersSnapshot) {
        if (usersSnapshot.hasError) {
          return Center(
            child: Text(
              'Staff Error: ${usersSnapshot.error}',
            ),
          );
        }

        if (!usersSnapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(),
          );
        }

        final staffUsers = {
          for (final doc
              in usersSnapshot.data!.docs)
            if ([
              'salesman',
              'delivery_boy',
              'receptionist',
            ].contains(doc.data()['role']))
              doc.id: doc.data(),
        };

        return StreamBuilder<
            QuerySnapshot<Map<String, dynamic>>>(
          stream: attendanceStream,
          builder: (context, attendanceSnapshot) {
            if (attendanceSnapshot.hasError) {
              return Center(
                child: Text(
                  'Attendance Error: '
                  '${attendanceSnapshot.error}',
                ),
              );
            }

            if (!attendanceSnapshot.hasData) {
              return const Center(
                child: CircularProgressIndicator(),
              );
            }

            final attendanceRecords = {
              for (final doc
                  in attendanceSnapshot.data!.docs)
                doc.id: doc.data(),
            };

            return StreamBuilder<
                QuerySnapshot<Map<String, dynamic>>>(
              stream: locationStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding:
                          const EdgeInsets.all(20),
                      child: Text(
                        'GPS Error: ${snapshot.error}',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }

                if (!snapshot.hasData) {
                  return const Center(
                    child:
                        CircularProgressIndicator(),
                  );
                }

                final serverVerified =
                    !snapshot.data!.metadata.isFromCache &&
                    !snapshot.data!.metadata.hasPendingWrites &&
                    !attendanceSnapshot.data!.metadata.isFromCache &&
                    !attendanceSnapshot.data!.metadata.hasPendingWrites &&
                    !usersSnapshot.data!.metadata.isFromCache &&
                    !usersSnapshot.data!.metadata.hasPendingWrites;

                final all = snapshot.data!.docs
                    .where((doc) {
                      final data = doc.data();

                      return data['staffId'] == doc.id &&
                          staffUsers.containsKey(doc.id) &&
                          staffUsers[doc.id]?['role'] ==
                              data['role'];
                    })
                    .map((doc) => doc.data())
                    .toList();

                all.sort(
                  (a, b) => (a['staffName'] ?? '')
                      .toString()
                      .compareTo(
                        (b['staffName'] ?? '')
                            .toString(),
                      ),
                );

                Map<String, dynamic>? duty(
                  Map<String, dynamic> data,
                ) {
                  return attendanceRecords[
                    data['attendanceId']
                            ?.toString() ??
                        ''
                  ];
                }

                String status(
                  Map<String, dynamic> data,
                ) {
                  return gpsStatus(
                    data,
                    duty(data),
                    serverVerified,
                  );
                }

                final active = all.where(
                  (d) => status(d) == 'Recent GPS',
                ).length;

                final inactive = all.where(
                  (d) => status(d) == 'Inactive',
                ).length;

                final stale =
                    all.length - active - inactive;

                final filtered = all.where((d) {
                  return roleFilter == 'All' ||
                      d['role'] == roleFilter;
                }).toList();

                final activeStaff = filtered.where(
                  (d) => status(d) == 'Recent GPS',
                ).toList();

                if (!serverVerified) {
                  mapReady = false;
                }

                return RefreshIndicator(
                  onRefresh: refreshGps,
                  child: ListView(
                    physics:
                        const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(12),
                    children: [
                      const Text(
                        'STAFF GPS MONITORING',
                        style: TextStyle(
                          color: navy,
                          fontSize: 21,
                          fontWeight:
                              FontWeight.w900,
                        ),
                      ),

                      const SizedBox(height: 12),

                      connectionBanner(
                        serverVerified,
                      ),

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
                            'Unverified / Stale',
                            stale,
                            Colors.orange,
                            Icons.warning_amber,
                          ),
                        ],
                      ),

                      const SizedBox(height: 15),

                      DropdownButtonFormField<String>(
                        value: roleFilter,
                        decoration:
                            const InputDecoration(
                          labelText:
                              'Filter Staff Role',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'All',
                            child: Text('All Staff'),
                          ),

                          DropdownMenuItem(
                            value: 'delivery_boy',
                            child: Text(
                              'Delivery Boys',
                            ),
                          ),

                          DropdownMenuItem(
                            value: 'salesman',
                            child: Text(
                              'Marketing / Sales Staff',
                            ),
                          ),

                          DropdownMenuItem(
                            value: 'receptionist',
                            child: Text(
                              'Receptionists',
                            ),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            setState(
                              () => roleFilter = v,
                            );
                          }
                        },
                      ),

                      const SizedBox(height: 15),

                      liveMap(
                        activeStaff,
                        serverVerified,
                      ),

                      const Padding(
                        padding:
                            EdgeInsets.only(bottom: 10),
                        child: Text(
                          'STAFF GPS DETAILS',
                          style: TextStyle(
                            color: navy,
                            fontSize: 17,
                            fontWeight:
                                FontWeight.w900,
                          ),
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

                      ...filtered.map(
                        (data) => staffCard(
                          data,
                          duty(data),
                          serverVerified,
                        ),
                      ),

                      const SizedBox(height: 10),

                      const Center(
                        child: Text(
                          'Duty hours monitoring only',
                          style: TextStyle(
                            color: Colors.grey,
                          ),
                        ),
                      ),

                      const SizedBox(height: 20),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final user =
        FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor:
          const Color(0xFFEDF2FA),

      appBar: AppBar(
        title: const Text(
          'Staff GPS Tracking',
        ),
        backgroundColor: navy,
        foregroundColor: Colors.white,
        actions: [
          if (user != null)
            StreamBuilder<
                DocumentSnapshot<Map<String, dynamic>>>(
              stream: adminStream,
              builder: (context, snapshot) {
                final data =
                    snapshot.data?.data();

                final allowed =
                    !snapshot.hasError &&
                    data?['role'] == 'admin' &&
                    data?['active'] == true;

                if (!allowed) {
                  return const SizedBox.shrink();
                }

                return refreshing
                    ? const Padding(
                        padding: EdgeInsets.all(15),
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child:
                              CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                      )
                    : IconButton(
                        tooltip: 'Refresh GPS',
                        onPressed: refreshGps,
                        icon: const Icon(
                          Icons.refresh_rounded,
                        ),
                      );
              },
            ),
        ],
      ),

      body: user == null
          ? const Center(
              child: Text(
                'Please login again',
              ),
            )
          : StreamBuilder<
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
                    child:
                        CircularProgressIndicator(),
                  );
                }

                final data =
                    snapshot.data!.data();

                if (data == null ||
                    data['role'] != 'admin' ||
                    data['active'] != true) {
                  mapReady = false;

                  return const Center(
                    child: Text(
                      'Admin access only',
                    ),
                  );
                }

                if (snapshot.data!.metadata.isFromCache ||
                    snapshot.data!.metadata.hasPendingWrites) {
                  mapReady = false;

                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'Waiting for server verification '
                        'of Admin access.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }

                return gpsDashboard();
              },
            ),
    );
  }
}
