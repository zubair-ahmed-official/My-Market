// lib/data/saved_repository.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class SavedRepository {
  final _db = FirebaseFirestore.instance;

  Stream<bool> isSaved(String uid, String marketId) {
    return _db
        .collection('users').doc(uid)
        .collection('saved').doc(marketId)
        .snapshots()
        .map((d) => d.exists);
  }

  Future<void> setSaved(String uid, String marketId, bool saved) async {
    final ref = _db.collection('users').doc(uid).collection('saved').doc(marketId);
    if (saved) {
      await ref.set({
        'saved': true,
        'savedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } else {
      await ref.delete();
    }
  }
}

