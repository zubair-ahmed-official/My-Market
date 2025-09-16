// lib/pages/market_details_page.dart
import 'dart:io' show Platform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

class MarketDetailsPage extends StatefulWidget {
  final String marketId;        // Firestore doc id
  final String name;
  final String subtitle;
  final String description;
  final bool openNow;
  final String hoursText;
  final double rating;          // 0..5
  final LatLng location;        // should be LatLng(latitude, longitude)
  final List<String> images;

  const MarketDetailsPage({
    super.key,
    required this.marketId,
    required this.name,
    required this.subtitle,
    required this.description,
    required this.openNow,
    required this.hoursText,
    required this.rating,
    required this.location,
    required this.images,
  });

  @override
  State<MarketDetailsPage> createState() => _MarketDetailsPageState();
}

class _MarketDetailsPageState extends State<MarketDetailsPage> {
  final Color _brand = const Color(0xFF8BC34A);
  final PageController _pageCtrl = PageController();
  final MapController _miniMap = MapController(); // dedicated controller
  int _page = 0;

  /// Normalize/sanitize a LatLng coming from Firestore.
  /// - If lat is outside [-90, 90] but lon is valid → coords were likely swapped → fix.
  /// - If any component is NaN/null → fall back to (0,0) to avoid crashes.
  LatLng get _loc {
    final raw = widget.location;
    final lat = raw.latitude;
    final lng = raw.longitude;

    if (lat.isNaN || lng.isNaN) return const LatLng(0, 0);

    // Detect & fix swapped coords (common cause of "middle of ocean")
    if (lat.abs() > 90 && lng.abs() <= 180) {
      return LatLng(lng, lat);
    }
    return raw;
  }

