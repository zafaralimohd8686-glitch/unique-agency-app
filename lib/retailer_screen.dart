import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

const Color retailerNavy = Color(0xFF08275D);
const Color retailerGold = Color(0xFFFFD66B);

final FirebaseFirestore retailerDb =
    FirebaseFirestore.instance;

String retailerValue(
  dynamic value, [
  String fallback = '',
]) {
  final text = value?.toString().trim() ?? '';

  return text.isEmpty ? fallback : text;
}

void retailerNotify(
  BuildContext context,
  String message,
) {
  if (!context.mounted) return;

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message)),
  );
}

// ================================================
// ADMIN VERIFICATION
// ================================================

Future<String> verifyRetailerAdmin() async {
  final user = FirebaseAuth.instance.currentUser;

  if (user == null) {
    throw Exception('Please login again');
  }

  final snapshot = await retailerDb
      .collection('users')
      .doc(user.uid)
      .get(const GetOptions(source: Source.server))
      .timeout(const Duration(seconds: 15));

  final data = snapshot.data();

  if (snapshot.metadata.isFromCache ||
      snapshot.metadata.hasPendingWrites ||
      data == null ||
      data['active'] != true ||
      data['role'] != 'admin' ||
      FirebaseAuth.instance.currentUser?.uid != user.uid) {
    throw Exception('Admin access required');
  }

  return user.uid;
}

// ================================================
// SHOP GPS VALIDATION
// ================================================

bool validShopLocation(Map<String, dynamic> data) {
  final lat = data['latitude'];
  final lng = data['longitude'];

  return lat is num &&
      lng is num &&
      lat.isFinite &&
      lng.isFinite &&
      lat >= -90 &&
      lat <= 90 &&
      lng >= -180 &&
      lng <= 180 &&
      !(lat == 0 && lng == 0);
}

// ================================================
// CAPTURE CURRENT SHOP GPS
// ================================================

Future<Position> captureShopPosition() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw Exception(
      'Please turn ON your phone GPS/location',
    );
  }

  LocationPermission permission =
      await Geolocator.checkPermission();

  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }

  if (permission == LocationPermission.denied) {
    throw Exception('Location permission denied');
  }

  if (permission ==
      LocationPermission.deniedForever) {
    throw Exception(
      'Location permission permanently denied. '
      'Enable it in phone App Settings.',
    );
  }

  final position =
      await Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      timeLimit: Duration(seconds: 30),
    ),
  );

  if (!validShopLocation({
    'latitude': position.latitude,
    'longitude': position.longitude,
  })) {
    throw Exception('Invalid GPS coordinates');
  }

  if (position.isMocked) {
    throw Exception(
      'Mock GPS location is not allowed',
    );
  }

  if (!position.accuracy.isFinite ||
      position.accuracy <= 0 ||
      position.accuracy > 50) {
    throw Exception(
      'GPS accuracy is too low. '
      'Stand near the shop entrance and try again.',
    );
  }

  return position;
}

// ================================================
// GOOGLE MAPS NAVIGATION
// ================================================

Future<void> openShopNavigation(
  BuildContext context,
  Map<String, dynamic> data,
) async {
  if (!validShopLocation(data)) {
    retailerNotify(
      context,
      'Shop GPS location is not saved',
    );
    return;
  }

  try {
    final uri = Uri.https(
      'www.google.com',
      '/maps/dir/',
      {
        'api': '1',
        'destination':
            '${data['latitude']},${data['longitude']}',
        'dir_action': 'navigate',
      },
    );

    final opened = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );

    if (!opened) {
      retailerNotify(
        context,
        'Unable to open Google Maps',
      );
    }
  } catch (e) {
    retailerNotify(context, e.toString());
  }
}

Future<void> openShopMap(
  BuildContext context,
  double latitude,
  double longitude,
) async {
  try {
    final uri = Uri.https(
      'www.google.com',
      '/maps/search/',
      {
        'api': '1',
        'query': '$latitude,$longitude',
      },
    );

    final opened = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );

    if (!opened) {
      retailerNotify(
        context,
        'Unable to open Google Maps',
      );
    }
  } catch (e) {
    retailerNotify(context, e.toString());
  }
}

// ================================================
// RETAILER MANAGEMENT SCREEN
// ================================================

