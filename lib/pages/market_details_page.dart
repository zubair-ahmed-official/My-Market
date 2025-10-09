// lib/pages/market_details_page.dart
import 'dart:io' show Platform;

import 'package:share_plus/share_plus.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';          // Clipboard (share fallback)
import 'package:flutter/rendering.dart';         // RenderBox (iPad anchor)
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

class MarketDetailsPage extends StatefulWidget {
  final String marketId;        // Firestore doc id
  final String name;
  final String subtitle;
  final String description;
  final bool openNow;           // fallback hint
  final String hoursText;       // fallback hint
  final double rating;          // initial hint; live avg computed from reviews
  final LatLng location;        // LatLng(latitude, longitude)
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
  final MapController _miniMap = MapController();
  int _page = 0;

  // Live market doc stream (to get address + hours)
  Stream<DocumentSnapshot<Map<String, dynamic>>> get _marketStream =>
      FirebaseFirestore.instance.collection('markets').doc(widget.marketId).snapshots();

  LatLng get _loc {
    final raw = widget.location;
    final lat = raw.latitude;
    final lng = raw.longitude;
    if (lat.isNaN || lng.isNaN) return const LatLng(0, 0);
    if (lat.abs() > 90 && lng.abs() <= 180) return LatLng(lng, lat); // swapped
    return raw;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _miniMap.move(_loc, 14.5));
  }

  @override
  void didUpdateWidget(covariant MarketDetailsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.location != widget.location) _miniMap.move(_loc, 14.5);
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  // --- Firestore helpers ---
  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  CollectionReference<Map<String, dynamic>> get _reviewsCol =>
      FirebaseFirestore.instance
          .collection('markets')
          .doc(widget.marketId)
          .collection('reviews');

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
          'marketId': widget.marketId,
          'name': widget.name,
          'subtitle': widget.subtitle,
          'thumb': widget.images.isNotEmpty ? widget.images.first : null,
          'hoursText': widget.hoursText,
        }, SetOptions(merge: true));

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Saved to your places.')),
          );
        }
      } else {
        await ref.delete();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Removed from saved places.')),
          );
        }
      }
    } on FirebaseException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update saved state: ${e.message ?? e.code}')),
      );
    }
  }

  Future<void> _openDirections() async {
    final loc = _loc;
    final lat = loc.latitude.toStringAsFixed(6);
    final lng = loc.longitude.toStringAsFixed(6);
    final name = Uri.encodeComponent(widget.name);

    if (Platform.isAndroid) {
      final geo = Uri.parse('geo:0,0?q=$lat,$lng($name)');
      if (await canLaunchUrl(geo) && await launchUrl(geo, mode: LaunchMode.externalApplication)) return;
      final nav = Uri.parse('google.navigation?q=$lat,$lng');
      if (await canLaunchUrl(nav) && await launchUrl(nav, mode: LaunchMode.externalApplication)) return;
    }
    final gmapsApp = Uri.parse('comgooglemaps://?daddr=$lat,$lng&directionsmode=driving');
    if (await canLaunchUrl(gmapsApp) && await launchUrl(gmapsApp, mode: LaunchMode.externalApplication)) return;

    final web = Uri.https('www.google.com', '/maps/dir/', {'api': '1', 'destination': '$lat,$lng', 'travelmode': 'driving'});
    final ok = await launchUrl(web, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open Maps.')));
    }
  }

  Future<void> _share() async {
    final loc = _loc;
    final mapsUrl = Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': '${loc.latitude},${loc.longitude}'}).toString();
    final text = [
      'Check out ${widget.name}',
      if (widget.subtitle.isNotEmpty) widget.subtitle,
      if (widget.hoursText.isNotEmpty) 'Hours: ${widget.hoursText}',
      'Location: ${loc.latitude.toStringAsFixed(6)}, ${loc.longitude.toStringAsFixed(6)}',
      mapsUrl,
    ].join('\n');

    try {
      if (!kIsWeb && Platform.isIOS) {
        final box = context.findRenderObject() as RenderBox?;
        final origin = box != null ? (box.localToGlobal(Offset.zero) & box.size) : const Rect.fromLTWH(0, 0, 0, 0);
        await Share.share(text, subject: 'MyMarket: ${widget.name}', sharePositionOrigin: origin);
      } else {
        await Share.share(text, subject: 'MyMarket: ${widget.name}');
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: text));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No share targets found. Link copied to clipboard.')),
      );
    }
  }

  Future<void> _writeReview() async {
    final uid = _uid;
    if (uid == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please log in to write a review.')),
      );
      return;
    }

    final result = await showModalBottomSheet<_ReviewResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ReviewSheet(brand: _brand, marketName: widget.name),
    );
    if (result == null) return;

    try {
      await _reviewsCol.doc(uid).set({
        'uid': uid,
        'displayName': FirebaseAuth.instance.currentUser?.displayName ?? '',
        'rating': result.stars,
        'comment': result.comment,
        'updatedAt': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Thanks for your feedback!')),
      );
    } on FirebaseException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to submit review: ${e.message ?? e.code}')),
      );
    }
  }

  // Persist average rating to the market doc so HomePage can filter by it
  double? _lastWrittenAvg;
  Future<void> _updateMarketRating(double avg) async {
    if (_lastWrittenAvg != null && (avg - _lastWrittenAvg!).abs() < 0.05) return;
    _lastWrittenAvg = avg;
    try {
      await FirebaseFirestore.instance.collection('markets').doc(widget.marketId).set(
        {'rating': double.parse(avg.toStringAsFixed(2))},
        SetOptions(merge: true),
      );
    } catch (_) {}
  }

  // ---------- Hours helpers (compute Open/Closed from stored map) ----------
  // Map schema:
  // - daily:  {'schema':'daily','daily':bool,'open':'HH:mm','close':'HH:mm'}
  // - weekly: {'schema':'weekly','days':[1..7],'open':'HH:mm','close':'HH:mm'}
  bool _computeOpenNow(Map<String, dynamic> hours) {
    String? openStr, closeStr;
    final nowTod = TimeOfDay.now();
    final n = nowTod.hour * 60 + nowTod.minute;

    if (hours['schema'] == 'weekly') {
      final days = (hours['days'] as List?)?.whereType<int>().toList() ?? <int>[];
      openStr = hours['open'] as String?;
      closeStr = hours['close'] as String?;
      if (openStr == null || closeStr == null) return false;

      final o = _parseHhmm(openStr);
      final c = _parseHhmm(closeStr);
      if (o == null || c == null) return false;

      final today = DateTime.now().weekday; // 1..7
      final yesterday = today == 1 ? 7 : (today - 1);

      if (c > o) {
        // same-day window
        return days.contains(today) && n >= o && n < c;
      } else {
        // overnight window (e.g., 21:00 → 05:00)
        final openFromYesterday = days.contains(yesterday) && n < c; // past midnight
        final openTonight = days.contains(today) && n >= o;          // after evening open
        return openFromYesterday || openTonight;
      }
    } else {
      final daily = (hours['daily'] as bool?) ?? false;
      openStr = hours['open'] as String?;
      closeStr = hours['close'] as String?;
      if (!daily || openStr == null || closeStr == null) return false;

      final o = _parseHhmm(openStr);
      final c = _parseHhmm(closeStr);
      if (o == null || c == null) return false;

      if (c > o) {
        return n >= o && n < c;
      } else {
        // overnight daily (open every day across midnight)
        return n >= o || n < c;
      }
    }
  }

  int? _parseHhmm(String s) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(s.trim());
    if (m == null) return null;
    final h = int.tryParse(m.group(1)!);
    final mm = int.tryParse(m.group(2)!);
    if (h == null || mm == null) return null;
    return h * 60 + mm;
  }

  @override
  Widget build(BuildContext context) {
    final loc = _loc;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white, elevation: 0, scrolledUnderElevation: 2,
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

      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _marketStream,
        builder: (context, marketSnap) {
          final marketData = marketSnap.data?.data();
          final address = (marketData?['address'] as String?)?.trim() ?? '';
          final hoursText = (marketData?['hoursText'] as String?)?.trim() ?? widget.hoursText;
          final hoursMap = marketData?['hours'] as Map<String, dynamic>?;
          final isOpen = hoursMap != null ? _computeOpenNow(hoursMap) : widget.openNow;

          return ListView(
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
                  decoration: BoxDecoration(color: Colors.grey.shade200, borderRadius: BorderRadius.circular(14)),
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
                      width: 8, height: 8,
                      decoration: BoxDecoration(color: i == _page ? _brand : _brand.withOpacity(.35), shape: BoxShape.circle),
                    ),
                  ),
                ),
              const SizedBox(height: 12),

              // --- Title + subtitle + Open/Closed Now ---
              Center(
                child: Column(
                  children: [
                    Text(widget.name, textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: _brand)),
                    const SizedBox(height: 4),
                    Text(widget.subtitle,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.black87)),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                      decoration: BoxDecoration(
                        border: Border.all(color: isOpen ? _brand : Colors.red),
                        borderRadius: BorderRadius.circular(10),
                        color: isOpen ? _brand.withOpacity(.08) : Colors.red.withOpacity(.08),
                      ),
                      child: Text(
                        isOpen ? 'Open Now' : 'Closed Now',
                        style: TextStyle(
                          color: isOpen ? _brand : Colors.red,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // --- Address (actual) ---
              if (address.isNotEmpty) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.place, color: _brand),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(address, style: const TextStyle(fontSize: 15, height: 1.35)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],

              if (widget.description.isNotEmpty) ...[
                Text(widget.description, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, height: 1.4)),
                const SizedBox(height: 14),
              ],
              const Divider(),

              // --- Hours + dynamic average rating ---
              Row(
                children: [
                  const Text('Opening Hours', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const Spacer(),
                  Text(hoursText, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: _brand)),
                ],
              ),
              const SizedBox(height: 6),
              _AverageRatingBar(
                reviewsStream: _reviewsCol.snapshots(),
                onAverage: _updateMarketRating,
              ),
              const SizedBox(height: 10),

              // --- Mini Map ---
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: 180,
                  child: FlutterMap(
                    key: ValueKey(widget.marketId),
                    mapController: _miniMap,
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
                          point: loc, width: 40, height: 40,
                          child: const Icon(Icons.location_on, color: Colors.red, size: 36),
                        ),
                      ]),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // --- Actions ---
              StreamBuilder<bool>(
                stream: _savedStream(),
                builder: (context, snap) {
                  final saved = snap.data ?? false;
                  return GridView(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 3.8,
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

              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 8),

              // --- Reviews list at the bottom ---
              Text('Reviews', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _brand)),
              const SizedBox(height: 8),
              _ReviewsList(reviewsStream: _reviewsCol.orderBy('updatedAt', descending: true).snapshots()),
            ],
          );
        },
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
        backgroundColor: active ? _brand.withOpacity(.10) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      icon: Icon(icon, color: _brand),
      label: Text(label, overflow: TextOverflow.ellipsis),
    );
  }
}

