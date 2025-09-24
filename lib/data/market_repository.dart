// lib/data/market_repository.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:latlong2/latlong.dart';

import 'market.dart';

class MarketRepository {
  final _db = FirebaseFirestore.instance;
  final Distance _distance = const Distance();

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('markets');

  Stream<List<Market>> streamSearch(String filter, {int limit = 100}) {
    final f = filter.trim().toLowerCase();
    if (f.isEmpty) {
      // show latest markets when query empty
      return _col.orderBy('createdAt', descending: true).limit(limit).snapshots()
          .map((s) => s.docs.map((d) => Market.fromDoc(d)).toList());
    }
    // prefix search via nameKeywords (generated on save)
    return _col.where('nameKeywords', arrayContains: f).limit(limit).snapshots()
        .map((s) => s.docs.map((d) => Market.fromDoc(d)).toList());
  }

  /// Stream only featured markets (your current behavior).
  Stream<List<Market>> streamFeatured({int limit = 12}) {
    return _col
        .where('featured', isEqualTo: true)
        .limit(limit)
        .snapshots()
        .map((s) => s.docs.map(Market.fromDoc).toList());
  }

  /// Stream all markets (ordered by name).
  Stream<List<Market>> streamAll({int limit = 200}) {
    return _col
        .orderBy('name')
        .limit(limit)
        .snapshots()
        .map((s) => s.docs.map(Market.fromDoc).toList());
  }

  /// Fetch specific markets by their document IDs.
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
    // Note: If you expect >10 IDs often, consider parallel chunk fetches.
  }

  /// Stream the list of saved market IDs for a user.
  Stream<List<String>> streamSavedIds(String uid) {
    return _db
        .collection('users')
        .doc(uid)
        .collection('saved')
        .snapshots()
        .map((s) => s.docs.map((d) => d.id).toList());
  }

  // ---------------------------------------------------------------------------
  // Search by optional [type] within [distanceKm] of [lat]/[lng].
  // This loads candidates from Firestore (optionally filtered by 'types')
  // and filters by distance on the client.
  // Good for small/medium collections; for large data sets use a geohash index.
  // ---------------------------------------------------------------------------
  Future<List<Market>> searchByTypeWithin({
    String? type,                // null => all types
    required double distanceKm,  // distance in kilometers
    required double lat,
    required double lng,
    int hardLimit = 200,         // guardrail to cap client-side filtering load
  }) async {
    Query<Map<String, dynamic>> q = _col.limit(hardLimit);

    // If 'types' is an array in your docs (as in your screenshot), this works:
    if (type != null && type.trim().isNotEmpty) {
      q = q.where('types', arrayContains: type);
    }

    final snap = await q.get();
    final center = LatLng(lat, lng);

    // Convert to models
    final all = snap.docs.map(Market.fromDoc).toList();

    // Filter by distance (km)
    final filtered = all.where((m) {
      final meters = _distance(center, m.latLng);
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
