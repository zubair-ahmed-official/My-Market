import 'package:cloud_firestore/cloud_firestore.dart';

class AppUser {
  final String uid;
  final String? email;
  final List<String> roles;

  AppUser({required this.uid, this.email, required this.roles});

  bool hasRole(String role) => roles.contains(role);

  factory AppUser.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    // Firestore can store either "roles": "organizer" or "roles": ["organizer", "user"]
    final raw = d['roles'];
    final roles = switch (raw) {
      String s => <String>[s],
      List list => list.map((e) => e.toString()).toList(),
      _ => <String>[],
    };

    return AppUser(
      uid: doc.id,
      email: d['email'] as String?,
      roles: roles,
    );
  }
}