/// Result from review sheet
class _ReviewResult {
  final int stars;
  final String comment;
  _ReviewResult(this.stars, this.comment);
}

/// Bottom sheet UI for rating + optional text comment
class _ReviewSheet extends StatefulWidget {
  final Color brand;
  final String marketName;
  const _ReviewSheet({required this.brand, required this.marketName});

  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  int _stars = 0;
  final _ctrl = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.of(context).viewInsets;
    return Padding(
      padding: EdgeInsets.only(bottom: insets.bottom),
      child: SafeArea(
        top: false,
        child: Material(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(2))),
                const SizedBox(height: 12),
                Text('Rate ${widget.marketName}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(5, (i) {
                    final idx = i + 1;
                    final filled = idx <= _stars;
                    return IconButton(
                      icon: Icon(filled ? Icons.star : Icons.star_border, color: const Color(0xFFFFC107), size: 30),
                      onPressed: () => setState(() => _stars = idx),
                    );
                  }),
                ),
                TextField(
                  controller: _ctrl,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Write a short review (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: OutlinedButton(onPressed: _submitting ? null : () => Navigator.pop(context), child: const Text('Cancel'))),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: (_submitting || _stars == 0)
                            ? null
                            : () {
                          setState(() => _submitting = true);
                          Navigator.pop(context, _ReviewResult(_stars, _ctrl.text.trim()));
                        },
                        icon: _submitting
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.send),
                        label: Text(_submitting ? 'Submitting...' : 'Submit'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Star bar that computes live average from reviews stream
/// and (optionally) notifies parent via `onAverage`.
class _AverageRatingBar extends StatefulWidget {
  final Stream<QuerySnapshot<Map<String, dynamic>>> reviewsStream;
  final void Function(double avg)? onAverage;

  const _AverageRatingBar({
    required this.reviewsStream,
    this.onAverage,
  });

  @override
  State<_AverageRatingBar> createState() => _AverageRatingBarState();
}

class _AverageRatingBarState extends State<_AverageRatingBar> {
  double? _lastSent;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: widget.reviewsStream,
      builder: (context, snap) {
        if (!snap.hasData) {
          return Row(children: const [Icon(Icons.star_border, size: 18, color: Color(0xFFFFC107))]);
        }
        final docs = snap.data!.docs;
        if (docs.isEmpty) {
          if (_lastSent != 0.0 && widget.onAverage != null) {
            _lastSent = 0.0;
            WidgetsBinding.instance.addPostFrameCallback((_) => widget.onAverage!(0.0));
          }
          return const Text('No ratings yet', style: TextStyle(fontSize: 14, color: Colors.black54));
        }
        num sum = 0;
        for (final d in docs) {
          final r = d.data()['rating'];
          if (r is num) sum += r;
        }
        final avg = (sum / docs.length).clamp(0, 5).toDouble();

        if (widget.onAverage != null && (_lastSent == null || (avg - _lastSent!).abs() >= 0.05)) {
          _lastSent = avg;
          WidgetsBinding.instance.addPostFrameCallback((_) => widget.onAverage!(avg));
        }

        final rounded = avg;

        return Row(
          children: [
            ...List.generate(5, (i) {
              final filled = i + 1 <= rounded.round();
              return Icon(filled ? Icons.star : Icons.star_border, size: 18, color: const Color(0xFFFFC107));
            }),
            const SizedBox(width: 6),
            Text('${avg.toStringAsFixed(1)} (${docs.length})', style: const TextStyle(fontSize: 14)),
          ],
        );
      },
    );
  }
}