class RetailerScreen extends StatefulWidget {
  const RetailerScreen({super.key});

  @override
  State<RetailerScreen> createState() =>
      _RetailerScreenState();
}

class _RetailerScreenState
    extends State<RetailerScreen> {

  final searchController = TextEditingController();

  String search = '';
  String locationFilter = 'All';

  String? adminUid;
  Timer? registrationTimer;
  bool importingRegistrations = false;
  String registrationMessage = 'Checking new Retailer App registrations…';
  String registrationCursor = '';
  final Map<String, Map<String, dynamic>> registrationReviews = {};

  Stream<DocumentSnapshot<Map<String, dynamic>>>?
      adminStream;

  late Stream<QuerySnapshot<Map<String, dynamic>>>
      retailerStream;

  @override
  void initState() {
    super.initState();

    adminUid = FirebaseAuth.instance.currentUser?.uid;

    if (adminUid != null) {
      adminStream = retailerDb
          .collection('users')
          .doc(adminUid)
          .snapshots(includeMetadataChanges: true);
    }

    retailerStream = retailerDb
        .collection('retailers')
        .snapshots(includeMetadataChanges: true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) syncRegistrations();
    });
    registrationTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted && WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        syncRegistrations();
      }
    });
  }

  Future<void> manageRetailerLogin(String shopId, String shopName, String savedMobile) async {
    try {
      final uid = await verifyRetailerAdmin();
      if (!mounted) return;
      var mobile = savedMobile.replaceAll(RegExp(r'[\s+()-]'), '');
      if (mobile.length == 12 && mobile.startsWith('91')) {
        mobile = mobile.substring(2);
      }
      if (!RegExp(r'^[6-9][0-9]{9}$').hasMatch(mobile)) {
        retailerNotify(context, 'Save a valid shop mobile number first.');
        return;
      }
      final password = await showDialog<String>(context: context,
        builder: (_) => _RetailerLoginDialog(shop: shopName, mobile: mobile));
      if (password == null || !mounted) return;
      if (await verifyRetailerAdmin() != uid) {
        throw Exception('Admin access required');
      }
      final token = await FirebaseAuth.instance.currentUser?.getIdToken(true);
      if (token == null || FirebaseAuth.instance.currentUser?.uid != uid) {
        throw Exception('Sign in again');
      }
      final response = await http.post(
        Uri.parse('https://unique-agency-retailer-bridge.zafaralimohd8686.workers.dev/api/shop/login'),
        headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
        body: jsonEncode({'shopId': shopId, 'mobile': mobile, 'password': password, 'verifiedInPerson': true}),
      ).timeout(const Duration(seconds: 60));
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != uid) return;
      final result = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode != 200) {
        retailerNotify(context, retailerValue(result['error'], 'Retailer login could not be updated.'));
        return;
      }
      if (result['mobile'] != mobile || !['created', 'reset'].contains(result['status'])) {
        throw Exception('Result not verified');
      }
      retailerNotify(context, 'Retailer login ${result['status']}. User ID: $mobile');
    } catch (_) {
      if (mounted) {
        retailerNotify(context, 'Login result could not be verified. Refresh and retry the same shop.');
      }
    }
  }

  Future<void> syncRegistrations() async {
    if (!mounted || importingRegistrations || adminUid == null) return;
    setState(() {
      importingRegistrations = true;
      registrationMessage = 'Checking Retailer App registrations…';
    });
    var imported = 0;
    var invalid = 0;
    final reviews = registrationCursor.isEmpty
        ? <String, Map<String, dynamic>>{}
        : Map<String, Map<String, dynamic>>.from(registrationReviews);
    try {
      final uid = await verifyRetailerAdmin();
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (uid != adminUid || token == null || FirebaseAuth.instance.currentUser?.uid != uid) {
        throw Exception('Admin access required');
      }
      for (var page = 0; page < 20; page++) {
        if (!mounted || FirebaseAuth.instance.currentUser?.uid != uid) return;
        final response = await http.post(
          Uri.parse('https://unique-agency-retailer-bridge.zafaralimohd8686.workers.dev/api/shops/import'),
          headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
          body: jsonEncode({'cursor': registrationCursor}),
        ).timeout(const Duration(seconds: 35));
        if (!mounted || FirebaseAuth.instance.currentUser?.uid != uid) return;
        if (response.statusCode != 200) throw Exception('Registration sync unavailable');
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        imported += (data['imported'] as num).toInt();
        invalid += (data['invalid'] as num).toInt();
        for (final entry in data['review'] as List) {
          final profile = Map<String, dynamic>.from(entry as Map);
          reviews[profile['uid'].toString()] = profile;
        }
        registrationCursor = data['cursor'] as String;
        if (registrationCursor.isEmpty) break;
      }
      if (!mounted) return;
      setState(() {
        registrationReviews
          ..clear()
          ..addAll(reviews);
        registrationMessage = registrationCursor.isNotEmpty
            ? 'More registrations will be checked automatically.'
            : imported > 0
                ? '$imported new shop(s) added automatically.'
                : 'Retailer App registrations checked.';
        if (invalid > 0) registrationMessage += ' $invalid invalid registration(s) skipped.';
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          registrationCursor = '';
          registrationMessage = 'Registration sync unavailable. Automatic retry scheduled.';
        });
      }
    } finally {
      if (mounted) setState(() => importingRegistrations = false);
    }
  }

  @override
  void dispose() {
    registrationTimer?.cancel();
    searchController.dispose();
    super.dispose();
  }

  Future<void> openRetailerForm({
    String? retailerId,
    Map<String, dynamic>? data,
  }) async {
    try {
      await verifyRetailerAdmin();

      if (!mounted) return;

      if (retailerId != null) {
        final latest = await retailerDb
            .collection('retailers')
            .doc(retailerId)
            .get(
              const GetOptions(source: Source.server),
            )
            .timeout(const Duration(seconds: 15));

        if (latest.data() == null ||
            latest.metadata.isFromCache ||
            latest.metadata.hasPendingWrites) {
          throw Exception(
            'Retailer record cannot be verified',
          );
        }

        data = latest.data();
      }

      if (!mounted) return;

      final saved = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => RetailerFormDialog(
          retailerId: retailerId,
          existingData: data,
        ),
      );

      if (saved == true && mounted) {
        retailerNotify(
          context,
          retailerId == null
              ? 'Retailer added successfully'
              : 'Retailer updated successfully',
        );
      }
    } catch (e) {
      if (mounted) {
        retailerNotify(context, e.toString());
      }
    }
  }

  // ================================================
  // DELETE RETAILER
  // ================================================

  Future<void> deleteRetailer(
    String id,
    String shopName,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Retailer?'),
        content: Text(
          'Do you want to delete $shopName?\n\n'
          'Retailers with order history '
          'cannot be deleted from this screen.',
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.pop(dialogContext, false),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            onPressed: () =>
                Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('DELETE'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await verifyRetailerAdmin();

      final orders = await retailerDb
          .collection('orders')
          .where('retailerId', isEqualTo: id)
          .limit(1)
          .get(
            const GetOptions(source: Source.server),
          )
          .timeout(const Duration(seconds: 15));

      if (orders.metadata.isFromCache ||
          orders.metadata.hasPendingWrites) {
        throw Exception(
          'Unable to verify retailer order history',
        );
      }

      if (orders.docs.isNotEmpty) {
        throw Exception(
          'Retailer has order history. '
          'Deletion is blocked to protect credit records.',
        );
      }

      await verifyRetailerAdmin();

      await retailerDb.collection('retailers')
          .doc(id)
          .delete();

      if (mounted) {
        retailerNotify(
          context,
          'Retailer deleted successfully',
        );
      }
    } catch (e) {
      if (mounted) {
        retailerNotify(context, e.toString());
      }
    }
  }

  // ================================================
  // RETAILER LOCATION CARD
  // ================================================

  Widget retailerCard(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();

    final hasLocation = validShopLocation(data);

    final name = retailerValue(
      data['name'] ?? data['retailerName'],
      'Retailer',
    );

    final shopName = retailerValue(
      data['shopName'] ?? data['businessName'],
      'Shop',
    );

    final mobile = retailerValue(
      data['mobile'] ??
          data['phone'] ??
          data['mobileNumber'],
    );

    final accuracy = data['locationAccuracy'];

    return Card(
      elevation: 3,
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 25,
                  backgroundColor:
                      creditShopColor(hasLocation)
                          .withOpacity(0.12),
                  child: Icon(
                    Icons.storefront_rounded,
                    color: creditShopColor(hasLocation),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      Text(
                        shopName,
                        style: const TextStyle(
                          color: retailerNavy,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(name),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'edit') {
                      openRetailerForm(
                        retailerId: doc.id,
                        data: data,
                      );
                    }

                    if (value == 'login') {
                      manageRetailerLogin(doc.id, shopName, mobile);
                    }

                    if (value == 'delete') {
                      deleteRetailer(doc.id, shopName);
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'login', child: Text('Create / Reset Retailer Login')),
                    PopupMenuItem(
                      value: 'edit',
                      child: Text('Edit Retailer'),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text('Delete Retailer'),
                    ),
                  ],
                ),
              ],
            ),

            const Divider(),

            Text('Mobile: $mobile'),
            if (data['source'] == 'retailer_app') ...[
              const Text('Retailer App registration · Mobile unverified', style: TextStyle(color: Colors.deepOrange)),
              if (retailerValue(data['alternateMobile']).isNotEmpty)
                Text('Alternate mobile: ${data['alternateMobile']}'),
              if (retailerValue(data['email']).isNotEmpty)
                Text('Email (unverified): ${data['email']}'),
              if (data['locationSource'] == 'retailer_self_reported' && hasLocation)
                const Text('GPS supplied by retailer; not independently verified.'),
            ],

            const SizedBox(height: 5),

            Text(
              'Address: ${retailerValue(data['address'])}',
            ),

            const SizedBox(height: 12),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: hasLocation
                    ? Colors.green.shade50
                    : Colors.orange.shade50,
                borderRadius:
                    BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    hasLocation
                        ? Icons.location_on_rounded
                        : Icons.location_off_rounded,
                    color: creditShopColor(hasLocation),
                    size: 26,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment:
                          CrossAxisAlignment.start,
                      children: [
                        Text(
                          hasLocation
                              ? 'Shop GPS Location Saved'
                              : 'Shop GPS Not Saved',
                          style: TextStyle(
                            color: creditShopColor(
                              hasLocation,
                            ),
                            fontWeight:
                                FontWeight.bold,
                          ),
                        ),

                        if (hasLocation &&
                            accuracy is num)
                          Text(
                            'Accuracy at capture: '
                            '${accuracy.toStringAsFixed(1)} m',
                            style: const TextStyle(
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            if (hasLocation) ...[
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    try {
                      await verifyRetailerAdmin();

                      final latest = await retailerDb
                          .collection('retailers')
                          .doc(doc.id)
                          .get(
                            const GetOptions(
                              source: Source.server,
                            ),
                          )
                          .timeout(
                            const Duration(seconds: 15),
                          );

                      final location = latest.data();

                      if (location == null ||
                          latest.metadata.isFromCache ||
                          latest.metadata.hasPendingWrites) {
                        throw Exception(
                          'Shop location cannot be verified',
                        );
                      }

                      if (!mounted) return;

                      await openShopNavigation(
                        context,
                        location,
                      );
                    } catch (e) {
                      if (mounted) {
                        retailerNotify(
                          context,
                          e.toString(),
                        );
                      }
                    }
                  },
                  icon: const Icon(
                    Icons.navigation_rounded,
                  ),
                  label: const Text(
                    'NAVIGATE TO SHOP',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        Colors.green.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.all(13),
                  ),
                ),
              ),

              const SizedBox(height: 6),
            ],

            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => openRetailerForm(
                  retailerId: doc.id,
                  data: data,
                ),
                icon: const Icon(
                  Icons.my_location_rounded,
                ),
                label: Text(
                  hasLocation
                      ? 'UPDATE SHOP LOCATION'
                      : 'ADD SHOP GPS LOCATION',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color creditShopColor(bool saved) {
    return saved
        ? Colors.green.shade700
        : Colors.orange.shade800;
  }

  Widget offlineScreen() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 65,
              color: Colors.orange,
            ),
            SizedBox(height: 15),
            Text(
              'Waiting for server verification',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: retailerNavy,
                fontSize: 17,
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
  }

  // ================================================
  // RETAILER LIST
  // ================================================

  Widget retailerDashboard() {
    return StreamBuilder<
        QuerySnapshot<Map<String, dynamic>>>(
      stream: retailerStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text(
              'Retailer Error: ${snapshot.error}',
            ),
          );
        }

        if (!snapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(),
          );
        }

        if (snapshot.data!.metadata.isFromCache ||
            snapshot.data!.metadata.hasPendingWrites) {
          return offlineScreen();
        }

        final docs = snapshot.data!.docs.toList();

        docs.sort((a, b) {
          return retailerValue(a.data()['shopName'])
              .toLowerCase()
              .compareTo(
                retailerValue(b.data()['shopName'])
                    .toLowerCase(),
              );
        });

        final savedCount = docs.where(
          (doc) => validShopLocation(doc.data()),
        ).length;

        final filtered = docs.where((doc) {
          final data = doc.data();

          final shop = retailerValue(
            data['shopName'] ?? data['businessName'],
          ).toLowerCase();

          final name = retailerValue(
            data['name'] ?? data['retailerName'],
          ).toLowerCase();

          final mobile = retailerValue(
            data['mobile'] ??
                data['phone'] ??
                data['mobileNumber'],
          );

          if (!shop.contains(search) &&
              !name.contains(search) &&
              !mobile.contains(search)) {
            return false;
          }

          final saved = validShopLocation(data);

          if (locationFilter == 'Saved') return saved;

          if (locationFilter == 'Missing') {
            return !saved;
          }

          return true;
        }).toList();

        return ListView(
          padding: const EdgeInsets.fromLTRB(
            12, 12, 12, 100,
          ),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [
                    retailerNavy,
                    Color(0xFF2458A5),
                  ],
                ),
                borderRadius:
                    BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  const Text(
                    'UNIQUE AGENCY',
                    style: TextStyle(
                      color: retailerGold,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 5),
                  const Text(
                    'Retailer & Shop GPS Management',
                    style: TextStyle(
                      color: Colors.white,
                    ),
                  ),

                  const SizedBox(height: 15),

                  Row(
                    children: [
                      Expanded(
                        child: countBox(
                          'Retailers',
                          docs.length,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: countBox(
                          'GPS Saved',
                          savedCount,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: countBox(
                          'GPS Missing',
                          docs.length - savedCount,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 15),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(registrationMessage)),
                        if (importingRegistrations)
                          const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        else
                          IconButton(onPressed: syncRegistrations, tooltip: 'Check new registrations', icon: const Icon(Icons.refresh)),
                      ],
                    ),
                    for (final profile in registrationReviews.values)
                      ListTile(
                        leading: const Icon(Icons.warning_amber, color: Colors.orange),
                        title: Text(retailerValue(profile['shopName'])),
                        subtitle: Text(
                          '${profile['ownerName']} · ${profile['mobile']}\n'
                          '${profile['address']}\n'
                          'Existing shop or identity conflict. Verify owner before linking old bills.',
                        ),
                        isThreeLine: true,
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),

            TextField(
              controller: searchController,
              onChanged: (value) {
                setState(() {
                  search = value
                      .trim()
                      .toLowerCase();
                });
              },
              decoration: InputDecoration(
                hintText:
                    'Search shop, name or mobile',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius:
                      BorderRadius.circular(12),
                ),
              ),
            ),

            const SizedBox(height: 12),

            DropdownButtonFormField<String>(
              value: locationFilter,
              decoration: const InputDecoration(
                labelText: 'Shop Location Filter',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'All',
                  child: Text('All Retailers'),
                ),
                DropdownMenuItem(
                  value: 'Saved',
                  child: Text('GPS Location Saved'),
                ),
                DropdownMenuItem(
                  value: 'Missing',
                  child: Text('GPS Location Missing'),
                ),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() {
                    locationFilter = value;
                  });
                }
              },
            ),

            const SizedBox(height: 16),

            if (filtered.isEmpty)
              const Padding(
                padding: EdgeInsets.all(25),
                child: Center(
                  child: Text(
                    'No matching retailers found',
                  ),
                ),
              ),

            ...filtered.map(retailerCard),
          ],
        );
      },
    );
  }

  Widget countBox(String title, int count) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            '$count',
            style: const TextStyle(
              color: retailerGold,
              fontSize: 24,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  // ================================================
  // BUILD
  // ================================================

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream:
          FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        final user =
            FirebaseAuth.instance.currentUser;

        if (user == null || user.uid != adminUid) {
          return Scaffold(
            appBar: AppBar(
              title: const Text('Retailer Management'),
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
                data?['active'] == true &&
                data?['role'] == 'admin' &&
                !snapshot.data!.metadata.isFromCache &&
                !snapshot.data!.metadata.hasPendingWrites;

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
            } else if (
                snapshot.data!.metadata.isFromCache ||
                snapshot.data!.metadata.hasPendingWrites) {
              body = offlineScreen();
            } else if (!allowed) {
              body = const Center(
                child: Text('Admin access only'),
              );
            } else {
              body = retailerDashboard();
            }

            return Scaffold(
              backgroundColor:
                  const Color(0xFFEDF2FA),
              appBar: AppBar(
                title: const Text(
                  'Retailer Management',
                ),
                backgroundColor: retailerNavy,
                foregroundColor: Colors.white,
              ),
              floatingActionButton: allowed
                  ? FloatingActionButton.extended(
                      backgroundColor: retailerNavy,
                      foregroundColor: Colors.white,
                      onPressed: () =>
                          openRetailerForm(),
                      icon: const Icon(
                        Icons.person_add_alt_1,
                      ),
                      label: const Text(
                        'ADD RETAILER',
                      ),
                    )
                  : null,
              body: body,
            );
          },
        );
      },
    );
  }
}

