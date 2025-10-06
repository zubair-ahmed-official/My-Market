// lib/pages/admin_users_roles_page.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class AdminUsersRolesPage extends StatefulWidget {
  const AdminUsersRolesPage({super.key});

  @override
  State<AdminUsersRolesPage> createState() => _AdminUsersRolesPageState();
}

class _AdminUsersRolesPageState extends State<AdminUsersRolesPage> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // ---------- Helpers ----------
  List<String> _normalizeRoles(dynamic raw) {
    if (raw is List) return raw.whereType<String>().toList();
    if (raw is String && raw.isNotEmpty) return [raw];
    return <String>[];
  }

  Future<void> _setOrganizerRole({
    required BuildContext ctx,
    required String uid,
    required bool makeOrganizer,
  }) async {
    final db = FirebaseFirestore.instance;
    final now = FieldValue.serverTimestamp();

    await db.runTransaction((tx) async {
      final userRef = db.collection('users').doc(uid);
      final snap = await tx.get(userRef);
      if (!snap.exists) {
        throw Exception('User not found');
      }
      final data = snap.data() ?? {};
      final roles = _normalizeRoles(data['roles']);

      final has = roles.contains('organizer');
      if (makeOrganizer && !has) roles.add('organizer');
      if (!makeOrganizer && has) roles.removeWhere((r) => r == 'organizer');

      tx.set(
        userRef,
        {
          'roles': roles,
          'organizerRequested': false,
          if (makeOrganizer) 'organizerApprovedAt': now,
          'updatedAt': now,
        },
        SetOptions(merge: true),
      );

      // Optional: add an inbox notification for the user
      final notifRef = userRef.collection('notifications').doc();
      tx.set(notifRef, {
        'title': makeOrganizer
            ? 'You are now an organizer 🎉'
            : 'Organizer role removed',
        'body': makeOrganizer
            ? 'Congratulations! Your organizer role has been enabled.'
            : 'An admin removed your organizer role.',
        'type': 'system',
        'read': false,
        'createdAt': now,
      });
    });

    if (!mounted) return;
    ScaffoldMessenger.of(ctx).showSnackBar(
      SnackBar(
        content: Text(makeOrganizer
            ? 'Organizer role granted.'
            : 'Organizer role revoked.'),
      ),
    );
  }

  Future<void> _confirmAndRemoveUser(BuildContext ctx, String uid) async {
    final myUid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == myUid) {
      ScaffoldMessenger.of(ctx).showSnackBar(
        const SnackBar(content: Text("You can't remove yourself.")),
      );
      return;
    }

    final ok = await showDialog<bool>(
      context: ctx,
      builder: (c) => AlertDialog(
        title: const Text('Remove user'),
        content: const Text(
          'This deletes the user document from Firestore.\n'
              'It does not delete their Firebase Auth account.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await FirebaseFirestore.instance.collection('users').doc(uid).delete();
      if (!mounted) return;
      ScaffoldMessenger.of(ctx)
          .showSnackBar(const SnackBar(content: Text('User removed.')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(ctx)
          .showSnackBar(SnackBar(content: Text('Remove failed: $e')));
    }
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    final baseQuery = FirebaseFirestore.instance
        .collection('users')
        .orderBy('createdAt', descending: true);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin • Users & Roles'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Search by name, username, or email',
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
                suffixIcon: (_searchCtrl.text.isNotEmpty)
                    ? IconButton(
                  onPressed: () {
                    _searchCtrl.clear();
                    setState(() {});
                  },
                  icon: const Icon(Icons.clear),
                )
                    : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: baseQuery.snapshots(),
              builder: (context, snap) {
                if (snap.hasError) {
                  return Center(child: Text('Error: ${snap.error}'));
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final q = _searchCtrl.text.trim().toLowerCase();
                final docs = snap.data!.docs.where((d) {
                  if (q.isEmpty) return true;
                  final data = d.data();
                  final name = (data['name'] ?? '').toString().toLowerCase();
                  final username =
                  (data['username'] ?? '').toString().toLowerCase();
                  final email =
                  (data['email'] ?? '').toString().toLowerCase();
                  return name.contains(q) ||
                      username.contains(q) ||
                      email.contains(q);
                }).toList();

                if (docs.isEmpty) {
                  return const Center(child: Text('No users match your search.'));
                }

                return ListView.separated(
                  itemCount: docs.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final doc = docs[i];
                    final data = doc.data();
                    final uid = doc.id;

                    final name = (data['name'] ?? '(no name)').toString();
                    final email = (data['email'] ?? '').toString();
                    final username = (data['username'] ?? '').toString();
                    final roles = _normalizeRoles(data['roles']);
                    final isOrganizer = roles.contains('organizer');

                    return ListTile(
                      leading: CircleAvatar(
                        child: Text(
                          (name.isNotEmpty ? name[0] : '?').toUpperCase(),
                        ),
                      ),
                      title: Text(name),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (email.isNotEmpty) Text(email),
                          if (username.isNotEmpty)
                            Text('@$username',
                                style: const TextStyle(color: Colors.grey)),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: -6,
                            children: [
                              for (final r in roles)
                                Chip(
                                  label: Text(r),
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                                ),
                              if (roles.isEmpty)
                                const Chip(
                                  label: Text('user'),
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                                ),
                            ],
                          ),
                        ],
                      ),
                      trailing: Wrap(
                        spacing: 8,
                        children: [
                          if (isOrganizer)
                            OutlinedButton.icon(
                              onPressed: () => _setOrganizerRole(
                                ctx: context,
                                uid: uid,
                                makeOrganizer: false,
                              ),
                              icon: const Icon(Icons.remove_circle_outline),
                              label: const Text('Revoke organizer'),
                            )
                          else
                            ElevatedButton.icon(
                              onPressed: () => _setOrganizerRole(
                                ctx: context,
                                uid: uid,
                                makeOrganizer: true,
                              ),
                              icon: const Icon(Icons.verified),
                              label: const Text('Make organizer'),
                            ),
                          IconButton(
                            tooltip: 'Remove user',
                            onPressed: () => _confirmAndRemoveUser(context, uid),
                            icon: const Icon(Icons.delete_outline),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
