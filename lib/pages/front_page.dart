import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

class FrontPage extends StatefulWidget {
  const FrontPage({super.key});

  @override
  State<FrontPage> createState() => _FrontPageState();
}

class _FrontPageState extends State<FrontPage> {
  final MapController _map = MapController();
  final TextEditingController _searchCtrl = TextEditingController();

  LatLng _center = const LatLng(-33.8688, 151.2093); // Sydney default
  LatLng? _me;                       // live user position
  bool _following = true;            // follow like Uber
  StreamSubscription<Position>? _posSub;
  StreamSubscription<ServiceStatus>? _serviceSub;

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
    setState(() {});
    _moveTo(_center, zoom: 15.5);

    _posSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: 5,
      ),
    ).listen((pos) {
      _me = LatLng(pos.latitude, pos.longitude);
      if (_following) {
        _moveTo(_me!, zoom: _map.camera.zoom);
      }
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

  // Placeholder market pins near the user
  List<Marker> get _marketMarkers {
    final base = _me ?? _center;
    return [
      Marker(
        point: LatLng(base.latitude + 0.0015, base.longitude + 0.001),
        width: 44, height: 44, child: _pin('Market A'),
      ),
      Marker(
        point: LatLng(base.latitude - 0.001, base.longitude - 0.0015),
        width: 44, height: 44, child: _pin('Market B'),
      ),
    ];
  }

  Marker? get _meMarker => _me == null
      ? null
      : Marker(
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
  );

  Widget _pin(String label) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.7),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 12)),
        ),
        const SizedBox(height: 4),
        const Icon(Icons.location_on, size: 32, color: Colors.red),
      ],
    );
  }

  // Called when the user submits a search
  Future<void> _onSearch(String query) async {
    if (query.trim().isEmpty) {
      _snack('Type a market, product, or suburb to search');
      return;
    }
    // TODO: hook this to Firestore or geocoding
    // For now, just acknowledge and keep keyboard behavior nice
    FocusScope.of(context).unfocus();
    _snack('Searching for: "$query"');
  }

  // Optional bottom-sheet filters (placeholder for now)
  void _openFilters() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Text('Filters (coming soon)',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            SizedBox(height: 12),
            Text('Type • Distance • Open now • Products'),
            SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final markers = <Marker>[
      if (_meMarker != null) _meMarker!,
      ..._marketMarkers,
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('My Market – Nearby')),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: 13,
              onMapEvent: (evt) {
                // If user pans/zooms manually, stop following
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

          // Right-side map controls
          Positioned(
            right: 16,
            bottom: 92, // leave space for the bottom search bar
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
        ],
      ),

      // Bottom search bar
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Material(
            elevation: 6,
            borderRadius: BorderRadius.circular(16),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    textInputAction: TextInputAction.search,
                    onSubmitted: _onSearch,
                    decoration: const InputDecoration(
                      hintText: 'Search markets, vendors, products',
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Filters',
                  onPressed: _openFilters,
                  icon: const Icon(Icons.tune),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
