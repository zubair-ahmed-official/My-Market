// lib/pages/add_market_page.dart
import 'dart:typed_data';
import 'dart:io';
import 'dart:convert';
import 'package:http/http.dart' as http;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart'; // storage
import 'package:image_picker/image_picker.dart';         // picker
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geocoding/geocoding.dart' as geo;        // geocoding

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

  // Manual address input
  final TextEditingController _addressCtrl = TextEditingController();
  bool _manualAddress = false;
  bool _searchingAddress = false; // UI spinner for forward search

  // Opening hours
  bool _openDaily = true;
  TimeOfDay _openAt = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _closeAt = const TimeOfDay(hour: 16, minute: 0);

  // Recurring (weekly) range
  bool _weekly = false;        // when true, use weekly day range instead of "daily"
  int _startDow = 1;           // 1..7 (Mon..Sun)
  int _endDow = 5;             // 1..7 (Mon..Sun)
  int _addrReq = 0;            // guards stale reverse-geocode responses

  // Market type dropdown
  static const _types = <String>[ 'Farmers', 'Flea', 'Night', 'Organic', 'Coffee Market', 'Clothes Market',
    'Food Van', 'School Fare', 'Garage Sale'];
  String _selectedType = _types.first;

  // Images
  final ImagePicker _picker = ImagePicker();
  final List<XFile> _pickedImages = [];

  // Map
  final _mapController = MapController();
  final _brand = const Color(0xFF8BC34A);
  LatLng _center = LatLng(-42.8821, 147.3272); // Hobart default
  LatLng? _selected;

  // Reverse geocode
  String? _selectedAddress;
  bool _resolvingAddress = false;

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    // rebuild so the search icon enablement follows text changes
    _addressCtrl.addListener(() => setState(() {}));
  }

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
    _addressCtrl.dispose();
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

  static const _dowNames = <int, String>{
    1: 'Mon', 2: 'Tue', 3: 'Wed', 4: 'Thu', 5: 'Fri', 6: 'Sat', 7: 'Sun'
  };

  List<int> _daysBetweenInclusive(int start, int end) {
    if (start <= end) return [for (var i = start; i <= end; i++) i];
    return [
      for (var i = start; i <= 7; i++) i,
      for (var i = 1; i <= end; i++) i,
    ];
  }

  String _weeklyRangeText(int start, int end) {
    return '${_dowNames[start]}–${_dowNames[end]}';
  }

  // ---------- Reverse geocode ----------
  Future<void> _reverseGeocode(LatLng ll) async {
    final myReq = ++_addrReq;
    setState(() {
      _selectedAddress = null;
      _resolvingAddress = true;
    });

    String? address;

    // 1) Device geocoder (not available on web)
    try {
      if (!kIsWeb) {
        final places = await geo.placemarkFromCoordinates(ll.latitude, ll.longitude);
        if (places.isNotEmpty) {
          final p = places.first;
          final parts = [
            if ((p.street ?? '').trim().isNotEmpty) p.street,
            if ((p.subLocality ?? '').trim().isNotEmpty) p.subLocality,
            if ((p.locality ?? '').trim().isNotEmpty) p.locality,
            if ((p.administrativeArea ?? '').trim().isNotEmpty) p.administrativeArea,
            if ((p.postalCode ?? '').trim().isNotEmpty) p.postalCode,
            if ((p.country ?? '').trim().isNotEmpty) p.country,
          ];
          final composed = parts.join(', ').trim();
          if (composed.isNotEmpty) address = composed;
        }
      }
    } catch (_) {}

    // 2) Fallback: Nominatim
    if (address == null || address.trim().isEmpty) {
      try {
        final uri = Uri.parse(
          'https://nominatim.openstreetmap.org/reverse'
              '?format=jsonv2&lat=${ll.latitude}&lon=${ll.longitude}&addressdetails=1',
        );
        final resp = await http.get(
          uri,
          headers: {'User-Agent': 'MyMarketApp/1.0 (you@example.com)'},
        );
        if (resp.statusCode == 200) {
          final data = jsonDecode(resp.body) as Map<String, dynamic>;
          final a = data['address'] as Map<String, dynamic>?;
          if (a != null) {
            final street = [
              a['house_number'],
              (a['road'] ?? a['pedestrian'] ?? a['footway'] ?? a['cycleway'])
            ].whereType<String>().join(' ').trim();
            final city = a['city'] ?? a['town'] ?? a['village'] ?? a['suburb'];
            final state = a['state'];
            final postcode = a['postcode'];
            final country = a['country'];
            final parts = [
              if (street.isNotEmpty) street,
              if (city != null) city,
              if (state != null) state,
              if (postcode != null) postcode,
              if (country != null) country,
            ];
            final composed = parts.join(', ').trim();
            address = composed.isNotEmpty
                ? composed
                : (data['display_name'] as String?);
          } else {
            address = data['display_name'] as String?;
          }
        }
      } catch (_) {}
    }

    if (!mounted || myReq != _addrReq) return;

    setState(() {
      _selectedAddress = (address?.trim().isNotEmpty ?? false) ? address : null;
      if (!_manualAddress) {
        _addressCtrl.text = _selectedAddress ?? '';
      }
      _resolvingAddress = false;
    });
  }

  // ---------- Forward geocode (address -> map select) ----------
  Future<void> _forwardGeocodeAndSelect(String query) async {
    if (query.trim().isEmpty) return;
    setState(() => _searchingAddress = true);

    LatLng? ll;
    String? prettyAddress;

    // A) Device geocoder first (not on web)
    try {
      if (!kIsWeb) {
        final results = await geo.locationFromAddress(query);
        if (results.isNotEmpty) {
          final r = results.first;
          ll = LatLng(r.latitude, r.longitude);
        }
      }
    } catch (_) {}

    // B) Fallback to Nominatim search
    if (ll == null) {
      try {
        final uri = Uri.parse(
          'https://nominatim.openstreetmap.org/search'
              '?q=${Uri.encodeQueryComponent(query)}&format=jsonv2&limit=1&addressdetails=1',
        );
        final resp = await http.get(
          uri,
          headers: {'User-Agent': 'MyMarketApp/1.0 (you@example.com)'},
        );
        if (resp.statusCode == 200) {
          final list = jsonDecode(resp.body) as List<dynamic>;
          if (list.isNotEmpty) {
            final m = list.first as Map<String, dynamic>;
            final lat = double.tryParse(m['lat'] as String? ?? '');
            final lon = double.tryParse(m['lon'] as String? ?? '');
            if (lat != null && lon != null) {
              ll = LatLng(lat, lon);
              prettyAddress = (m['display_name'] as String?)?.trim();
            }
          }
        }
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() => _searchingAddress = false);

    if (ll == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Address not found.')),
      );
      return;
    }

    // Select it on the map and resolve/display a clean address
    setState(() {
      _selected = ll!;
      _selectedAddress = prettyAddress; // may be null; reverse will refine
    });
    _mapController.move(ll!, 16);
    // Also run reverse geocode to normalize address text (fills field if manual off)
    await _reverseGeocode(ll!);
  }

  // ---------- Images ----------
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

    for (final x in _pickedImages) {
      try {
        final bytes = await x.readAsBytes();
        final fileName =
            '${DateTime.now().millisecondsSinceEpoch}_${x.name.hashCode}.jpg';
        final ref = storage.ref().child('markets/$marketId/photos/$fileName');
        final meta = SettableMetadata(contentType: 'image/jpeg');
        final snapshot = await ref.putData(bytes, meta);
        final url = await snapshot.ref.getDownloadURL();
        urls.add(url);
      } catch (e) {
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

      // ---------------- Hours payload & text ----------------
      Map<String, dynamic> hoursMap;
      String hoursText;

      if (_weekly) {
        final days = _daysBetweenInclusive(_startDow, _endDow);
        hoursMap = {
          'schema': 'weekly',
          'days': days,             // ex: [1,2,3,4,5]
          'open': _hhmm(_openAt),
          'close': _hhmm(_closeAt),
        };
        hoursText =
        '${_weeklyRangeText(_startDow, _endDow)}, ${_openAt.format(context)} – ${_closeAt.format(context)}';
      } else {
        hoursMap = {
          'schema': 'daily',
          'daily': _openDaily,
          'open': _hhmm(_openAt),
          'close': _hhmm(_closeAt),
        };
        hoursText =
        '${_openAt.format(context)} – ${_closeAt.format(context)}'
            '${_openDaily ? '' : ' (selected days)'}';
      }

      // openNow calculation
      bool computedOpenNow;
      if (_weekly) {
        final today = DateTime.now().weekday; // 1..7
        final inRange = _daysBetweenInclusive(_startDow, _endDow).contains(today);
        computedOpenNow = inRange && _isOpenNowLocal(_openAt, _closeAt);
      } else {
        computedOpenNow = _openDaily && _isOpenNowLocal(_openAt, _closeAt);
      }
      // ------------------------------------------------------

      // Upload images first
      final imageUrls = await _uploadImages(marketId);

      // Choose address to save (manual overrides reverse-geocoded)
      final String addressToSave =
      (_manualAddress && _addressCtrl.text.trim().isNotEmpty)
          ? _addressCtrl.text.trim()
          : (_selectedAddress ?? '');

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
        'address': addressToSave,
        'images': imageUrls,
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
        'address': addressToSave,
        'amenities': [],
        'photos': imageUrls,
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
    final canSearch = _addressCtrl.text.trim().isNotEmpty && !_searchingAddress;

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

            // Daily vs Weekly (recurring range)
            SwitchListTile(
              value: _weekly,
              activeColor: _brand,
              contentPadding: EdgeInsets.zero,
              title: const Text('Recurring (weekly range)'),
              subtitle: const Text('Choose day range when enabled'),
              onChanged: (v) => setState(() => _weekly = v),
            ),
            if (_weekly)
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: _startDow,
                      decoration: const InputDecoration(
                        labelText: 'From',
                        border: OutlineInputBorder(),
                      ),
                      items: [1, 2, 3, 4, 5, 6, 7]
                          .map((d) => DropdownMenuItem(
                          value: d, child: Text(_dowNames[d]!)))
                          .toList(),
                      onChanged: (v) => setState(() => _startDow = v ?? 1),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: _endDow,
                      decoration: const InputDecoration(
                        labelText: 'To',
                        border: OutlineInputBorder(),
                      ),
                      items: [1, 2, 3, 4, 5, 6, 7]
                          .map((d) => DropdownMenuItem(
                          value: d, child: Text(_dowNames[d]!)))
                          .toList(),
                      onChanged: (v) => setState(() => _endDow = v ?? 5),
                    ),
                  ),
                ],
              ),

            if (!_weekly) ...[
              const SizedBox(height: 8),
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
            ],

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

            // ===== Manual address toggle + input + SEARCH =====
            SwitchListTile(
              value: _manualAddress,
              activeColor: _brand,
              contentPadding: EdgeInsets.zero,
              title: const Text('Enter address manually'),
              subtitle: const Text('Turn on to type and search a custom address'),
              onChanged: (v) {
                setState(() {
                  _manualAddress = v;
                  if (!v) {
                    _addressCtrl.text = _selectedAddress ?? '';
                  }
                });
              },
            ),
            TextFormField(
              controller: _addressCtrl,
              enabled: _manualAddress, // read-only if manual is off
              maxLines: 2,
              decoration: InputDecoration(
                labelText: 'Address',
                hintText: '48 Elizabeth St, Hobart TAS 7000, Australia',
                border: const OutlineInputBorder(),
                suffixIcon: _searchingAddress
                    ? const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
                    : IconButton(
                  tooltip: 'Search address',
                  icon: const Icon(Icons.search),
                  onPressed: (_manualAddress && canSearch)
                      ? () => _forwardGeocodeAndSelect(_addressCtrl.text)
                      : null,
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
                    onTap: (tap, ll) {
                      setState(() {
                        _selected = ll;
                        _selectedAddress = null;
                      });
                      _reverseGeocode(ll);
                    },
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.place,
                    color: _selected == null ? Colors.grey : _brand, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: _selected == null
                      ? const Text('Tap on the map to set location')
                      : (_resolvingAddress
                      ? const Text('Resolving address…')
                      : Text(
                    _selectedAddress?.isNotEmpty == true
                        ? _selectedAddress!
                        : 'Selected: ${_selected!.latitude.toStringAsFixed(6)}, '
                        '${_selected!.longitude.toStringAsFixed(6)}',
                  )),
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
