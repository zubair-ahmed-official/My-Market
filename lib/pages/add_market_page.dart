// lib/pages/add_market_page.dart
import 'dart:typed_data';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';               // ✅ storage
import 'package:image_picker/image_picker.dart';                       // ✅ picker
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class AddMarketPage extends StatefulWidget {
  const AddMarketPage({super.key});

  @override
  State<AddMarketPage> createState() => _AddMarketPageState();
}

class _AddMarketPageState extends State<AddMarketPage> {
  final _formKey = GlobalKey<FormState>();

  final _nameCtrl = TextEditingController();
  final _subtitleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  // Opening hours
  bool _openDaily = true;
  TimeOfDay _openAt = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _closeAt = const TimeOfDay(hour: 16, minute: 0);

  // Market type dropdown
  static const _types = <String>['Farmers', 'Flea', 'Night', 'Organic'];
  String _selectedType = _types.first;

  // Images
  final ImagePicker _picker = ImagePicker();                           // ✅
  final List<XFile> _pickedImages = [];                                // ✅

  // Map
  final _mapController = MapController();
  final _brand = const Color(0xFF8BC34A);
  LatLng _center = LatLng(-42.8821, 147.3272); // Hobart default
  LatLng? _selected;

  bool _saving = false;

  Future<void> _ensureLoggedIn() async {
    final auth = FirebaseAuth.instance;
    if (auth.currentUser == null) {
      await auth.signInAnonymously();
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _subtitleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  // ---------- Helpers ----------
  List<String> _keywordsFrom(String s) {
    final w = s
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();
    final prefixes = <String>[];
    for (final t in w) {
      for (var i = 1; i <= t.length; i++) {
        prefixes.add(t.substring(0, i));
      }
    }
    return {...w, ...prefixes}.toList();
  }

  String _hhmm(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  bool _isOpenNowLocal(TimeOfDay start, TimeOfDay end) {
    final now = TimeOfDay.now();
    final n = now.hour * 60 + now.minute;
    final s = start.hour * 60 + start.minute;
    final e = end.hour * 60 + end.minute;
    if (e <= s) return false;
    return n >= s && n < e;
  }

  // ---------- Images: pick + upload ----------
  Future<void> _pickImages() async {
    final files = await _picker.pickMultiImage(imageQuality: 85);
    if (files.isNotEmpty) {
      setState(() => _pickedImages.addAll(files));
    }
  }

  Future<List<String>> _uploadImages(String marketId) async {
    if (_pickedImages.isEmpty) return const <String>[];

    final storage = FirebaseStorage.instance;
    final urls = <String>[];

    // Upload sequentially to keep memory usage down & ensure awaited order
    for (final x in _pickedImages) {
      try {
        final bytes = await x.readAsBytes();

        // make a stable unique filename
        final fileName =
            '${DateTime.now().millisecondsSinceEpoch}_${x.name.hashCode}.jpg';

        final ref = storage.ref().child('markets/$marketId/photos/$fileName');

        // Upload and then read the URL **from the returned snapshot's ref**
        final meta = SettableMetadata(contentType: 'image/jpeg');
        final snapshot = await ref.putData(bytes, meta);

        final url = await snapshot.ref.getDownloadURL(); // ✅ avoids not-found
        urls.add(url);
      } catch (e) {
        // If one image fails, continue with others but surface a message.
        debugPrint('Image upload failed: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Photo upload failed for one image: $e')),
          );
        }
      }
    }
    return urls;
  }

