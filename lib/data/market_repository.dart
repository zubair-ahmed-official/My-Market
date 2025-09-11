import 'package:cloud_firestore/cloud_firestore.dart';
import 'market.dart';

class MarketRepository {
  final _db = FirebaseFirestore.instance;

  Stream<List<Market>> streamFeatured({int limit = 12}) {
    return _db.collection('markets')
        .where('featured', isEqualTo: true)
        .limit(limit)
        .snapshots()
        .map((s) => s.docs.map(Market.fromDoc).toList());
  }

  Stream<List<Market>> streamAll({int limit = 200}) {
    return _db.collection('markets')
        .orderBy('name')
        .limit(limit)
        .snapshots()
        .map((s) => s.docs.map(Market.fromDoc).toList());
  }

  Future<List<Market>> fetchByIds(List<String> ids) async {
    if (ids.isEmpty) return [];
    // Firestore whereIn ≤ 10; chunk if needed
    final List<Market> out = [];
    for (var i = 0; i < ids.length; i += 10) {
      final chunk = ids.sublist(i, i + 10 > ids.length ? ids.length : i + 10);
      final snap = await _db.collection('markets').where(FieldPath.documentId, whereIn: chunk).get();
      out.addAll(snap.docs.map(Market.fromDoc));
    }
    return out;
  }

  Stream<List<String>> streamSavedIds(String uid) {
    return _db.collection('users').doc(uid).collection('saved')
        .snapshots()
        .map((s) => s.docs.map((d) => d.id).toList());
  }
}
