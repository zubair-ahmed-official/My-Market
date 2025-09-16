// lib/pages/add_market_page.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:firebase_auth/firebase_auth.dart';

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
  final _hoursCtrl = TextEditingController();
  final _typeCtrl = TextEditingController();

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
    _hoursCtrl.dispose();
    _typeCtrl.dispose();
    super.dispose();
  }

  List<String> _keywordsFrom(String s) {
    final w = s
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();
    // simple prefix search support
    final prefixes = <String>[];
    for (final t in w) {
      for (var i = 1; i <= t.length; i++) {
        prefixes.add(t.substring(0, i));
      }
    }
    return {...w, ...prefixes}.toList();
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

      final newRef = markets.doc(); // generate shared id
      final marketId = newRef.id;

      final now = FieldValue.serverTimestamp();
      final name = _nameCtrl.text.trim();
      final subtitle = _subtitleCtrl.text.trim();
      final description = _descCtrl.text.trim();
      final hoursText = _hoursCtrl.text.trim();
      final type = _typeCtrl.text.trim();
      final lat = _selected!.latitude;
      final lng = _selected!.longitude;

      final keywords = _keywordsFrom('$name $subtitle $type');

      final batch = db.batch();

      // 1) Summary doc for lists/maps
      batch.set(newRef, {
        'id': marketId,
        'name': name,
        'subtitle': subtitle,
        'rating': 0.0,
        'openNow': true,
        'featured': false,
        'type': type,
        'latLng': {'lat': lat, 'lng': lng},
        'images': [], // optional cover image URLs
        'nameKeywords': keywords,
        'createdAt': now,
        'updatedAt': now,
      });

      // 2) Full details doc
      batch.set(details.doc(marketId), {
        'marketId': marketId,
        'name': name,
        'subtitle': subtitle,
        'description': description,
        'hoursText': hoursText,
        'type': type,
        'location': {'lat': lat, 'lng': lng},
        'amenities': [],          // extend as needed
        'photos': [],             // for gallery
        'contact': {
          'phone': '',
          'email': '',
          'website': '',
        },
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
            TextFormField(
              controller: _hoursCtrl,
              decoration:
              const InputDecoration(labelText: 'Opening Hours (e.g., 9am–4pm)'),
            ),
            TextFormField(
              controller: _typeCtrl,
              decoration:
              const InputDecoration(labelText: 'Market Type (e.g., Farmers)'),
            ),
            const SizedBox(height: 16),

            // Map picker (flutter_map)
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
                    onPressed: () =>
                        _mapController.move(_selected!, 16),
                    child: const Text('Recenter'),
                  ),
              ],
            ),

            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _saving ? null : _saveMarket,
              icon: _saving
                  ? const SizedBox(
                  width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.save),
              label: Text(_saving ? 'Saving...' : 'Save Market'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _brand,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
