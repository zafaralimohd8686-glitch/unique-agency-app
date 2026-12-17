
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'staff_route_history_screen.dart';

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
  static const gold = Color(0xFFFFD66B);

  final MapController mapController = MapController();
  final ScrollController scrollController = ScrollController();

  Timer? timer;

  String roleFilter = 'All';

  bool refreshing = false;
  bool showMap = true;
  bool mapReady = false;

  String? adminUid;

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

    adminUid = user?.uid;

    if (user != null) {
      adminStream = db
          .collection('users')
          .doc(user.uid)
          .snapshots(includeMetadataChanges: true);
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
        .snapshots(includeMetadataChanges: true);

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
        .snapshots(includeMetadataChanges: true);

    usersStream = db
        .collection('users')
        .where('active', isEqualTo: true)
        .snapshots(includeMetadataChanges: true);
  }

  @override
  void dispose() {
    timer?.cancel();
    mapController.dispose();
    scrollController.dispose();
    super.dispose();
  }

  double number(dynamic v) {
    final result = v is num
        ? v.toDouble()
        : double.tryParse(v?.toString() ?? '') ?? 0.0;

    return result.isFinite ? result : 0.0;
  }

  String dateText(dynamic v) {
    if (v is! Timestamp) return 'Not available';

    final d = v.toDate().toLocal();

    return '${d.day}/${d.month}/${d.year} '
        '${d.hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')}';
  }

  void notify(String message, {bool error = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor:
            error ? Colors.red : Colors.green,
      ),
    );
  }

  // ==========================================
  // FIREBASE SERVER VERIFICATION
  // ==========================================

  bool verified(SnapshotMetadata metadata) {
    return !metadata.isFromCache &&
        !metadata.hasPendingWrites;
  }

  Future<void> refreshGps() async {
    if (refreshing) return;

    setState(() => refreshing = true);

    try {
      await db
          .collection('staff_live_locations')
          .get(
            const GetOptions(source: Source.server),
          )
          .timeout(const Duration(seconds: 15));

      if (!mounted) return;

      setState(() {
        mapReady = false;
        initializeStreams();
      });

      notify('Firebase server connection successful');
    } catch (e) {
      notify(
        'Server connection failed: $e',
        error: true,
      );
    } finally {
      if (mounted) {
        setState(() => refreshing = false);
      }
    }
  }

  // ==========================================
  // ROUTE HISTORY AND DISTANCE REPORT
  // ==========================================

  Future<void> openRouteHistory() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null || user.uid != adminUid) {
      notify('Please login again', error: true);
      return;
    }

    try {
      final admin = await db
          .collection('users')
          .doc(user.uid)
          .get(
            const GetOptions(source: Source.server),
          )
          .timeout(const Duration(seconds: 15));

      final data = admin.data();

      if (!verified(admin.metadata) ||
          data == null ||
          data['active'] != true ||
          data['role'] != 'admin' ||
          FirebaseAuth.instance.currentUser?.uid !=
              user.uid) {
        notify('Admin access required', error: true);
        return;
      }

      if (!mounted) return;

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              const StaffRouteHistoryScreen(),
        ),
      );
    } catch (e) {
      notify(
        'Unable to verify Admin access: $e',
        error: true,
      );
    }
  }

  Widget routeHistoryButton() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: openRouteHistory,
          icon: const Icon(
            Icons.route_rounded,
            size: 28,
          ),
          label: const Padding(
            padding: EdgeInsets.symmetric(vertical: 15),
            child: Text(
              'Route History & Distance Report',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: navy,
            foregroundColor: gold,
            elevation: 4,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // ATTENDANCE AND GPS VALIDATION
  // ==========================================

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

    if (checkIn is! Timestamp) return false;

    final age = DateTime.now().difference(
      checkIn.toDate(),
    );

    return !age.isNegative &&
        age < const Duration(hours: 24);
  }

  bool validCoordinates(Map<String, dynamic> data) {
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

  LatLng locationPoint(Map<String, dynamic> data) {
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

    final uid = data['staffId']?.toString() ?? '';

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

  // ==========================================
  // LIVE COUNTERS
  // ==========================================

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
          padding: const EdgeInsets.all(10),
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

  Widget connectionBanner(bool serverVerified) {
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
                  : 'Offline: Live GPS cannot be verified',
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

  // ==========================================
  // MAP CONTROLS
  // ==========================================

  Future<void> openMapAttribution() async {
    try {
      final opened = await launchUrl(
        Uri.parse(
          'https://www.openstreetmap.org/copyright',
        ),
        mode: LaunchMode.externalApplication,
      );

      if (!opened) {
        notify(
          'Unable to open map attribution',
          error: true,
        );
      }
    } catch (_) {
      notify(
        'Unable to open map attribution',
        error: true,
      );
    }
  }

  void focusAllStaff(
    List<Map<String, dynamic>> activeStaff,
  ) {
    if (!mapReady || !showMap || activeStaff.isEmpty) {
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

  void focusStaff(Map<String, dynamic> data) {
    if (!mapReady ||
        !showMap ||
        !validCoordinates(data)) {
      return;
    }

    mapController.move(locationPoint(data), 17);

    if (scrollController.hasClients) {
      scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOut,
      );
    }
  }

  void changeZoom(double amount) {
    if (!mapReady || !showMap) return;

    final camera = mapController.camera;

    mapController.move(
      camera.center,
      (camera.zoom + amount)
          .clamp(3.0, 19.0)
          .toDouble(),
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
        Icon(icon, color: color, size: 17),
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

  // ==========================================
  // LIVE STAFF MAP
  // ==========================================

  Widget liveMap(
    List<Map<String, dynamic>> activeStaff,
    bool serverVerified,
  ) {
    final markers = activeStaff.map((data) {
      final name =
          data['staffName']?.toString() ?? 'Staff';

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
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: color),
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
          crossAxisAlignment: CrossAxisAlignment.start,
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

            if (!serverVerified)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(
                  child: Text(
                    'Offline: Live GPS cannot be verified.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.orange,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              )
            else if (showMap)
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
                        top: 10,
                        right: 10,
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
                                onPressed: () =>
                                    changeZoom(1),
                                icon: const Icon(
                                  Icons.add,
                                  color: navy,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Zoom Out',
                                onPressed: () =>
                                    changeZoom(-1),
                                icon: const Icon(
                                  Icons.remove,
                                  color: navy,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Material(
                          color: Colors.white70,
                          child: InkWell(
                            onTap: openMapAttribution,
                            child: const Padding(
                              padding: EdgeInsets.all(5),
                              child: Text(
                                '© OpenStreetMap contributors',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: navy,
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

            if (serverVerified &&
                showMap &&
                activeStaff.isEmpty)
              const Padding(
                padding: EdgeInsets.all(10),
                child: Text(
                  'No staff with recent verified GPS.',
                  style: TextStyle(
                    color: Colors.orange,
                  ),
                ),
              ),

            const SizedBox(height: 12),

            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                mapLegend(
                  'Delivery Boy',
                  roleColor('delivery_boy'),
                  roleIcon('delivery_boy'),
                ),
                mapLegend(
                  'Salesman',
                  roleColor('salesman'),
                  roleIcon('salesman'),
                ),
                mapLegend(
                  'Receptionist',
                  roleColor('receptionist'),
                  roleIcon('receptionist'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // STAFF GPS DETAILS CARD
  // ==========================================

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
          crossAxisAlignment: CrossAxisAlignment.start,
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
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            if (serverVerified) ...[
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
                    onPressed: () => focusStaff(data),
                    icon: const Icon(
                      Icons.location_searching,
                    ),
                    label: const Text(
                      'Locate Staff on Map',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: navy,
                      foregroundColor: Colors.white,
                    ),
                  ),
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

  // ==========================================
  // GPS DASHBOARD
  // ==========================================

  Widget gpsDashboard() {
    return StreamBuilder<
        QuerySnapshot<Map<String, dynamic>>>(
      stream: usersStream,
      builder: (context, usersSnapshot) {
        if (usersSnapshot.hasError) {
          mapReady = false;

          return Center(
            child: Text(
              'Staff Error: ${usersSnapshot.error}',
            ),
          );
        }

        if (!usersSnapshot.hasData) {
          mapReady = false;

          return const Center(
            child: CircularProgressIndicator(),
          );
        }

        final staffUsers = {
          for (final doc in usersSnapshot.data!.docs)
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
              mapReady = false;

              return Center(
                child: Text(
                  'Attendance Error: '
                  '${attendanceSnapshot.error}',
                ),
              );
            }

            if (!attendanceSnapshot.hasData) {
              mapReady = false;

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
                  mapReady = false;

                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        'GPS Error: ${snapshot.error}',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }

                if (!snapshot.hasData) {
                  mapReady = false;

                  return const Center(
                    child: CircularProgressIndicator(),
                  );
                }

                final serverVerified =
                    verified(snapshot.data!.metadata) &&
                    verified(
                      attendanceSnapshot.data!.metadata,
                    ) &&
                    verified(
                      usersSnapshot.data!.metadata,
                    );

                if (!serverVerified) {
                  mapReady = false;

                  return ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      connectionBanner(false),
                      const SizedBox(height: 20),
                      const Icon(
                        Icons.cloud_off_rounded,
                        color: Colors.orange,
                        size: 65,
                      ),
                      const SizedBox(height: 15),
                      const Text(
                        'Offline: Live GPS cannot be verified.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: navy,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 15),
                      ElevatedButton.icon(
                        onPressed:
                            refreshing ? null : refreshGps,
                        icon: const Icon(Icons.refresh),
                        label: const Text('RETRY CONNECTION'),
                      ),
                    ],
                  );
                }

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
                  (a, b) =>
                      (a['staffName'] ?? '')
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

                return RefreshIndicator(
                  onRefresh: refreshGps,
                  child: ListView(
                    controller: scrollController,
                    physics:
                        const AlwaysScrollableScrollPhysics(),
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

                      const SizedBox(height: 12),

                      connectionBanner(serverVerified),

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
                            child: Text(
                              'Marketing / Sales Staff',
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'receptionist',
                            child: Text('Receptionists'),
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
                        padding: EdgeInsets.only(bottom: 10),
                        child: Text(
                          'STAFF GPS DETAILS',
                          style: TextStyle(
                            color: navy,
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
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

  // ==========================================
  // ADMIN ACCESS VERIFICATION
  // ==========================================

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        final user =
            FirebaseAuth.instance.currentUser;

        if (user == null || user.uid != adminUid) {
          mapReady = false;

          return Scaffold(
            appBar: AppBar(
              title: const Text('Staff GPS Tracking'),
              backgroundColor: navy,
              foregroundColor: Colors.white,
            ),
            body: const Center(
              child: Text('Please login again'),
            ),
          );
        }

        return StreamBuilder<
            DocumentSnapshot<Map<String, dynamic>>>(
          stream: adminStream,
          builder: (context, snapshot) {
            final data = snapshot.data?.data();

            final allowed =
                !snapshot.hasError &&
                snapshot.hasData &&
                data?['role'] == 'admin' &&
                data?['active'] == true &&
                verified(snapshot.data!.metadata);

            if (!allowed) {
              mapReady = false;
            }

            Widget body;

            if (snapshot.hasError) {
              body = const Center(
                child: Text(
                  'Unable to verify Admin access',
                ),
              );
            } else if (!snapshot.hasData) {
              body = const Center(
                child: CircularProgressIndicator(),
              );
            } else if (!verified(
              snapshot.data!.metadata,
            )) {
              body = const Center(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.privacy_tip_outlined,
                        color: Colors.orange,
                        size: 65,
                      ),
                      SizedBox(height: 15),
                      Text(
                        'Offline: Admin access and GPS '
                        'cannot be verified.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Please turn ON internet.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              );
            } else if (!allowed) {
              body = const Center(
                child: Text('Admin access only'),
              );
            } else {
              body = Column(
                children: [
                  routeHistoryButton(),
                  Expanded(
                    child: gpsDashboard(),
                  ),
                ],
              );
            }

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
                  if (allowed)
                    if (refreshing)
                      const Padding(
                        padding: EdgeInsets.all(15),
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                      )
                    else
                      IconButton(
                        tooltip: 'Refresh GPS',
                        onPressed: refreshGps,
                        icon: const Icon(
                          Icons.refresh_rounded,
                        ),
                      ),
                ],
              ),
              body: body,
            );
          },
        );
      },
    );
  }
}
