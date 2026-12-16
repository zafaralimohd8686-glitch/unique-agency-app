

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;

class AdvertisementManagementScreen extends StatefulWidget {
  const AdvertisementManagementScreen({super.key});

  @override
  State<AdvertisementManagementScreen> createState() =>
      _AdvertisementManagementScreenState();
}

class _AdvertisementManagementScreenState
    extends State<AdvertisementManagementScreen> {

  static const Color navy = Color(0xFF08275D);
  static const Color gold = Color(0xFFFFD66B);

  static const String cloudName = 'uq1xlf3j';
  static const String uploadPreset = 'unique_agency_products';

  final db = FirebaseFirestore.instance;
  final picker = ImagePicker();

  final titleController = TextEditingController();
  final messageController = TextEditingController();
  final mediaController = TextEditingController();

  String adType = 'text';
  bool enabled = false;
  bool loading = true;
  bool saving = false;
  bool uploading = false;
  bool adminAllowed = false;

  DateTime? startAt;
  DateTime? expiryAt;

  List<String> imageUrls = [];

  DocumentReference<Map<String, dynamic>> get adRef =>
      db.collection('offers').doc('live_announcement');

  @override
  void initState() {
    super.initState();
    loadAdvertisement();
  }

  @override
  void dispose() {
    titleController.dispose();
    messageController.dispose();
    mediaController.dispose();
    super.dispose();
  }

  void notify(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<bool> checkAdmin() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) return false;

    final doc = await db.collection('users').doc(user.uid).get();

    final data = doc.data();

    return doc.exists &&
        data?['active'] == true &&
        data?['role'] == 'admin';
  }

  Future<void> loadAdvertisement() async {
    if (mounted) {
      setState(() => loading = true);
    }

    try {
      final allowed = await checkAdmin();

      if (!mounted) return;

      if (!allowed) {
        setState(() {
          adminAllowed = false;
          loading = false;
        });
        return;
      }

      final doc = await adRef.get();
      final data = doc.data() ?? {};

      if (!mounted) return;

      setState(() {
        adminAllowed = true;

        titleController.text =
            (data['title'] ?? '').toString();

        messageController.text =
            (data['message'] ?? '').toString();

        mediaController.text =
            (data['mediaUrl'] ?? '').toString();

        final savedType =
            (data['type'] ?? 'text').toString();

        adType = [
          'text',
          'image',
          'video',
          'slideshow'
        ].contains(savedType)
            ? savedType
            : 'text';

        enabled = data['enabled'] == true;

        startAt = data['startAt'] is Timestamp
            ? (data['startAt'] as Timestamp).toDate()
            : null;

        expiryAt = data['expiryAt'] is Timestamp
            ? (data['expiryAt'] as Timestamp).toDate()
            : null;

        imageUrls = data['imageUrls'] is List
            ? (data['imageUrls'] as List)
                .whereType<String>()
                .toList()
            : [];

        loading = false;
      });

    } catch (e) {
      if (!mounted) return;

      setState(() => loading = false);

      notify('Loading failed: $e');
    }
  }

  bool validUrl(String value) {
    final uri = Uri.tryParse(value.trim());

    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty;
  }

  String dateText(DateTime? date) {
    if (date == null) return 'Not selected';

    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    final h = date.hour.toString().padLeft(2, '0');
    final min = date.minute.toString().padLeft(2, '0');

    return '$d/$m/${date.year}  $h:$min';
  }

  Future<void> selectDate(bool isStart) async {
    final now = DateTime.now();

    final current = isStart ? startAt : expiryAt;

    final first = DateTime(now.year - 2);
    final last = DateTime(now.year + 5);

    var initial = current ?? now;

    if (initial.isBefore(first) ||
        initial.isAfter(last)) {
      initial = now;
    }

    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );

    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
        current ?? now,
      ),
    );

    if (time == null || !mounted) return;

    final selected = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );

    setState(() {
      if (isStart) {
        startAt = selected;
      } else {
        expiryAt = selected;
      }
    });
  }

  Future<String> uploadFile(
    XFile file,
    String resourceType,
  ) async {

    final size = await file.length();

    final maxSize = resourceType == 'video'
        ? 20 * 1024 * 1024
        : 5 * 1024 * 1024;

    if (size > maxSize) {
      throw Exception(
        resourceType == 'video'
            ? 'Video must be smaller than 20 MB.'
            : 'Image must be smaller than 5 MB.',
      );
    }

    final uri = Uri.parse(
      'https://api.cloudinary.com/v1_1/'
      '$cloudName/$resourceType/upload',
    );

    final request = http.MultipartRequest('POST', uri);

    request.fields['upload_preset'] = uploadPreset;
    request.fields['folder'] =
        'unique_agency_advertisements';

    request.files.add(
      await http.MultipartFile.fromPath(
        'file',
        file.path,
      ),
    );

    final streamed = await request.send().timeout(
      const Duration(minutes: 3),
    );

    final response = await http.Response.fromStream(
      streamed,
    ).timeout(
      const Duration(minutes: 3),
    );

    final result = jsonDecode(response.body);

    if (response.statusCode < 200 ||
        response.statusCode >= 300) {
      throw Exception(
        result['error']?['message'] ??
            'Cloudinary upload failed.',
      );
    }

    final url = result['secure_url']?.toString() ?? '';

    if (!validUrl(url)) {
      throw Exception('Invalid uploaded media URL.');
    }

    return url;
  }

  Future<void> selectImage() async {
    if (uploading || saving) return;

    try {
      final image = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 1280,
      );

      if (image == null || !mounted) return;

      setState(() => uploading = true);

      final url = await uploadFile(image, 'image');

      if (!mounted) return;

      setState(() {
        mediaController.text = url;
      });

      notify('Photo uploaded successfully.');

    } catch (e) {
      notify('Photo upload failed: $e');
    } finally {
      if (mounted) {
        setState(() => uploading = false);
      }
    }
  }

  Future<void> selectVideo() async {
    if (uploading || saving) return;

    try {
      final video = await picker.pickVideo(
        source: ImageSource.gallery,
      );

      if (video == null || !mounted) return;

      if (!video.name.toLowerCase().endsWith('.mp4')) {
        throw Exception('Please select an MP4 video.');
      }

      setState(() => uploading = true);

      final url = await uploadFile(video, 'video');

      if (!mounted) return;

      setState(() {
        mediaController.text = url;
      });

      notify('Video uploaded successfully.');

    } catch (e) {
      notify('Video upload failed: $e');
    } finally {
      if (mounted) {
        setState(() => uploading = false);
      }
    }
  }

  Future<void> selectSlideshowImages() async {
    if (uploading || saving) return;

    try {
      final images = await picker.pickMultiImage(
        imageQuality: 80,
        maxWidth: 1280,
      );

      if (images.isEmpty || !mounted) return;

      if (imageUrls.length + images.length > 5) {
        notify('Maximum 5 slideshow images allowed.');
        return;
      }

      setState(() => uploading = true);

      for (final image in images) {
        final url = await uploadFile(image, 'image');

        if (!mounted) return;

        setState(() {
          imageUrls.add(url);
        });
      }

      notify('Slideshow images uploaded.');

    } catch (e) {
      notify('Slideshow upload failed: $e');
    } finally {
      if (mounted) {
        setState(() => uploading = false);
      }
    }
  }

  Future<void> publishAdvertisement() async {
    if (saving || uploading) return;

    final title = titleController.text.trim();
    final message = messageController.text.trim();
    final mediaUrl = mediaController.text.trim();

    if (enabled) {
      if (title.isEmpty && message.isEmpty) {
        notify('Please enter a title or scrolling message.');
        return;
      }

      if ((adType == 'image' || adType == 'video') &&
          !validUrl(mediaUrl)) {
        notify('Please upload valid advertisement media.');
        return;
      }

      if (adType == 'slideshow' &&
          (imageUrls.isEmpty ||
              imageUrls.any((url) => !validUrl(url)))) {
        notify('Please upload slideshow images.');
        return;
      }

      if (expiryAt != null &&
          !expiryAt!.isAfter(DateTime.now())) {
        notify('Expiry date must be in the future.');
        return;
      }
    }

    if (startAt != null &&
        expiryAt != null &&
        !expiryAt!.isAfter(startAt!)) {
      notify('Expiry must be after the starting date.');
      return;
    }

    setState(() => saving = true);

    try {
      if (!await checkAdmin()) {
        throw Exception('Admin access required.');
      }

      final user = FirebaseAuth.instance.currentUser!;

      await adRef.set({
        'title': title,
        'message': message,
        'type': adType,
        'enabled': enabled,

        'mediaUrl':
            adType == 'image' || adType == 'video'
                ? mediaUrl
                : '',

        'imageUrls':
            adType == 'slideshow'
                ? imageUrls
                : <String>[],

        'startAt': startAt == null
            ? null
            : Timestamp.fromDate(startAt!),

        'expiryAt': expiryAt == null
            ? null
            : Timestamp.fromDate(expiryAt!),

        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': user.uid,

      }, SetOptions(merge: true));

      notify(
        enabled
            ? 'Advertisement published successfully.'
            : 'Advertisement saved and disabled.',
      );

    } catch (e) {
      notify('Publish failed: $e');
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  Future<void> disableAdvertisement() async {
    if (saving || uploading) return;

    setState(() => saving = true);

    try {
      if (!await checkAdmin()) {
        throw Exception('Admin access required.');
      }

      await adRef.set({
        'enabled': false,
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy':
            FirebaseAuth.instance.currentUser!.uid,
      }, SetOptions(merge: true));

      if (!mounted) return;

      setState(() => enabled = false);

      notify('Live advertisement disabled.');

    } catch (e) {
      notify('Disable failed: $e');
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  Widget sectionTitle(
    String title,
    IconData icon,
  ) {
    return Padding(
      padding: const EdgeInsets.only(
        top: 18,
        bottom: 10,
      ),
      child: Row(
        children: [
          Icon(icon, color: navy),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: navy,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget photoPreview(String url) {
    return Image.network(
      url,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) {
        return const Center(
          child: Icon(
            Icons.broken_image,
            size: 45,
            color: Colors.white,
          ),
        );
      },
    );
  }

  Widget preview() {
    Widget content;

    if (adType == 'image' &&
        validUrl(mediaController.text)) {

      content = photoPreview(
        mediaController.text.trim(),
      );

    } else if (adType == 'slideshow' &&
        imageUrls.isNotEmpty) {

      content = PageView.builder(
        itemCount: imageUrls.length,
        itemBuilder: (context, index) {
          return photoPreview(imageUrls[index]);
        },
      );

    } else if (adType == 'video') {

      content = const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.play_circle_fill,
            size: 65,
            color: gold,
          ),
          SizedBox(height: 10),
          Text(
            'Video Advertisement',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            'Playback available in Staff App',
            style: TextStyle(color: Colors.white70),
          ),
        ],
      );

    } else {

      content = Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.campaign_rounded,
              color: gold,
              size: 50,
            ),
            const SizedBox(height: 12),
            Text(
              titleController.text.trim().isEmpty
                  ? 'UNIQUE AGENCY'
                  : titleController.text.trim(),
              textAlign: TextAlign.center,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 23,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: gold, width: 2),
        boxShadow: [
          BoxShadow(
            color: navy.withOpacity(0.25),
            blurRadius: 15,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              color: navy,
              padding: const EdgeInsets.all(10),
              child: const Text(
                'ADVERTISEMENT PREVIEW',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: gold,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Container(
              height: 210,
              width: double.infinity,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xFF08275D),
                    Color(0xFF6542AC),
                  ],
                ),
              ),
              child: content,
            ),
            Container(
              width: double.infinity,
              color: gold,
              padding: const EdgeInsets.all(12),
              child: Text(
                messageController.text.trim().isEmpty
                    ? 'Welcome to Unique Agency'
                    : messageController.text.trim(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: navy,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget typeButton(
    String type,
    String label,
    IconData icon,
    Color color,
  ) {
    final selected = adType == type;

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: saving || uploading
          ? null
          : () {
              setState(() {
                if (adType != type) {
                  mediaController.clear();
                }

                adType = type;
              });
            },
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              color,
              Color.lerp(color, Colors.black, 0.25)!,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? gold : Colors.transparent,
            width: 3,
          ),
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(0.35),
              blurRadius: 8,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white, size: 32),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (selected)
              const Icon(
                Icons.check_circle,
                color: gold,
                size: 18,
              ),
          ],
        ),
      ),
    );
  }

  Widget dateCard(
    String label,
    DateTime? date,
    bool isStart,
  ) {
    return Card(
      child: ListTile(
        leading: const Icon(
          Icons.calendar_month,
          color: navy,
        ),
        title: Text(label),
        subtitle: Text(dateText(date)),
        onTap: saving || uploading
            ? null
            : () => selectDate(isStart),
        trailing: IconButton(
          icon: const Icon(Icons.clear),
          onPressed: saving || uploading
              ? null
              : () {
                  setState(() {
                    if (isStart) {
                      startAt = null;
                    } else {
                      expiryAt = null;
                    }
                  });
                },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {

    final busy = saving || uploading;

    return Scaffold(
      backgroundColor: const Color(0xFFF1F5FC),

      appBar: AppBar(
        backgroundColor: navy,
        foregroundColor: Colors.white,
        title: const Text('Advertisement Management'),
        actions: [
          IconButton(
            onPressed: busy || loading
                ? null
                : loadAdvertisement,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),

      body: loading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : !adminAllowed
              ? const Center(
                  child: Text(
                    'Admin access required or loading failed.',
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [

                    // PREMIUM HEADER

                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [
                            navy,
                            Color(0xFF2458A5),
                          ],
                        ),
                        borderRadius:
                            BorderRadius.circular(22),
                        boxShadow: [
                          BoxShadow(
                            color: navy.withOpacity(0.3),
                            blurRadius: 12,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: const Column(
                        children: [
                          Icon(
                            Icons.campaign_rounded,
                            color: gold,
                            size: 50,
                          ),
                          SizedBox(height: 10),
                          Text(
                            'UNIQUE AGENCY',
                            style: TextStyle(
                              color: gold,
                              fontSize: 23,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 5),
                          Text(
                            'Live Advertisement Control',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                            ),
                          ),
                          SizedBox(height: 5),
                          Text(
                            'Manage announcements and offers',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),

                    sectionTitle(
                      'Advertisement Status',
                      Icons.settings,
                    ),

                    Card(
                      child: SwitchListTile(
                        activeColor: Colors.green,
                        title: Text(
                          enabled
                              ? 'Advertisement Enabled'
                              : 'Advertisement Disabled',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: const Text(
                          'Press Publish to apply changes',
                        ),
                        value: enabled,
                        onChanged: busy
                            ? null
                            : (value) {
                                setState(() {
                                  enabled = value;
                                });
                              },
                      ),
                    ),

                    sectionTitle(
                      'Select Advertisement Type',
                      Icons.dashboard_customize,
                    ),

                    GridView.count(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 1.35,
                      shrinkWrap: true,
                      physics:
                          const NeverScrollableScrollPhysics(),
                      children: [
                        typeButton(
                          'text',
                          'Scrolling Text',
                          Icons.text_fields,
                          const Color(0xFF1769E8),
                        ),
                        typeButton(
                          'image',
                          'Photo Advertisement',
                          Icons.image,
                          const Color(0xFF159D75),
                        ),
                        typeButton(
                          'video',
                          'Video Advertisement',
                          Icons.video_library,
                          const Color(0xFF7655D9),
                        ),
                        typeButton(
                          'slideshow',
                          'Photo Slideshow',
                          Icons.photo_library,
                          const Color(0xFFE65C75),
                        ),
                      ],
                    ),

                    sectionTitle(
                      'Advertisement Content',
                      Icons.edit_note,
                    ),

                    TextField(
                      controller: titleController,
                      enabled: !busy,
                      maxLength: 100,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Advertisement Title',
                        prefixIcon: Icon(Icons.title),
                        border: OutlineInputBorder(),
                      ),
                    ),

                    const SizedBox(height: 12),

                    TextField(
                      controller: messageController,
                      enabled: !busy,
                      maxLines: 4,
                      maxLength: 500,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Scrolling Text / Announcement',
                        hintText:
                            'Enter latest offers and announcements',
                        border: OutlineInputBorder(),
                      ),
                    ),

                    if (adType == 'image') ...[

                      sectionTitle(
                        'Upload Advertisement Photo',
                        Icons.image,
                      ),

                      ElevatedButton.icon(
                        onPressed: busy ? null : selectImage,
                        icon: const Icon(Icons.photo_library),
                        label: const Text(
                          'Select Photo from Gallery',
                        ),
                      ),
                    ],

                    if (adType == 'video') ...[

                      sectionTitle(
                        'Upload Advertisement Video',
                        Icons.video_library,
                      ),

                      ElevatedButton.icon(
                        onPressed: busy ? null : selectVideo,
                        icon: const Icon(Icons.video_file),
                        label: const Text(
                          'Select MP4 Video',
                        ),
                      ),

                      const Text(
                        'Maximum upload size: 20 MB',
                        style: TextStyle(
                          color: Colors.black54,
                          fontSize: 12,
                        ),
                      ),
                    ],

                    if (adType == 'image' ||
                        adType == 'video') ...[

                      const SizedBox(height: 12),

                      TextField(
                        controller: mediaController,
                        enabled: !busy,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Media URL',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.link),
                        ),
                      ),
                    ],

                    if (adType == 'slideshow') ...[

                      sectionTitle(
                        'Slideshow Images',
                        Icons.photo_library,
                      ),

                      ElevatedButton.icon(
                        onPressed: busy
                            ? null
                            : selectSlideshowImages,
                        icon: const Icon(Icons.add_photo_alternate),
                        label: const Text(
                          'Select Multiple Photos',
                        ),
                      ),

                      const SizedBox(height: 10),

                      Text(
                        '${imageUrls.length} / 5 photos selected',
                      ),

                      const SizedBox(height: 10),

                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (int i = 0;
                              i < imageUrls.length;
                              i++)

                            Stack(
                              children: [
                                ClipRRect(
                                  borderRadius:
                                      BorderRadius.circular(12),
                                  child: Image.network(
                                    imageUrls[i],
                                    width: 95,
                                    height: 95,
                                    fit: BoxFit.cover,
                                    errorBuilder:
                                        (context, error, stackTrace) {
                                      return const SizedBox(
                                        width: 95,
                                        height: 95,
                                        child: Icon(
                                          Icons.broken_image,
                                        ),
                                      );
                                    },
                                  ),
                                ),

                                Positioned(
                                  top: 0,
                                  right: 0,
                                  child: InkWell(
                                    onTap: busy
                                        ? null
                                        : () {
                                            setState(() {
                                              imageUrls.removeAt(i);
                                            });
                                          },
                                    child: const CircleAvatar(
                                      radius: 13,
                                      backgroundColor: Colors.red,
                                      child: Icon(
                                        Icons.close,
                                        color: Colors.white,
                                        size: 16,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ],

                    if (uploading) ...[
                      const SizedBox(height: 15),
                      const LinearProgressIndicator(),
                      const SizedBox(height: 8),
                      const Text(
                        'Uploading advertisement media...',
                        textAlign: TextAlign.center,
                      ),
                    ],

                    sectionTitle(
                      'Advertisement Schedule',
                      Icons.calendar_month,
                    ),

                    dateCard(
                      'Start Date & Time',
                      startAt,
                      true,
                    ),

                    dateCard(
                      'Expiry Date & Time',
                      expiryAt,
                      false,
                    ),

                    const Padding(
                      padding: EdgeInsets.all(8),
                      child: Text(
                        'No start date = immediate start.\n'
                        'No expiry date = remains enabled '
                        'until manually disabled.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.black54,
                        ),
                      ),
                    ),

                    sectionTitle(
                      'Advertisement Preview',
                      Icons.visibility,
                    ),

                    preview(),

                    const SizedBox(height: 24),

                    SizedBox(
                      height: 55,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: navy,
                          foregroundColor: gold,
                        ),
                        onPressed: busy
                            ? null
                            : publishAdvertisement,
                        icon: saving
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  color: gold,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.publish),

                        label: Text(
                          saving
                              ? 'Saving...'
                              : 'PUBLISH ADVERTISEMENT',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    SizedBox(
                      height: 50,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red,
                        ),
                        onPressed: busy
                            ? null
                            : disableAdvertisement,
                        icon: const Icon(Icons.stop_circle),
                        label: const Text(
                          'STOP LIVE ADVERTISEMENT',
                        ),
                      ),
                    ),

                    const SizedBox(height: 30),

                    const Center(
                      child: Text(
                        'UNIQUE AGENCY\n'
                        'Arsapally, Nizamabad',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: navy,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),
                  ],
                ),
    );
  }
}
