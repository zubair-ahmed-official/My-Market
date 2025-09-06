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

  LatLng _center = const LatLng(-33.8688, 151.2093); // default: Sydney
  LatLng? _me;
  bool _following = true;
  StreamSubscription<Position>? _posSub;
  StreamSubscription<ServiceStatus>? _serviceSub;

  // --- Simple filter state (to wire into Firestore later) ---
  String _selectedType = 'All';
  double _selectedDistanceKm = 5.0;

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

  // Opens the bottom-sheet "Search" popup
  void _openSearchSheet() {
    final distanceCtrl = TextEditingController(text: _selectedDistanceKm.toStringAsFixed(1));
    String tempType = _selectedType;
    final formKey = GlobalKey<FormState>();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) {
        return Padding(
          padding: EdgeInsets.only(
            left: 16, right: 16, top: 8,
            bottom: MediaQuery.of(context).viewInsets.bottom + 16,
          ),
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Search Filters', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),

                // Type dropdown
                DropdownButtonFormField<String>(
                  value: tempType,
                  decoration: const InputDecoration(
                    labelText: 'Type',
                    border: OutlineInputBorder(),
                  ),
                  items: _types
                      .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                      .toList(),
                  onChanged: (v) => tempType = v ?? 'All',
                ),

                const SizedBox(height: 12),

                // Distance input
                TextFormField(
                  controller: distanceCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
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

                // Search button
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

                      Navigator.pop(context); // close sheet

                      // TODO: hook this to Firestore queries/geospatial filtering
                      _snack('Searching: type=$_selectedType, distance=${_selectedDistanceKm.toStringAsFixed(1)} km');
                    },
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }

  // Also open the sheet when user submits from the search field
  Future<void> _onSearchSubmit(String _) async => _openSearchSheet();

  @override
  Widget build(BuildContext context) {
    final markers = <Marker>[
      if (_meMarker != null) _meMarker!,
      ..._marketMarkers,
    ];

    return Scaffold(

      body: Stack(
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

          // TOP SEARCH BAR (overlay)
          Positioned(
            left: 16,
            right: 16,
            top: 16 + MediaQuery.of(context).padding.top, // below status bar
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
                        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        prefixIcon: Icon(Icons.search),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Filters',
                    onPressed: _openSearchSheet,
                    icon: const Icon(Icons.tune),
                  ),
                ],
              ),
            ),
          ),

          // Right-side controls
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
                        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium),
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
    );
  }
}
