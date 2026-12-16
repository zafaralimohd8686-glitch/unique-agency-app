
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

class StaffRouteHistoryScreen extends StatefulWidget {
  const StaffRouteHistoryScreen({super.key});

  @override
  State<StaffRouteHistoryScreen> createState() =>
      _StaffRouteHistoryScreenState();
}

class _StaffRouteHistoryScreenState
    extends State<StaffRouteHistoryScreen> {

  final db = FirebaseFirestore.instance;

  static const navy = Color(0xFF08275D);

  DateTime selectedDate = DateTime.now();

  String? selectedStaffId;

  bool loading = false;
  bool authorized = false;
  bool checkingAccess = true;
  bool reportLoaded = false;

  String error = '';

  List<QueryDocumentSnapshot<Map<String, dynamic>>>
      staffList = [];

  List<Map<String, dynamic>> sessions = [];

  List<Map<String, dynamic>> history = [];

  int requestVersion = 0;

  @override
  void initState() {
    super.initState();
    loadStaff();
  }

  Future<bool> verifyAdmin() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) return false;

    final doc = await db
        .collection('users')
        .doc(user.uid)
        .get(const GetOptions(source: Source.server));

    final data = doc.data();

    return data?['role'] == 'admin' &&
        data?['active'] == true;
  }

  Future<void> loadStaff() async {
    try {
      final allowed = await verifyAdmin();

      if (!mounted) return;

      if (!allowed) {
        setState(() {
          checkingAccess = false;
          authorized = false;
          error = 'Admin access only';
        });
        return;
      }

      final snapshot = await db
          .collection('users')
          .get(const GetOptions(source: Source.server));

      final staff = snapshot.docs.where((doc) {
        return [
          'delivery_boy',
          'salesman',
          'receptionist',
        ].contains(doc.data()['role']);
      }).toList();

      staff.sort((a, b) {
        return (a.data()['name'] ?? '')
            .toString()
            .compareTo(
              (b.data()['name'] ?? '').toString(),
            );
      });

      if (!mounted) return;

      setState(() {
        authorized = true;
        checkingAccess = false;
        staffList = staff;
        error = '';
      });

    } catch (e) {
      if (!mounted) return;

      setState(() {
        checkingAccess = false;
        authorized = false;
        error = 'Unable to verify access: $e';
      });
    }
  }

  String dateText(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }

  String timeText(dynamic value) {
    if (value is! Timestamp) return 'Not available';

    final date = value.toDate().toLocal();

    return '${dateText(date)} '
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
  }

  double number(dynamic value) {
    if (value is num && value.isFinite) {
      return value.toDouble();
    }

    return 0;
  }

  bool validPoint(Map<String, dynamic> data) {
    final lat = data['latitude'];
    final lng = data['longitude'];

    return lat is num &&
        lng is num &&
        lat.isFinite &&
        lng.isFinite &&
        lat >= -85 &&
        lat <= 85 &&
        lng >= -180 &&
        lng <= 180 &&
        data['recordedAt'] is Timestamp;
  }

  LatLng pointOf(Map<String, dynamic> data) {
    return LatLng(
      number(data['latitude']),
      number(data['longitude']),
    );
  }

  void clearReport() {
    requestVersion++;
    sessions = [];
    history = [];
    reportLoaded = false;
    loading = false;
    error = '';
  }

  Future<void> selectDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );

    if (picked == null || !mounted) return;

    setState(() {
      selectedDate = picked;
      clearReport();
    });
  }

  Future<void> loadReport() async {
    final staffId = selectedStaffId;

    if (staffId == null || loading) return;

    final version = ++requestVersion;

    final start = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
    );

    final end = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day + 1,
    );

    setState(() {
      loading = true;
      reportLoaded = false;
      sessions = [];
      history = [];
      error = '';
    });

    try {
      final allowed = await verifyAdmin();

      if (!mounted || version != requestVersion) {
        return;
      }

      if (!allowed) {
        setState(() {
          authorized = false;
          loading = false;
          error = 'Admin access denied';
        });
        return;
      }

      final attendanceSnapshot = await db
          .collection('attendance')
          .where('staffId', isEqualTo: staffId)
          .get(
            const GetOptions(source: Source.server),
          );

      final selectedSessions =
          <Map<String, dynamic>>[];

      for (final doc in attendanceSnapshot.docs) {
        final data = doc.data();
        final checkIn = data['checkInAt'];

        if (checkIn is! Timestamp) continue;

        final checkInDate = checkIn.toDate();

        if (!checkInDate.isBefore(start) &&
            checkInDate.isBefore(end)) {
          selectedSessions.add({
            ...data,
            'attendanceId': doc.id,
          });
        }
      }

      selectedSessions.sort((a, b) {
        return (a['checkInAt'] as Timestamp)
            .compareTo(b['checkInAt'] as Timestamp);
      });

      final routePoints = <Map<String, dynamic>>[];

      for (final session in selectedSessions) {
        if (!mounted || version != requestVersion) {
          return;
        }

        final attendanceId =
            session['attendanceId'].toString();

        final gpsSnapshot = await db
            .collection('staff_gps_history')
            .where(
              'attendanceId',
              isEqualTo: attendanceId,
            )
            .get(
              const GetOptions(source: Source.server),
            );

        final checkIn =
            session['checkInAt'] as Timestamp;

        final checkOut = session['checkOutAt'];

        for (final doc in gpsSnapshot.docs) {
          final data = doc.data();

          if (data['staffId'] != staffId ||
              !validPoint(data)) {
            continue;
          }

          final recorded =
              data['recordedAt'] as Timestamp;

          if (recorded.compareTo(checkIn) < 0) {
            continue;
          }

          if (checkOut is Timestamp &&
              recorded.compareTo(checkOut) > 0) {
            continue;
          }

          routePoints.add({
            ...data,
            'historyId': doc.id,
          });
        }
      }

      routePoints.sort((a, b) {
        return (a['recordedAt'] as Timestamp)
            .compareTo(b['recordedAt'] as Timestamp);
      });

      if (!mounted || version != requestVersion) {
        return;
      }

      setState(() {
        sessions = selectedSessions;
        history = routePoints;
        reportLoaded = true;
        loading = false;
      });

    } catch (e) {
      if (!mounted || version != requestVersion) {
        return;
      }

      setState(() {
        loading = false;
        reportLoaded = false;
        error = 'Unable to load report: $e';
      });
    }
  }

  double sessionDistance(String attendanceId) {
    double maximum = 0;

    for (final data in history) {
      if (data['attendanceId'] != attendanceId) {
        continue;
      }

      final distance =
          number(data['distanceMeters']);

      if (distance > maximum) {
        maximum = distance;
      }
    }

    return maximum;
  }

  double get totalDistance {
    double total = 0;

    for (final session in sessions) {
      total += sessionDistance(
        session['attendanceId'].toString(),
      );
    }

    return total / 1000;
  }

  Future<void> openAttribution() async {
    try {
      await launchUrl(
        Uri.parse(
          'https://www.openstreetmap.org/copyright',
        ),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to open attribution'),
        ),
      );
    }
  }

  Widget summaryTile(
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    return Expanded(
      child: Card(
        elevation: 2,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Icon(icon, color: color, size: 30),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: TextStyle(
                    color: color,
                    fontSize: 23,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget routeMarker(
    LatLng point,
    String label,
    Color color,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 4,
          ),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        Icon(
          Icons.location_on,
          color: color,
          size: 35,
        ),
      ],
    );
  }

  Widget routeMap() {
    if (history.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(25),
          child: Center(
            child: Text(
              'No recorded GPS route available '
              'for this date.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final points = history.map(pointOf).toList();

    final lines = <Polyline>[];
    final markers = <Marker>[];

    for (final session in sessions) {
      final id = session['attendanceId'];

      final records = history.where((data) {
        return data['attendanceId'] == id;
      }).toList();

      if (records.isEmpty) continue;

      final route = records.map(pointOf).toList();

      if (route.length > 1) {
        lines.add(
          Polyline(
            points: route,
            strokeWidth: 4,
            color: Colors.blue.shade700,
          ),
        );
      }

      markers.add(
        Marker(
          point: route.first,
          width: 90,
          height: 65,
          child: routeMarker(
            route.first,
            'START',
            Colors.green.shade700,
          ),
        ),
      );

      if (route.length > 1) {
        markers.add(
          Marker(
            point: route.last,
            width: 100,
            height: 65,
            child: routeMarker(
              route.last,
              'LAST POINT',
              Colors.red.shade700,
            ),
          ),
        );
      }
    }

    final first = points.first;

    final sameLocation = points.every(
      (p) =>
          p.latitude == first.latitude &&
          p.longitude == first.longitude,
    );

    return Card(
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            const Text(
              'RECORDED ROUTE MAP',
              style: TextStyle(
                color: navy,
                fontSize: 17,
                fontWeight: FontWeight.w900,
              ),
            ),

            const SizedBox(height: 12),

            SizedBox(
              height: 380,
              child: ClipRRect(
                borderRadius:
                    BorderRadius.circular(12),
                child: Stack(
                  children: [
                    FlutterMap(
                      key: ValueKey(
                        '$selectedStaffId-'
                        '${selectedDate.toIso8601String()}-'
                        '$requestVersion',
                      ),
                      options: MapOptions(
                        initialCenter: first,
                        initialZoom: 16,
                        minZoom: 3,
                        maxZoom: 19,
                        initialCameraFit:
                            points.length > 1 &&
                                    !sameLocation
                                ? CameraFit.bounds(
                                    bounds:
                                        LatLngBounds.fromPoints(
                                      points,
                                    ),
                                    padding:
                                        const EdgeInsets.all(50),
                                    maxZoom: 17,
                                  )
                                : null,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName:
                              'com.uniqueagency.app',
                          maxNativeZoom: 19,
                        ),

                        PolylineLayer(
                          polylines: lines,
                        ),

                        MarkerLayer(
                          markers: markers,
                        ),
                      ],
                    ),

                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Material(
                        color: Colors.white,
                        child: InkWell(
                          onTap: openAttribution,
                          child: const Padding(
                            padding: EdgeInsets.all(5),
                            child: Text(
                              '© OpenStreetMap contributors',
                              style: TextStyle(
                                fontSize: 10,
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

            const SizedBox(height: 12),

            const Text(
              'Green: First recorded location',
              style: TextStyle(
                color: Colors.green,
                fontWeight: FontWeight.bold,
              ),
            ),

            const Text(
              'Red: Last recorded location',
              style: TextStyle(
                color: Colors.red,
                fontWeight: FontWeight.bold,
              ),
            ),

            const Text(
              'Blue: Recorded GPS route',
              style: TextStyle(
                color: Colors.blue,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 8),

            const Text(
              'Lines connect sampled GPS points. '
              'They may not follow the exact road '
              'and may include tracking gaps.',
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget sessionCard(
    Map<String, dynamic> session,
    int index,
  ) {
    final id = session['attendanceId'].toString();

    final records = history.where((data) {
      return data['attendanceId'] == id;
    }).toList();

    final distance =
        sessionDistance(id) / 1000;

    final checkIn = session['checkInAt'];
    final checkOut = session['checkOutAt'];

    String duration = 'Not completed';

    if (checkIn is Timestamp &&
        checkOut is Timestamp) {
      final difference = checkOut
          .toDate()
          .difference(checkIn.toDate());

      if (!difference.isNegative) {
        duration =
            '${difference.inHours} hr '
            '${difference.inMinutes % 60} min';
      }
    }

    return Card(
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            Text(
              'Duty Session ${index + 1}',
              style: const TextStyle(
                color: navy,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),

            const Divider(),

            Text(
              'Check-in: ${timeText(checkIn)}',
            ),

            Text(
              'Check-out: ${timeText(checkOut)}',
            ),

            Text('Duty Duration: $duration'),

            const SizedBox(height: 10),

            Text(
              'Recorded Distance: '
              '${distance.toStringAsFixed(2)} km',
              style: const TextStyle(
                color: navy,
                fontSize: 20,
                fontWeight: FontWeight.w900,
              ),
            ),

            Text(
              'GPS Points: ${records.length}',
            ),

            if (records.isNotEmpty) ...[
              const SizedBox(height: 8),

              Text(
                'First GPS: '
                '${timeText(records.first['recordedAt'])}',
              ),

              Text(
                'Last GPS: '
                '${timeText(records.last['recordedAt'])}',
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget pointCard(
    Map<String, dynamic> data,
    int index,
  ) {
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: navy,
          foregroundColor: Colors.white,
          child: Text('${index + 1}'),
        ),
        title: Text(
          timeText(data['recordedAt']),
          style: const TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Text(
          'Lat: ${number(data['latitude']).toStringAsFixed(6)}\n'
          'Lng: ${number(data['longitude']).toStringAsFixed(6)}\n'
          'Accuracy: ${number(data['accuracy']).toStringAsFixed(1)} m\n'
          'Session distance: '
          '${(number(data['distanceMeters']) / 1000).toStringAsFixed(2)} km',
        ),
        isThreeLine: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEDF2FA),

      appBar: AppBar(
        title: const Text('Staff Route History'),
        backgroundColor: navy,
        foregroundColor: Colors.white,
      ),

      body: checkingAccess
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : !authorized
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      error.isEmpty
                          ? 'Admin access only'
                          : error,
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    const Text(
                      'STAFF ROUTE & DISTANCE REPORT',
                      style: TextStyle(
                        color: navy,
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),

                    const SizedBox(height: 15),

                    Card(
                      elevation: 3,
                      child: Padding(
                        padding: const EdgeInsets.all(15),
                        child: Column(
                          children: [
                            DropdownButtonFormField<String>(
                              value: selectedStaffId,
                              isExpanded: true,
                              decoration:
                                  const InputDecoration(
                                labelText: 'Select Staff',
                                border:
                                    OutlineInputBorder(),
                                prefixIcon:
                                    Icon(Icons.badge),
                              ),
                              items: staffList.map((doc) {
                                final data = doc.data();

                                final name =
                                    (data['name'] ??
                                            'Staff')
                                        .toString();

                                final role =
                                    (data['role'] ?? '')
                                        .toString()
                                        .replaceAll('_', ' ');

                                return DropdownMenuItem(
                                  value: doc.id,
                                  child: Text(
                                    '$name ($role)',
                                    overflow:
                                        TextOverflow.ellipsis,
                                  ),
                                );
                              }).toList(),
                              onChanged: loading
                                  ? null
                                  : (value) {
                                      setState(() {
                                        selectedStaffId =
                                            value;
                                        clearReport();
                                      });
                                    },
                            ),

                            const SizedBox(height: 15),

                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed:
                                    loading ? null : selectDate,
                                icon: const Icon(
                                  Icons.calendar_month,
                                ),
                                label: Text(
                                  'Select Date: '
                                  '${dateText(selectedDate)}',
                                ),
                              ),
                            ),

                            const SizedBox(height: 12),

                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                style:
                                    ElevatedButton.styleFrom(
                                  backgroundColor: navy,
                                  foregroundColor:
                                      Colors.white,
                                  padding:
                                      const EdgeInsets.all(15),
                                ),
                                onPressed:
                                    selectedStaffId == null ||
                                            loading
                                        ? null
                                        : loadReport,
                                icon: const Icon(
                                  Icons.search,
                                ),
                                label: const Text(
                                  'VIEW ROUTE REPORT',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    if (loading)
                      const Padding(
                        padding: EdgeInsets.all(30),
                        child: Center(
                          child: CircularProgressIndicator(),
                        ),
                      ),

                    if (error.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.all(15),
                        child: Text(
                          error,
                          style: const TextStyle(
                            color: Colors.red,
                          ),
                        ),
                      ),

                    if (reportLoaded) ...[
                      const SizedBox(height: 12),

                      Row(
                        children: [
                          summaryTile(
                            'Recorded KM',
                            history.isEmpty
                                ? 'N/A'
                                : totalDistance
                                    .toStringAsFixed(2),
                            Icons.speed,
                            Colors.blue.shade700,
                          ),

                          summaryTile(
                            'Duty Sessions',
                            '${sessions.length}',
                            Icons.fingerprint,
                            Colors.green.shade700,
                          ),

                          summaryTile(
                            'GPS Points',
                            '${history.length}',
                            Icons.location_on,
                            Colors.orange.shade800,
                          ),
                        ],
                      ),

                      const SizedBox(height: 8),

                      const Text(
                        'Report includes duty sessions '
                        'started on the selected date. '
                        'Recorded distance is approximate.',
                        style: TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                        ),
                      ),

                      const SizedBox(height: 15),

                      routeMap(),

                      const SizedBox(height: 15),

                      const Text(
                        'ATTENDANCE & DUTY DETAILS',
                        style: TextStyle(
                          color: navy,
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                        ),
                      ),

                      const SizedBox(height: 10),

                      if (sessions.isEmpty)
                        const Card(
                          child: Padding(
                            padding: EdgeInsets.all(20),
                            child: Text(
                              'No attendance found '
                              'for the selected date.',
                            ),
                          ),
                        ),

                      for (int i = 0;
                          i < sessions.length;
                          i++)
                        sessionCard(sessions[i], i),

                      const SizedBox(height: 15),

                      ExpansionTile(
                        title: Text(
                          'RECORDED GPS POINTS '
                          '(${history.length})',
                          style: const TextStyle(
                            color: navy,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        children: [
                          for (int i = 0;
                              i < history.length;
                              i++)
                            pointCard(history[i], i),
                        ],
                      ),

                      const SizedBox(height: 15),

                      const Center(
                        child: Text(
                          'UNIQUE AGENCY\n'
                          'Duty Hours GPS Report',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: navy,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),

                      const SizedBox(height: 20),
                    ],
                  ],
                ),
    );
  }
}