// ================================================
// ADD / EDIT RETAILER WITH GPS
// ================================================

class RetailerFormDialog extends StatefulWidget {
  final String? retailerId;
  final Map<String, dynamic>? existingData;

  const RetailerFormDialog({
    super.key,
    this.retailerId,
    this.existingData,
  });

  @override
  State<RetailerFormDialog> createState() =>
      _RetailerFormDialogState();
}

class _RetailerFormDialogState
    extends State<RetailerFormDialog> {

  final formKey = GlobalKey<FormState>();

  late TextEditingController nameController;
  late TextEditingController shopController;
  late TextEditingController mobileController;
  late TextEditingController addressController;

  double? latitude;
  double? longitude;
  double? accuracy;

  bool locationChanged = false;
  bool capturing = false;
  bool saving = false;

  String errorMessage = '';

  bool get hasLocation =>
      latitude != null && longitude != null;

  @override
  void initState() {
    super.initState();

    final data = widget.existingData ?? {};

    nameController = TextEditingController(
      text: retailerValue(
        data['name'] ?? data['retailerName'],
      ),
    );

    shopController = TextEditingController(
      text: retailerValue(
        data['shopName'] ?? data['businessName'],
      ),
    );

    mobileController = TextEditingController(
      text: retailerValue(
        data['mobile'] ??
            data['phone'] ??
            data['mobileNumber'],
      ),
    );

    addressController = TextEditingController(
      text: retailerValue(data['address']),
    );

    if (validShopLocation(data)) {
      latitude =
          (data['latitude'] as num).toDouble();

      longitude =
          (data['longitude'] as num).toDouble();

      final storedAccuracy =
          data['locationAccuracy'];

      if (storedAccuracy is num) {
        accuracy = storedAccuracy.toDouble();
      }
    }
  }

  @override
  void dispose() {
    nameController.dispose();
    shopController.dispose();
    mobileController.dispose();
    addressController.dispose();

    super.dispose();
  }

  // ================================================
  // CAPTURE GPS BUTTON
  // ================================================

  Future<void> captureLocation() async {
    if (capturing || saving) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(
          'Confirm Shop Location',
        ),
        content: const Text(
          'Are you currently standing at this '
          'retailer shop entrance?\n\n'
          'Your phone GPS position will be saved '
          'as the shop delivery location.',
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.pop(dialogContext, false),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            onPressed: () =>
                Navigator.pop(dialogContext, true),
            child: const Text('YES, CAPTURE GPS'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() {
      capturing = true;
      errorMessage = '';
    });

    try {
      await verifyRetailerAdmin();

      final position = await captureShopPosition();

      if (!mounted) return;

      setState(() {
        latitude = position.latitude;
        longitude = position.longitude;
        accuracy = position.accuracy;
        locationChanged = true;
      });

    } catch (e) {
      if (mounted) {
        setState(() {
          errorMessage = e.toString();
        });
      }
    } finally {
      if (mounted) {
        setState(() => capturing = false);
      }
    }
  }

  // ================================================
  // SAVE RETAILER
  // ================================================

  Future<void> saveRetailer() async {
    if (saving || capturing) return;

    if (!formKey.currentState!.validate()) return;

    if (widget.retailerId == null &&
        !hasLocation) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('GPS Not Captured'),
          content: const Text(
            'This shop does not have a saved '
            'GPS location.\n\n'
            'Delivery staff cannot navigate to '
            'the saved location until it is added.',
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, false),
              child: const Text('CAPTURE GPS'),
            ),
            ElevatedButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, true),
              child: const Text('SAVE WITHOUT GPS'),
            ),
          ],
        ),
      );

      if (confirm != true || !mounted) return;
    }

    setState(() {
      saving = true;
      errorMessage = '';
    });

    try {
      final uid = await verifyRetailerAdmin();

      final name = nameController.text.trim();
      final shop = shopController.text.trim();
      final mobile = mobileController.text.trim();
      final address = addressController.text.trim();

      final duplicate = await retailerDb
          .collection('retailers')
          .where('mobile', isEqualTo: mobile)
          .get(
            const GetOptions(source: Source.server),
          )
          .timeout(const Duration(seconds: 15));

      if (duplicate.metadata.isFromCache ||
          duplicate.metadata.hasPendingWrites) {
        throw Exception(
          'Unable to verify retailer mobile number',
        );
      }

      final alreadyExists = duplicate.docs.any(
        (doc) => doc.id != widget.retailerId,
      );

      if (alreadyExists) {
        throw Exception(
          'This mobile number is already registered',
        );
      }

      final data = <String, dynamic>{
        'name': name,
        'retailerName': name,
        'shopName': shop,
        'businessName': shop,
        'mobile': mobile,
        'phone': mobile,
        'mobileNumber': mobile,
        'address': address,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      if (hasLocation && locationChanged) {
        data.addAll({
          'latitude': latitude,
          'longitude': longitude,
          'locationAccuracy': accuracy,
          'locationUpdatedAt':
              FieldValue.serverTimestamp(),
          'locationUpdatedBy': uid,
        });
      }

      await verifyRetailerAdmin();

      if (widget.retailerId == null) {
        data.addAll({
          'status': 'active',
          'createdBy': uid,
          'createdAt': FieldValue.serverTimestamp(),
        });

        await retailerDb
            .collection('retailers')
            .add(data);

      } else {
        await retailerDb
            .collection('retailers')
            .doc(widget.retailerId)
            .update(data);
      }

      if (!mounted) return;

      Navigator.pop(context, true);

    } catch (e) {
      if (mounted) {
        setState(() {
          errorMessage = e.toString();
        });
      }
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  Widget field(
    TextEditingController controller,
    String label,
    IconData icon, {
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: controller,
      enabled: !saving && !capturing,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        border: const OutlineInputBorder(),
      ),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return 'Enter $label';
        }

        return null;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.retailerId == null
            ? 'Add New Retailer'
            : 'Edit Retailer & GPS',
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.storefront_rounded,
                  color: retailerNavy,
                  size: 55,
                ),

                const SizedBox(height: 18),

                field(
                  nameController,
                  'Retailer Name',
                  Icons.person,
                ),

                const SizedBox(height: 12),

                field(
                  shopController,
                  'Shop Name',
                  Icons.store,
                ),

                const SizedBox(height: 12),

                TextFormField(
                  controller: mobileController,
                  enabled: !saving && !capturing,
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  inputFormatters: [
                    FilteringTextInputFormatter
                        .digitsOnly,
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Mobile Number',
                    prefixText: '+91 ',
                    prefixIcon: Icon(Icons.phone),
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null ||
                        !RegExp(r'^[6-9][0-9]{9}$')
                            .hasMatch(value.trim())) {
                      return 'Enter valid mobile number';
                    }

                    return null;
                  },
                ),

                const SizedBox(height: 12),

                field(
                  addressController,
                  'Full Shop Address',
                  Icons.location_on,
                  maxLines: 3,
                ),

                const SizedBox(height: 16),

                const Divider(),

                const Text(
                  'SHOP GPS LOCATION',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: retailerNavy,
                    fontSize: 17,
                  ),
                ),

                const SizedBox(height: 12),

                if (hasLocation)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius:
                          BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.check_circle,
                          color: Colors.green,
                          size: 32,
                        ),

                        const SizedBox(height: 5),

                        Text(
                          locationChanged
                              ? 'New GPS Captured'
                              : 'Existing GPS Saved',
                          style: const TextStyle(
                            color: Colors.green,
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        Text(
                          'Latitude: '
                          '${latitude!.toStringAsFixed(6)}',
                        ),

                        Text(
                          'Longitude: '
                          '${longitude!.toStringAsFixed(6)}',
                        ),

                        if (accuracy != null)
                          Text(
                            'Accuracy: '
                            '${accuracy!.toStringAsFixed(1)} m',
                          ),

                        TextButton.icon(
                          onPressed: saving || capturing
                              ? null
                              : () => openShopMap(
                                    context,
                                    latitude!,
                                    longitude!,
                                  ),
                          icon: const Icon(Icons.map),
                          label: const Text(
                            'PREVIEW LOCATION ON MAP',
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  const Text(
                    'Shop GPS location not captured',
                    style: TextStyle(
                      color: Colors.orange,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                const SizedBox(height: 12),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: capturing || saving
                        ? null
                        : captureLocation,
                    icon: capturing
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child:
                                CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(
                            Icons.my_location_rounded,
                          ),
                    label: Text(
                      capturing
                          ? 'CAPTURING GPS...'
                          : hasLocation
                              ? 'RECAPTURE SHOP GPS'
                              : 'CAPTURE SHOP GPS',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor:
                          Colors.green.shade700,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.all(12),
                    ),
                  ),
                ),

                if (errorMessage.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(
                      top: 12,
                    ),
                    child: Text(
                      errorMessage,
                      style: const TextStyle(
                        color: Colors.red,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving || capturing
              ? null
              : () => Navigator.pop(context, false),
          child: const Text('CANCEL'),
        ),
        ElevatedButton(
          onPressed: saving || capturing
              ? null
              : saveRetailer,
          style: ElevatedButton.styleFrom(
            backgroundColor: retailerNavy,
            foregroundColor: Colors.white,
          ),
          child: Text(
            saving
                ? 'SAVING...'
                : 'SAVE RETAILER',
          ),
        ),
      ],
    );
  }
}

class _RetailerLoginDialog extends StatefulWidget {
  const _RetailerLoginDialog({required this.shop, required this.mobile});
  final String shop;
  final String mobile;
  @override
  State<_RetailerLoginDialog> createState() => _RetailerLoginDialogState();
}

class _RetailerLoginDialogState extends State<_RetailerLoginDialog> {
  final form = GlobalKey<FormState>();
  final password = TextEditingController();
  final confirm = TextEditingController();
  bool verified = false;

  @override
  void dispose() {
    password.dispose();
    confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Create / Reset Retailer Login'),
    content: SingleChildScrollView(child: Form(key: form, child: Column(
      mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.shop, style: const TextStyle(fontWeight: FontWeight.bold)),
        Text('Registered mobile / User ID: ${widget.mobile}'),
        const SizedBox(height: 12),
        TextFormField(controller: password, obscureText: true, autocorrect: false,
          enableSuggestions: false, decoration: const InputDecoration(labelText: 'New password'),
          validator: (v) => (v ?? '').length < 8 || (v ?? '').length > 128 ? 'Use 8–128 characters' : null),
        TextFormField(controller: confirm, obscureText: true, autocorrect: false,
          enableSuggestions: false, decoration: const InputDecoration(labelText: 'Confirm password'),
          validator: (v) => v != password.text ? 'Passwords do not match' : null),
        CheckboxListTile(contentPadding: EdgeInsets.zero, value: verified,
          onChanged: (v) => setState(() => verified = v == true),
          title: const Text('I verified the shop owner in person and have their permission to create or reset their login.')),
      ],
    ))),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCEL')),
      FilledButton(onPressed: !verified ? null : () {
        if (form.currentState!.validate()) {
          Navigator.pop(context, password.text);
        }
      }, child: const Text('SAVE LOGIN')),
    ],
  );
}