/// Reviews list (bottom of page)
class _ReviewsList extends StatelessWidget {
  final Stream<QuerySnapshot<Map<String, dynamic>>> reviewsStream;
  const _ReviewsList({required this.reviewsStream});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: reviewsStream,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        if (snap.hasError) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text('Error loading reviews: ${snap.error}', style: const TextStyle(color: Colors.red)),
          );
        }
        final docs = snap.data?.docs ?? [];
        if (docs.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Be the first to review!', style: TextStyle(color: Colors.black54)),
          );
        }
        return Column(
          children: [
            for (final d in docs) _ReviewTile(data: d.data()),
          ],
        );
      },
    );
  }
}

class _ReviewTile extends StatelessWidget {
  final Map<String, dynamic> data;
  const _ReviewTile({required this.data});

  @override
  Widget build(BuildContext context) {
    final name = (data['displayName'] as String?)?.trim();
    final rating = (data['rating'] as num?) ?? 0;
    final comment = (data['comment'] as String?) ?? '';
    final ts = data['updatedAt'];
    String when = '';
    if (ts is Timestamp) {
      final dt = ts.toDate().toLocal();
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      when = '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} $hh:$mm';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(child: Text((name?.isNotEmpty == true ? name![0] : '?').toUpperCase())),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Text(name?.isNotEmpty == true ? name! : 'Anonymous',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(width: 8),
                  Text(when, style: const TextStyle(fontSize: 12, color: Colors.black54)),
                ]),
                const SizedBox(height: 4),
                Row(
                  children: List.generate(
                    5,
                        (i) => Icon(i < rating.round() ? Icons.star : Icons.star_border,
                        size: 16, color: const Color(0xFFFFC107)),
                  ),
                ),
                if (comment.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(comment),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