  @override
  void initState() {
    super.initState();
    // Center the mini-map after layout so size is known.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _miniMap.move(_loc, 14.5);
    });
  }

  @override
  void didUpdateWidget(covariant MarketDetailsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.location != widget.location) {
      _miniMap.move(_loc, 14.5);
    }
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  // --- Firestore refs/helpers ---
  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  DocumentReference<Map<String, dynamic>>? get _savedDocRef {
    final uid = _uid;
    if (uid == null) return null;
    return FirebaseFirestore.instance
        .collection('users').doc(uid)
        .collection('saved').doc(widget.marketId);
  }

  Stream<bool> _savedStream() {
    final ref = _savedDocRef;
    if (ref == null) return Stream<bool>.value(false);
    return ref.snapshots().map((snap) => snap.exists);
  }

  Future<void> _toggleSaved(bool save) async {
    final ref = _savedDocRef;
    if (ref == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please log in to save markets.')),
      );
      return;
    }
    try {
      if (save) {
        await ref.set({
          'saved': true,
          'savedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } else {
        await ref.delete();
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not update saved state: $e')));
    }
  }

  Future<void> _openDirections() async {
    // Always use the normalized location for external intents
    final loc = _loc;
    final lat = loc.latitude.toStringAsFixed(6);
    final lng = loc.longitude.toStringAsFixed(6);
    final name = Uri.encodeComponent(widget.name);

    // --- ANDROID first choices ---
    if (Platform.isAndroid) {
      // 1) geo: scheme is the most reliable
      final geo = Uri.parse('geo:0,0?q=$lat,$lng($name)');
      if (await canLaunchUrl(geo) &&
          await launchUrl(geo, mode: LaunchMode.externalApplication)) return;

      // 2) google.navigation: scheme
      final nav = Uri.parse('google.navigation:q=$lat,$lng');
      if (await canLaunchUrl(nav) &&
          await launchUrl(nav, mode: LaunchMode.externalApplication)) return;
    }

    // --- iOS Google Maps app (if installed) ---
    final gmapsApp =
    Uri.parse('comgooglemaps://?daddr=$lat,$lng&directionsmode=driving');
    if (await canLaunchUrl(gmapsApp) &&
        await launchUrl(gmapsApp, mode: LaunchMode.externalApplication)) return;

    // --- Web fallback (all platforms) ---
    final web = Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': '$lat,$lng',
      'travelmode': 'driving',
    });
    final ok = await launchUrl(web, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open Maps.')),
      );
    }
  }

  void _share() {
    // TODO: use share_plus
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Share tapped')));
  }

  void _writeReview() {
    // TODO: navigate to review page
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Write a Review')));
  }

  @override
  Widget build(BuildContext context) {
    final loc = _loc; // normalized location used throughout

    return Scaffold(
      backgroundColor: Colors.white,

      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 2,
        title: Row(
          children: [
            Text('My', style: TextStyle(color: _brand, fontWeight: FontWeight.w800, fontSize: 24)),
            Text('Market', style: TextStyle(color: _brand, fontWeight: FontWeight.w800, fontSize: 24)),
          ],
        ),
        actions: [
          StreamBuilder<bool>(
            stream: _savedStream(),
            builder: (context, snap) {
              final saved = snap.data ?? false;
              return IconButton(
                tooltip: saved ? 'Saved' : 'Save',
                onPressed: () => _toggleSaved(!saved),
                icon: Icon(saved ? Icons.bookmark : Icons.bookmark_border, color: _brand),
              );
            },
          ),
          const SizedBox(width: 8),
        ],
      ),

      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          // --- Image carousel ---
          if (widget.images.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: PageView.builder(
                  controller: _pageCtrl,
                  onPageChanged: (i) => setState(() => _page = i),
                  itemCount: widget.images.length,
                  itemBuilder: (_, i) => Image.network(widget.images[i], fit: BoxFit.cover),
                ),
              ),
            )
          else
            Container(
              height: 180,
              decoration: BoxDecoration(
                color: Colors.grey.shade200,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Center(child: Icon(Icons.store, size: 48, color: Colors.black38)),
            ),
          const SizedBox(height: 8),
          if (widget.images.isNotEmpty)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                widget.images.length,
                    (i) => Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: i == _page ? _brand : _brand.withValues(alpha: .35),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 12),

          // --- Title + subtitle + Open Now ---
          Center(
            child: Column(
              children: [
                Text(
                  widget.name,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: _brand),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.subtitle,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.black87),
                ),
                const SizedBox(height: 8),
                if (widget.openNow)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                    decoration: BoxDecoration(
                      border: Border.all(color: _brand),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text('Open Now', style: TextStyle(color: _brand, fontWeight: FontWeight.w700)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // --- Description ---
          if (widget.description.isNotEmpty) ...[
            Text(
              widget.description,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, height: 1.4),
            ),
            const SizedBox(height: 14),
          ],
          const Divider(),

          // --- Hours + rating ---
          Row(
            children: [
              const Text('Opening Hours', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const Spacer(),
              Text(widget.hoursText,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: _brand)),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: List.generate(
              5,
                  (i) => Icon(
                i < widget.rating.round() ? Icons.star : Icons.star_border,
                size: 18,
                color: const Color(0xFFFFC107),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // --- Mini Map ---
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 180,
              child: FlutterMap(
                key: ValueKey(widget.marketId),      // force fresh subtree per market
                mapController: _miniMap,             // dedicated controller
                options: MapOptions(
                  initialCenter: loc,
                  initialZoom: 14.5,
                  interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.example.my_market_mobile_app_project',
                  ),
                  MarkerLayer(markers: [
                    Marker(
                      point: loc,
                      width: 40,
                      height: 40,
                      child: const Icon(Icons.location_on, color: Colors.red, size: 36),
                    ),
                  ]),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // --- Actions grid (2 x 2) ---
          StreamBuilder<bool>(
            stream: _savedStream(),
            builder: (context, snap) {
              final saved = snap.data ?? false;
              return GridView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 3.8,
                ),
                children: [
                  _actionButton(icon: Icons.near_me, label: 'Directions', onTap: _openDirections),
                  _actionButton(
                    icon: saved ? Icons.bookmark : Icons.bookmark_border,
                    label: 'Saved Places',
                    onTap: () => _toggleSaved(!saved),
                    active: saved,
                  ),
                  _actionButton(icon: Icons.share, label: 'Share', onTap: _share),
                  _actionButton(icon: Icons.rate_review, label: 'Write a Review', onTap: _writeReview),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _actionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool active = false,
  }) {
    return OutlinedButton.icon(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        side: BorderSide(color: _brand),
        foregroundColor: Colors.black87,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        backgroundColor: active ? _brand.withValues(alpha: .10) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      icon: Icon(icon, color: _brand),
      label: Text(label, overflow: TextOverflow.ellipsis),
    );
  }
}
