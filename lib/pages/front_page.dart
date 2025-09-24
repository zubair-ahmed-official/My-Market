// lib/pages/front_page.dart
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'market_details_page.dart';

class FrontPage extends StatefulWidget {
  const FrontPage({super.key});
  @override
  State<FrontPage> createState() => _FrontPageState();
}

class _FrontPageState extends State<FrontPage> {
  final MapController _map = MapController();
  final TextEditingController _searchCtrl = TextEditingController();

  LatLng _center = const LatLng(-33.8688, 151.2093); // default: Sydney
  LatLng? _me;
  bool _following = true;
  StreamSubscription<Position>? _posSub;
  StreamSubscription<ServiceStatus>? _serviceSub;

  // Filters
  String _selectedType = 'All';
  double _selectedDistanceKm = 5.0; // increase if you want broader default results
  final List<String> _types = const ['All', 'Farmers', 'Flea', 'Night', 'Organic'];

  @override
  void initState() {
    super.initState();
    _initLocation();
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _serviceSub?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  // ---------- Location ----------
  Future<void> _initLocation() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      _snack('Please enable Location Services (GPS).');
    }

    LocationPermission perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.deniedForever ||
        (perm != LocationPermission.always && perm != LocationPermission.whileInUse)) {
      _snack('Location permission required to show your position.');
      return;
    }

    final current = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );
    _me = LatLng(current.latitude, current.longitude);
    _center = _me!;
    if (mounted) setState(() {});
    _moveTo(_center, zoom: 15.5);

    _posSub = Geolocator.getPositionStream(
      locationSettings:
      const LocationSettings(accuracy: LocationAccuracy.best, distanceFilter: 5),
    ).listen((pos) {
      _me = LatLng(pos.latitude, pos.longitude);
      if (_following) _moveTo(_me!, zoom: _map.camera.zoom);
      if (mounted) setState(() {});
    });

    _serviceSub = Geolocator.getServiceStatusStream().listen((status) {
      if (status == ServiceStatus.disabled && mounted) {
        _snack('Location Services disabled.');
      }
    });
  }

  void _moveTo(LatLng target, {double? zoom}) {
    _map.move(target, zoom ?? _map.camera.zoom);
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // ---------- Firestore: Markets stream ----------
  Stream<List<_MarketDoc>> _marketsStream() {
    return FirebaseFirestore.instance
        .collection('markets')
        .snapshots()
        .map((snap) => snap.docs
        .map((d) => _MarketDoc.fromDoc(d))
        .whereType<_MarketDoc>()
        .toList());
  }

  // Filter client-side (for small to moderate data sets).
  List<_MarketDoc> _applyFilters(List<_MarketDoc> all) {
    var list = all;

    if (_selectedType != 'All') {
      list = list.where((m) => m.types.contains(_selectedType)).toList();
    }

    if (_me != null && _selectedDistanceKm > 0) {
      final dist = const Distance();
      list = list
          .where((m) {
        final d = dist.as(LengthUnit.Kilometer, _me!, m.latLng);
        return d <= _selectedDistanceKm;
      })
          .toList();
    }

    return list;
  }

  // ---------- Search / Filters popup ----------
  void _openFilterSheet(List<_MarketDoc> allMarkets) {
    final distanceCtrl =
    TextEditingController(text: _selectedDistanceKm.toStringAsFixed(1));
    String tempType = _selectedType;
    final formKey = GlobalKey<FormState>();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) {
        return Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 8,
            bottom: MediaQuery.of(context).viewInsets.bottom + 16,
          ),
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Search Filters',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),

                DropdownButtonFormField<String>(
                  value: tempType,
                  decoration: const InputDecoration(
                      labelText: 'Type', border: OutlineInputBorder()),
                  items:
                  _types.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                  onChanged: (v) => tempType = v ?? 'All',
                ),

                const SizedBox(height: 12),

                TextFormField(
                  controller: distanceCtrl,
                  keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Distance (km)',
                    hintText: 'e.g., 5',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Enter a distance';
                    final x = double.tryParse(v);
                    if (x == null || x <= 0) return 'Enter a valid distance (> 0)';
                    return null;
                  },
                ),

                const SizedBox(height: 16),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.search),
                    label: const Text('Search'),
                    onPressed: () {
                      if (!formKey.currentState!.validate()) return;

                      final parsed = double.parse(distanceCtrl.text.trim());
                      setState(() {
                        _selectedType = tempType;
                        _selectedDistanceKm = parsed;
                      });

                      // Build filtered results and show them immediately.
                      final results = _applyFilters(allMarkets);
                      Navigator.pop(context);
                      _showResultsSheet(results);
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // Show results list in a bottom sheet; tap → details page.
  void _showResultsSheet(List<_MarketDoc> results) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) {
        if (results.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(24.0),
            child: Text('No markets found for the selected filters.'),
          );
        }
        return SafeArea(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: results.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final m = results[i];
              final img = (m.images.isNotEmpty)
                  ? m.images.first
                  : 'https://via.placeholder.com/80';
              return ListTile(
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(img, width: 56, height: 56, fit: BoxFit.cover),
                ),
                title: Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  m.address ?? '${m.lat.toStringAsFixed(4)}, ${m.lng.toStringAsFixed(4)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.pop(context); // close results
                  _openDetails(m);
                },
              );
            },
          ),
        );
      },
    );
  }

  // Details navigation
  void _openDetails(_MarketDoc m) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MarketDetailsPage(
          marketId: m.id,
          name: m.name,
          subtitle: m.subtitle,
          description: m.description ?? '',
          openNow: m.openNow,
          hoursText: m.hoursText ?? '',
          rating: m.rating,
          location: m.latLng,
          images: m.images,
        ),
      ),
    );
  }

  // Also open the filter sheet when the search field is submitted
  Future<void> _onSearchSubmit(String _) async {
    final all = await FirebaseFirestore.instance.collection('markets').get();
    final markets = all.docs
        .map((d) => _MarketDoc.fromDoc(d))
        .whereType<_MarketDoc>()
        .toList();
    _openFilterSheet(markets);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: StreamBuilder<List<_MarketDoc>>(
        stream: _marketsStream(),
        builder: (context, snapshot) {
          final all = snapshot.data ?? const <_MarketDoc>[];
          final filtered = _applyFilters(all);

          // Map markers (user + markets)
          final markers = <Marker>[
            if (_me != null)
              Marker(
                point: _me!,
                width: 36,
                height: 36,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.blue.withOpacity(0.9),
                    shape: BoxShape.circle,
                    boxShadow: const [
                      BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2)),
                    ],
                  ),
                  child: const Center(
                    child: Icon(Icons.person_pin_circle, color: Colors.white, size: 20),
                  ),
                ),
              ),
            ...filtered.map((m) => Marker(
              point: m.latLng,
              width: 44,
              height: 44,
              child: _marketPin(m),
            )),
          ];

          return Stack(
            children: [
              // Map
              FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: _center,
                  initialZoom: 13,
                  onMapEvent: (evt) {
                    if (evt is MapEventMoveEnd || evt is MapEventFlingAnimationEnd) {
                      if (_following) setState(() => _following = false);
                    }
                  },
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.example.my_market_mobile_app_project',
                  ),
                  MarkerLayer(markers: markers),
                ],
              ),

              // Top search bar
              Positioned(
                left: 16,
                right: 16,
                top: 16 + MediaQuery.of(context).padding.top,
                child: Material(
                  elevation: 6,
                  borderRadius: BorderRadius.circular(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          textInputAction: TextInputAction.search,
                          onSubmitted: _onSearchSubmit,
                          decoration: const InputDecoration(
                            hintText: 'Search Markets',
                            border: InputBorder.none,
                            contentPadding:
                            EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            prefixIcon: Icon(Icons.search),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Filters',
                        onPressed: () => _openFilterSheet(all),
                        icon: const Icon(Icons.tune),
                      ),
                    ],
                  ),
                ),
              ),

              // Floating controls
              Positioned(
                right: 16,
                bottom: 24,
                child: Column(
                  children: [
                    FloatingActionButton(
                      heroTag: 'recenter',
                      onPressed: () async {
                        try {
                          final pos = await Geolocator.getCurrentPosition(
                            locationSettings: const LocationSettings(
                              accuracy: LocationAccuracy.medium,
                            ),
                          );
                          final me = LatLng(pos.latitude, pos.longitude);
                          setState(() {
                            _me = me;
                            _following = true;
                          });
                          _moveTo(me, zoom: 16);
                        } catch (_) {
                          _snack('Unable to get current location.');
                        }
                      },
                      child: const Icon(Icons.my_location),
                    ),
                    const SizedBox(height: 12),
                    FloatingActionButton.small(
                      heroTag: 'follow_toggle',
                      onPressed: () => setState(() => _following = !_following),
                      child: Icon(_following ? Icons.explore : Icons.explore_off),
                    ),
                  ],
                ),
              ),

              if (snapshot.connectionState == ConnectionState.waiting)
                const Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: EdgeInsets.only(bottom: 90),
                    child: CircularProgressIndicator(),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  // Pin widget with tap → details
  Widget _marketPin(_MarketDoc m) {
    return GestureDetector(
      onTap: () => _openDetails(m),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.7),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(m.name,
                style: const TextStyle(color: Colors.white, fontSize: 12)),
          ),
          const SizedBox(height: 4),
          const Icon(Icons.location_on, size: 32, color: Colors.red),
        ],
      ),
    );
  }
}

