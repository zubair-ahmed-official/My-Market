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
  // Search by name/keywords (APPROVED ONLY).
  // When filter is empty, show latest approved markets.
  // NOTE: nameKeywords arrayContains + another where/orderBy can require a
  // composite index in Firestore.
  // ---------------------------------------------------------------------------
  Stream<List<Market>> streamSearch(String filter, {int limit = 100}) {
    final f = filter.trim().toLowerCase();

    if (f.isEmpty) {
      return _col
          .where('status', isEqualTo: 'approved')
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .snapshots()
          .map((s) => s.docs.map(Market.fromDoc).toList());
    }

    return _col
        .where('status', isEqualTo: 'approved')
        .where('nameKeywords', arrayContains: f)
        .limit(limit)
        .snapshots()
        .map((s) => s.docs.map(Market.fromDoc).toList());
  }

  // ---------------------------------------------------------------------------
  // Featured (APPROVED ONLY).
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
  // All approved, ordered by createdAt (newest first).
  // Use this for “See all markets”.
  // ---------------------------------------------------------------------------
  Stream<List<Market>> streamApprovedAll({int limit = 200}) {
    return _col
        .where('status', isEqualTo: 'approved')
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((s) => s.docs.map(Market.fromDoc).toList());
  }

  // ---------------------------------------------------------------------------
  // All approved for Map Markers (no ordering needed).
  // Use this stream in your map page to show markers.
  // ---------------------------------------------------------------------------
  Stream<List<Market>> streamAllApprovedForMap({int limit = 500}) {
    return _col
        .where('status', isEqualTo: 'approved')
        .limit(limit)
        .snapshots()
        .map((s) => s.docs.map(Market.fromDoc).toList());
  }

  // ---------------------------------------------------------------------------
  // Fetch markets by document IDs.
  // NOTE: This does not filter by status intentionally—filter afterwards if you
  //       only want approved results.
  // ---------------------------------------------------------------------------
  Future<List<Market>> fetchByIds(List<String> ids) async {
    if (ids.isEmpty) return [];
    final List<Market> out = [];
    for (var i = 0; i < ids.length; i += 10) {
      final chunk = ids.sublist(i, i + 10 > ids.length ? ids.length : i + 10);
      final snap =
      await _col.where(FieldPath.documentId, whereIn: chunk).get();
      out.addAll(snap.docs.map(Market.fromDoc));
    }
    return out;
  }

  // ---------------------------------------------------------------------------
  // Saved IDs for a user (unchanged).
  // ---------------------------------------------------------------------------
  Stream<List<String>> streamSavedIds(String uid) {
    return _db
        .collection('users')
        .doc(uid)
        .collection('saved')
        .snapshots()
        .map((s) => s.docs.map((d) => d.id).toList());
  }

  // lib/data/market_repository.dart
  Stream<List<Market>> streamMyMarkets(String uid) {
    return _col
        .where('ownerUid', isEqualTo: uid) // only markets added by the organizer
        .snapshots()
        .map((s) => s.docs.map(Market.fromDoc).toList());
  }

  Future<void> deleteBoth(String marketId) async {
    final batch = _db.batch();
    final marketRef = _db.collection('markets').doc(marketId);
    final detailsRef = _db.collection('market_details').doc(marketId);

    // It’s ok to batch.delete() even if a doc may not exist.
    batch.delete(marketRef);
    batch.delete(detailsRef);

    await batch.commit();
  }

  Future<void> updateBoth(
      String id, {
        required String name,
        required String subtitle,
        required String description,
        required bool openNow,
        required String hoursText,
        required GeoPoint location,
      }) async {
    final marketRef = _db.collection('markets').doc(id);
    final detailsRef = _db.collection('market_details').doc(id);

    // Build the partial updates. Keep only the fields you actually store.
    final marketUpdate = <String, dynamic>{
      'name': name,
      'subtitle': subtitle,
      'openNow': openNow,
      'hoursText': hoursText,
      'location': location, // or {'lat': location.latitude, 'lng': location.longitude}
      'updatedAt': FieldValue.serverTimestamp(),
    };

    final detailsUpdate = <String, dynamic>{
      'description': description,
      'hoursText': hoursText,
      'openNow': openNow,
      'location': location,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    final batch = _db.batch();
    batch.update(marketRef, marketUpdate);
    batch.set(detailsRef, detailsUpdate, SetOptions(merge: true)); // in case details doc is missing
    await batch.commit();
  }



  // ---------------------------------------------------------------------------
  // Proximity search (APPROVED ONLY), optional type filter.
  // Fetch approved candidates then filter client-side by distance and type.
  // Good for small/medium collections; for large sets consider geohash indexing.
  // ---------------------------------------------------------------------------
  Future<List<Market>> searchByTypeWithin({
    String? type,                // null => all types
    required double distanceKm,  // radius in kilometers
    required double lat,
    required double lng,
    int hardLimit = 200,         // cap client-side workload
  }) async {
    final snap = await _col
        .where('status', isEqualTo: 'approved')
        .limit(hardLimit)
        .get();

    final center = LatLng(lat, lng);
    final all = snap.docs.map(Market.fromDoc).toList();

    final filtered = all.where((m) {
      if (type != null && type.trim().isNotEmpty) {
        if (m.type.trim().toLowerCase() != type.trim().toLowerCase()) {
          return false;
        }
      }
      final meters = _distance(center, m.latLng); // returns meters
      return (meters / 1000.0) <= distanceKm;
    }).toList();

    filtered.sort((a, b) {
      final da = _distance(center, a.latLng);
      final db = _distance(center, b.latLng);
      return da.compareTo(db);
    });

    return filtered;
  }
}
