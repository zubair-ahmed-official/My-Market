// lib/pages/admin_panel_page.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../data/market.dart';
import 'market_details_page.dart';

class AdminPanelPage extends StatefulWidget {
  const AdminPanelPage({super.key});

  @override
  State<AdminPanelPage> createState() => _AdminPanelPageState();
}

class _AdminPanelPageState extends State<AdminPanelPage> {
  bool _noOrderFallback = false; // toggle if index missing

  Future<void> _setStatus(BuildContext ctx, String id, String status) async {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final now = FieldValue.serverTimestamp();
    final db = FirebaseFirestore.instance;

    // Read market to get owner + name (also ensures it still exists)
    final mSnap = await db.collection('markets').doc(id).get();
    if (!mSnap.exists) {
      if (mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(
          const SnackBar(content: Text('Market not found.')),
        );
      }
      return;
    }
    final m = mSnap.data()!;
    final ownerUid = (m['ownerUid'] ?? '') as String? ?? '';
    final marketName = (m['name'] ?? '(market)') as String;

    final batch = db.batch();

    final mRef = db.collection('markets').doc(id);
    final dRef = db.collection('market_details').doc(id);

    batch.update(mRef, {
      'status': status,
      'approvedBy': uid,
      'approvedAt': now,
      'updatedAt': now,
    });
    batch.update(dRef, {
      'status': status,
      'approvedBy': uid,
      'approvedAt': now,
      'updatedAt': now,
    });

    // Also write a per-user notification for the organizer
    if (ownerUid.isNotEmpty) {
      final notifRef =
      db.collection('users').doc(ownerUid).collection('notifications').doc();

      final title = status == 'approved'
          ? 'Market approved'
          : status == 'rejected'
          ? 'Market rejected'
          : 'Market updated';

      final body = status == 'approved'
          ? 'Your market "$marketName" has been approved and is now visible to customers.'
          : status == 'rejected'
          ? 'Your market "$marketName" was rejected. Please review and resubmit.'
          : 'Your market "$marketName" status was updated to $status.';

      batch.set(notifRef, {
        'title': title,
        'body': body,
        'type': 'organizer', // tag for UI
        'marketId': id,
        'read': false,
        'createdAt': now,
      });
    }

    await batch.commit();

    // If APPROVED, promote the owner to organizer in /users (client-side write).
    // This is safe & idempotent and runs only after the market is approved.
    if (status == 'approved' && ownerUid.isNotEmpty) {
      try {
        await db.runTransaction((tx) async {
          final userRef = db.collection('users').doc(ownerUid);
          final userSnap = await tx.get(userRef);
          final data = userSnap.data() ?? {};

          // roles can be missing, a string, or an array
          List<dynamic> roles = [];
          final raw = data['roles'];
          if (raw is List) {
            roles = List<dynamic>.from(raw);
          } else if (raw is String && raw.isNotEmpty) {
            roles = [raw];
          }

          if (!roles.contains('organizer')) {
            roles.add('organizer');
          }

          tx.set(
            userRef,
            {
              'roles': roles,
              'organizerRequested': false,
              'organizerApprovedAt': FieldValue.serverTimestamp(),
              'updatedAt': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true),
          );
        });
      } on FirebaseException catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(ctx).showSnackBar(
            SnackBar(
              content: Text(
                'Approved, but role update failed by rules: ${e.message ?? e.code}',
              ),
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(ctx).showSnackBar(
            SnackBar(content: Text('Approved, role update failed: $e')),
          );
        }
      }
    }

    if (mounted) {
      ScaffoldMessenger.of(ctx)
          .showSnackBar(SnackBar(content: Text('Marked $status')));
    }
  }

  @override
  Widget build(BuildContext context) {
    Query<Map<String, dynamic>> q = FirebaseFirestore.instance
        .collection('markets')
        .where('status', isEqualTo: 'pending');

    if (!_noOrderFallback) {
      // Needs composite index: markets(status) + orderBy(createdAt desc)
      q = q.orderBy('createdAt', descending: true);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Admin • Pending Markets')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: q.snapshots(),
        builder: (context, snap) {
          if (snap.hasError) {
            final err = snap.error.toString();
            final needsIndex = err.contains('failed-precondition');
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Could not load pending markets.',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text(err, maxLines: 8, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 12),
                  if (needsIndex)
                    ElevatedButton(
                      onPressed: () => setState(() => _noOrderFallback = true),
                      child:
                      const Text('Try again without ordering (temporary)'),
                    ),
                ],
              ),
            );
          }

          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snap.data!.docs;
          if (docs.isEmpty) {
            return const Center(child: Text('No pending markets.'));
          }

          return ListView.separated(
            itemCount: docs.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final d = docs[i].data();
              final id = docs[i].id;

              return ListTile(
                leading: const Icon(Icons.store),
                title: Text(d['name'] ?? '(no name)'),
                subtitle:
                Text('By: ${d['ownerUid'] ?? '-'}  •  ${d['type'] ?? ''}'),
                onTap: () async {
                  // Navigate to details view for context (optional)
                  final full = await FirebaseFirestore.instance
                      .collection('markets')
                      .doc(id)
                      .get();
                  final market = Market.fromDoc(full);
                  if (!mounted) return;
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => MarketDetailsPage(
                        marketId: market.id,
                        name: market.name,
                        subtitle: market.subtitle,
                        description: market.description,
                        openNow: market.openNow,
                        hoursText: market.hoursText,
                        rating: market.rating,
                        location: market.latLng,
                        images: market.images,
                      ),
                    ),
                  );
                },
                trailing: Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: () => _setStatus(context, id, 'rejected'),
                      child: const Text('Reject'),
                    ),
                    ElevatedButton(
                      onPressed: () => _setStatus(context, id, 'approved'),
                      child: const Text('Approve'),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