  Future<void> _saveMarket() async {
    await _ensureLoggedIn();
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    if (_selected == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please tap on the map to choose a location.')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final db = FirebaseFirestore.instance;
      final markets = db.collection('markets');
      final details = db.collection('market_details');

      final newRef = markets.doc();
      final marketId = newRef.id;

      final now = FieldValue.serverTimestamp();
      final name = _nameCtrl.text.trim();
      final subtitle = _subtitleCtrl.text.trim();
      final description = _descCtrl.text.trim();
      final type = _selectedType;
      final lat = _selected!.latitude;
      final lng = _selected!.longitude;

      final keywords = _keywordsFrom('$name $subtitle $type');

      final hoursMap = {
        'schema': 'daily',
        'daily': _openDaily,
        'open': _hhmm(_openAt),
        'close': _hhmm(_closeAt),
      };
      final hoursText =
          '${_openAt.format(context)} – ${_closeAt.format(context)}'
          '${_openDaily ? '' : ' (selected days)'}';

      final computedOpenNow = _openDaily && _isOpenNowLocal(_openAt, _closeAt);

      // ✅ Upload images first, get their URLs
      final imageUrls = await _uploadImages(marketId);

      final batch = db.batch();
      final uid = FirebaseAuth.instance.currentUser!.uid;

      batch.set(newRef, {
        'id': marketId,
        'name': name,
        'subtitle': subtitle,
        'description': description,
        'rating': 0.0,
        'openNow': computedOpenNow,
        'featured': false,
        'type': type,
        'latLng': {'lat': lat, 'lng': lng},
        'images': imageUrls,                 // ✅ stored images
        'hoursText': hoursText,
        'hours': hoursMap,
        'nameKeywords': keywords,
        'ownerUid': uid,
        'status': 'pending',
        'approvedBy': null,
        'approvedAt': null,
        'createdAt': now,
        'updatedAt': now,
      });

      batch.set(details.doc(marketId), {
        'marketId': marketId,
        'name': name,
        'subtitle': subtitle,
        'description': description,
        'hoursText': hoursText,
        'hours': hoursMap,
        'type': type,
        'location': {'lat': lat, 'lng': lng},
        'amenities': [],
        'photos': imageUrls,                 // ✅ stored photos (detail doc)
        'contact': {'phone': '', 'email': '', 'website': ''},
        'ownerUid': uid,
        'status': 'pending',
        'createdAt': now,
        'updatedAt': now,
      });

      await batch.commit();

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Market saved successfully.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Save failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickOpenTime() async {
    final t = await showTimePicker(context: context, initialTime: _openAt);
    if (t != null) setState(() => _openAt = t);
  }

  Future<void> _pickCloseTime() async {
    final t = await showTimePicker(context: context, initialTime: _closeAt);
    if (t != null) setState(() => _closeAt = t);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Add New Market'),
        backgroundColor: _brand,
        foregroundColor: Colors.white,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'Market Name'),
              validator: (v) =>
              (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
            ),
            TextFormField(
              controller: _subtitleCtrl,
              decoration: const InputDecoration(labelText: 'Subtitle'),
            ),
            TextFormField(
              controller: _descCtrl,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            const SizedBox(height: 12),

            DropdownButtonFormField<String>(
              value: _selectedType,
              decoration: const InputDecoration(
                labelText: 'Market Type',
                border: OutlineInputBorder(),
              ),
              items: _types
                  .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                  .toList(),
              onChanged: (v) => setState(() => _selectedType = v ?? _types.first),
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                const Text('Open daily'),
                const SizedBox(width: 6),
                Switch(
                  value: _openDaily,
                  activeColor: _brand,
                  onChanged: (v) => setState(() => _openDaily = v),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Opens'),
                    subtitle: Text(_openAt.format(context)),
                    trailing: IconButton(
                      icon: const Icon(Icons.access_time),
                      onPressed: _pickOpenTime,
                    ),
                  ),
                ),
                Expanded(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Closes'),
                    subtitle: Text(_closeAt.format(context)),
                    trailing: IconButton(
                      icon: const Icon(Icons.access_time),
                      onPressed: _pickCloseTime,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 24),

            // ---- Photos UI ----
            Row(
              children: [
                ElevatedButton.icon(
                  icon: const Icon(Icons.photo_library),
                  label: const Text('Add Photos'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _brand,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _pickImages,
                ),
                const SizedBox(width: 12),
                Text(
                  _pickedImages.isEmpty
                      ? 'No images selected'
                      : '${_pickedImages.length} selected',
                ),
              ],
            ),
            const SizedBox(height: 10),

            if (_pickedImages.isNotEmpty)
              SizedBox(
                height: 86,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _pickedImages.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => FutureBuilder<Uint8List>(
                    future: _pickedImages[i].readAsBytes(),
                    builder: (context, snap) {
                      if (!snap.hasData) {
                        return const SizedBox(
                          width: 86,
                          height: 86,
                          child: Center(
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        );
                      }
                      return Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.memory(
                              snap.data!,
                              width: 86,
                              height: 86,
                              fit: BoxFit.cover,
                            ),
                          ),
                          Positioned(
                            top: 4,
                            right: 4,
                            child: InkWell(
                              onTap: () => setState(() {
                                _pickedImages.removeAt(i);
                              }),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.black54,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                padding: const EdgeInsets.all(2),
                                child: const Icon(Icons.close,
                                    size: 16, color: Colors.white),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),

            const SizedBox(height: 16),

            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: 260,
                child: FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _center,
                    initialZoom: 13,
                    onTap: (tap, ll) => setState(() => _selected = ll),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                      'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                      subdomains: const ['a', 'b', 'c'],
                      userAgentPackageName: 'com.example.mymarket',
                    ),
                    if (_selected != null)
                      MarkerLayer(markers: [
                        Marker(
                          point: _selected!,
                          width: 40,
                          height: 40,
                          child: const Icon(Icons.location_on,
                              size: 36, color: Colors.red),
                        ),
                      ]),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),

            Row(
              children: [
                Icon(Icons.place,
                    color: _selected == null ? Colors.grey : _brand, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _selected == null
                        ? 'Tap on the map to set location'
                        : 'Selected: ${_selected!.latitude.toStringAsFixed(6)}, '
                        '${_selected!.longitude.toStringAsFixed(6)}',
                  ),
                ),
                if (_selected != null)
                  TextButton(
                    onPressed: () => _mapController.move(_selected!, 16),
                    child: const Text('Recenter'),
                  ),
              ],
            ),
            const SizedBox(height: 16),

            ElevatedButton.icon(
              onPressed: _saving ? null : _saveMarket,
              icon: _saving
                  ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
                  : const Icon(Icons.save),
              label: Text(_saving ? 'Saving...' : 'Save Market'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _brand,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