// ---------- Model ----------
class _MarketDoc {
  final String id;
  final String name;
  final String subtitle;
  final String? description;
  final bool openNow;
  final String? hoursText;
  final double rating;
  final double lat;
  final double lng;
  final List<String> images;
  final List<String> types;
  final String? address;

  _MarketDoc({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.openNow,
    required this.rating,
    required this.lat,
    required this.lng,
    required this.images,
    required this.types,
    this.description,
    this.hoursText,
    this.address,
  });

  LatLng get latLng => LatLng(lat, lng);

  /// Accepts any of:
  /// - { latLng: {lat, lng}, ... }  (your AddMarketPage format)
  /// - { lat: x, lng: y, ... }      (legacy format)
  /// - { latLng: GeoPoint, ... }    (if you ever switch to GeoPoint)
  static _MarketDoc? fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final data = d.data();
    if (data == null) return null;

    try {
      // --- coordinates ---
      double? lat;
      double? lng;

      final ll = data['latLng'];
      if (ll is Map) {
        final m = Map<String, dynamic>.from(ll);
        lat = (m['lat'] as num?)?.toDouble();
        lng = (m['lng'] as num?)?.toDouble();
      } else if (ll is GeoPoint) {
        lat = ll.latitude;
        lng = ll.longitude;
      } else {
        // legacy flat fields
        lat = (data['lat'] as num?)?.toDouble();
        lng = (data['lng'] as num?)?.toDouble();
      }

      if (lat == null || lng == null) return null;

      // --- images ---
      final imgsRaw = (data['images'] ?? data['imgs'] ?? data['gallery'] ?? []) as List?;
      final images = imgsRaw?.map((e) => e.toString()).toList() ?? const <String>[];

      // --- types (support single 'type' string or 'types' list) ---
      final List<String> types;
      if (data['types'] is List) {
        types = (data['types'] as List).map((e) => e.toString()).toList();
      } else if (data['type'] is String && (data['type'] as String).isNotEmpty) {
        types = [(data['type'] as String)];
      } else {
        types = const <String>[];
      }

      // --- rating safe cast ---
      final rating = (data['rating'] is int)
          ? (data['rating'] as int).toDouble()
          : (data['rating'] as num?)?.toDouble() ?? 0.0;

      return _MarketDoc(
        id: d.id,
        name: (data['name'] ?? '') as String,
        subtitle: (data['subtitle'] ?? '') as String,
        description: data['description'] as String?,
        openNow: (data['openNow'] ?? false) as bool,
        hoursText: data['hoursText'] as String?,
        rating: rating,
        lat: lat,
        lng: lng,
        images: images,
        types: types,
        address: data['address'] as String?,
      );
    } catch (_) {
      return null; // skip malformed docs safely
    }
  }
}
