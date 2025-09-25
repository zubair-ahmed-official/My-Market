// lib/data/market_repository.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:latlong2/latlong.dart';

import 'market.dart';

class MarketRepository {
  final _db = FirebaseFirestore.instance;
  final Distance _distance = const Distance();

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('markets');

  // ---------------------------------------------------------------------------
  // Search by name/keywords. Always return only APPROVED markets.
  // When filter is empty, show latest approved markets.
  // NOTE: The arrayContains + equality query may require a composite index.
  // ---------------------------------------------------------------------------
  Stream<List<Market>> streamSearch(String filter, {int limit = 100}) {
    final f = filter.trim().toLowerCase();

    if (f.isEmpty) {
      return _col
          .where('status', isEqualTo: 'approved')
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .snapshots()
          .map((s) => s.docs.map((d) => Market.fromDoc(d)).toList());
    }

    return _col
        .where('status', isEqualTo: 'approved')
        .where('nameKeywords', arrayContains: f)
        .limit(limit)
        .snapshots()
        .map((s) => s.docs.map((d) => Market.fromDoc(d)).toList());
  }

  // ---------------------------------------------------------------------------
  // Featured (approved only)
  // ---------------------------------------------------------------------------
  Stream<List<Market>> streamFeatured({int limit = 12}) {
    return _col
        .where('status', isEqualTo: 'approved')
        .where('featured', isEqualTo: true)
        .limit(limit)
        .snapshots()
        .map((s) => s.docs.map(Market.fromDoc).toList());
  }

  // ---------------------------------------------------------------------------
  // All (approved only), ordered by name
  // ---------------------------------------------------------------------------
  Stream<List<Market>> streamApprovedAll({int limit = 200}) {
    return _col
        .where('status', isEqualTo: 'approved')        // <-- important
        .orderBy('createdAt', descending: true)        // nice ordering
        .limit(limit)
        .snapshots()
        .map((s) => s.docs.map(Market.fromDoc).toList());
  }

  // ---------------------------------------------------------------------------
  // Fetch markets by document IDs.
  // NOTE: This does not filter by status intentionally, since you may want to
  //       fetch a set of IDs (e.g., a user's saved list). If you only want
  //       approved ones, filter after mapping.
  // ---------------------------------------------------------------------------
  Future<List<Market>> fetchByIds(List<String> ids) async {
    if (ids.isEmpty) return [];
    final List<Market> out = [];
    for (var i = 0; i < ids.length; i += 10) {
      final chunk = ids.sublist(i, i + 10 > ids.length ? ids.length : i + 10);
      final snap = await _col
          .where(FieldPath.documentId, whereIn: chunk)
          .get();
      out.addAll(snap.docs.map(Market.fromDoc));
    }
    return out;
  }

  // ---------------------------------------------------------------------------
  // Saved IDs for a user (unchanged)
  // ---------------------------------------------------------------------------
  Stream<List<String>> streamSavedIds(String uid) {
    return _db
        .collection('users')
        .doc(uid)
        .collection('saved')
        .snapshots()
        .map((s) => s.docs.map((d) => d.id).toList());
  }

  // ---------------------------------------------------------------------------
  // Proximity search (approved only), optional type filter.
  // For schema compatibility, we fetch APPROVED candidates then filter client-side:
  //   - distance (<= distanceKm)
  //   - type (matches Market.type string if provided)
  // Good for small/medium collections; for large sets, add a geohash index.
  // ---------------------------------------------------------------------------
  Future<List<Market>> searchByTypeWithin({
    String? type,                // null => all types
    required double distanceKm,  // distance in kilometers
    required double lat,
    required double lng,
    int hardLimit = 200,         // guardrail to cap client-side filtering load
  }) async {
    // Load only APPROVED candidates from Firestore
    final snap = await _col
        .where('status', isEqualTo: 'approved')
        .limit(hardLimit)
        .get();

    final center = LatLng(lat, lng);

    // Convert to models
    final all = snap.docs.map(Market.fromDoc).toList();

    // Filter by type (if provided) and distance (km)
    final filtered = all.where((m) {
      if (type != null && type.trim().isNotEmpty) {
        if ((m.type).trim().isEmpty) return false;
        if (m.type.trim().toLowerCase() != type.trim().toLowerCase()) {
          return false;
        }
      }
      final meters = _distance(center, m.latLng); // Distance.call operator returns meters
      return (meters / 1000.0) <= distanceKm;
    }).toList();

    // Sort by distance ascending
    filtered.sort((a, b) {
      final da = _distance(center, a.latLng);
      final db = _distance(center, b.latLng);
      return da.compareTo(db);
    });

    return filtered;
  }
}
