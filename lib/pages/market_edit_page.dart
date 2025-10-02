// lib/pages/market_edit_page.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../data/market.dart';

class MarketEditPage extends StatefulWidget {
  final Market market;
  const MarketEditPage({super.key, required this.market});

  @override
  State<MarketEditPage> createState() => _MarketEditPageState();
}

class _MarketEditPageState extends State<MarketEditPage> {
  final _formKey = GlobalKey<FormState>();

  // brand + map
  final _brand = const Color(0xFF8BC34A);
  final _mapController = MapController();

  // controllers
  late TextEditingController _nameCtrl;
  late TextEditingController _subtitleCtrl;
  late TextEditingController _descCtrl;

  // type dropdown (keep same options/feel as Add page)
  static const _types = <String>['Farmers', 'Flea', 'Night', 'Organic'];
  late String _selectedType;

  // hours
  bool _openDaily = true;
  late TimeOfDay _openAt;
  late TimeOfDay _closeAt;

  // computed “open now” is derived at save time (same as Add page)
  // map selection
  late LatLng _center;          // initial map center (Hobart as fallback)
  LatLng? _selected;            // selected point (initially current market pos)

  bool _saving = false;

  // ---------- helpers (mirroring Add page) ----------
  String _hhmm(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, "0")}:${t.minute.toString().padLeft(2, "0")}';

  bool _isOpenNowLocal(TimeOfDay start, TimeOfDay end) {
    final now = TimeOfDay.now();
    final n = now.hour * 60 + now.minute;
    final s = start.hour * 60 + start.minute;
    final e = end.hour * 60 + end.minute;
    if (e <= s) return false;
    return n >= s && n < e;
  }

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

  // Try to parse "HH:mm" string if present; else fallback
  TimeOfDay _parseHHmmOr(TimeOfDay fallback, String? hhmm) {
    if (hhmm == null) return fallback;
    final m = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(hhmm);
    if (m == null) return fallback;
    final h = int.tryParse(m.group(1)!);
    final min = int.tryParse(m.group(2)!);
    if (h == null || min == null) return fallback;
    return TimeOfDay(hour: h, minute: min);
  }

  Future<void> _ensureLoggedIn() async {
    final auth = FirebaseAuth.instance;
    if (auth.currentUser == null) {
      await auth.signInAnonymously();
    }
  }

  @override
  void initState() {
    super.initState();
    final m = widget.market;

    _nameCtrl = TextEditingController(text: m.name);
    _subtitleCtrl = TextEditingController(text: m.subtitle);
    _descCtrl = TextEditingController(text: m.description);

    _selectedType = m.type?.isNotEmpty == true && _types.contains(m.type)
        ? m.type!
        : _types.first;

    // hours: prefer structured if you have it on Market (adjust if your model differs)
    // We’ll try to pull hours from details on load via passed Market if available.
    // Fallbacks mirror Add page defaults.
    final hoursOpen = m.hours?['open'] as String?;
    final hoursClose = m.hours?['close'] as String?;
    final daily = m.hours?['daily'] as bool?;
    _openDaily = daily ?? true;
    _openAt = _parseHHmmOr(const TimeOfDay(hour: 9, minute: 0), hoursOpen);
    _closeAt = _parseHHmmOr(const TimeOfDay(hour: 16, minute: 0), hoursClose);

    // map center + selected point from current market
    final lat = m.latLng.latitude;
    final lng = m.latLng.longitude;
    _selected = LatLng(lat, lng);
    _center = _selected ?? LatLng(-42.8821, 147.3272); // Hobart default
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _subtitleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickOpenTime() async {
    final t = await showTimePicker(context: context, initialTime: _openAt);
    if (t != null) setState(() => _openAt = t);
  }

  Future<void> _pickCloseTime() async {
    final t = await showTimePicker(context: context, initialTime: _closeAt);
    if (t != null) setState(() => _closeAt = t);
  }

  Future<void> _saveEdits() async {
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

      final id = widget.market.id;
      final marketRef = markets.doc(id);
      final detailsRef = details.doc(id);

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

      // Keep ownership/status as-is; only update editable fields + updatedAt.
      final batch = db.batch();

      batch.update(marketRef, {
        'name': name,
        'subtitle': subtitle,
        'description': description,
        'type': type,
        'openNow': computedOpenNow,
        'hoursText': hoursText,
        'hours': hoursMap,
        'latLng': {'lat': lat, 'lng': lng},
        'nameKeywords': keywords,
        'updatedAt': now,
      });

      batch.set(detailsRef, {
        'marketId': id,
        'name': name,
        'subtitle': subtitle,
        'description': description,
        'type': type,
        'hoursText': hoursText,
        'hours': hoursMap,
        'location': {'lat': lat, 'lng': lng},
        'updatedAt': now,
      }, SetOptions(merge: true));

      await batch.commit();

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Market updated successfully.')),
      );
    } on FirebaseException catch (e) {
      if (!mounted) return;
      final msg = e.code == 'permission-denied'
          ? 'You are not allowed to edit this market.'
          : (e.message ?? 'Update failed.');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Update failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Market'),
        backgroundColor: _brand,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            onPressed: _saving ? null : _saveEdits,
            icon: const Icon(Icons.save),
          ),
        ],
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

            // Map (same UX as Add page)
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
              onPressed: _saving ? null : _saveEdits,
              icon: _saving
                  ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
                  : const Icon(Icons.save),
              label: Text(_saving ? 'Saving...' : 'Save Changes'),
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
