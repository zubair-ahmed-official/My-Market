// lib/pages/admin_panel_page.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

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

    await batch.commit();
    if (mounted) {
      ScaffoldMessenger.of(ctx).showSnackBar(
        SnackBar(content: Text('Marked $status')),
      );
    }
  }

  // Safely extract LatLng from markets.latLng (Map or GeoPoint)
  LatLng _latLngFrom(dynamic raw) {
    if (raw is GeoPoint) {
      return LatLng(raw.latitude, raw.longitude);
    }
    if (raw is Map) {
      final m = raw.cast<Object?, Object?>();
      final lat = (m['lat'] as num?)?.toDouble() ?? 0;
      final lng = (m['lng'] as num?)?.toDouble() ?? 0;
      return LatLng(lat, lng);
    }
    return const LatLng(0, 0);
  }

  @override
  Widget build(BuildContext context) {
    Query<Map<String, dynamic>> q = FirebaseFirestore.instance
        .collection('markets')
        .where('status', isEqualTo: 'pending');

    if (!_noOrderFallback) {
      // Requires composite index: status ASC, createdAt DESC (or ASC)
      q = q.orderBy('createdAt', descending: true);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Admin • Pending Markets')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: q.snapshots(),
        builder: (context, snap) {
          if (snap.hasError) {
            final err = snap.error.toString();
            final isIndexError =
                err.contains('failed-precondition') || err.contains('requires an index');
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Could not load pending markets.',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Text(err, maxLines: 6, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 12),
                  if (isIndexError)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('This query needs a Firestore composite index:'),
                        const SizedBox(height: 6),
                        const Text('status == "pending"  +  orderBy(createdAt)'),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: () => setState(() => _noOrderFallback = true),
                          child: const Text('Try without ordering (temporary)'),
                        ),
                      ],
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
              final doc = docs[i];
              final d = doc.data();

              // Basic fields with safe fallbacks
              final name = (d['name'] ?? '') as String;
              final subtitle = (d['subtitle'] ?? '') as String;
              final description = (d['description'] ?? '') as String;
              final hoursText = (d['hoursText'] ?? '') as String;
              final rating = (d['rating'] is num) ? (d['rating'] as num).toDouble() : 0.0;
              final openNow = (d['openNow'] ?? false) as bool;
              final images = (d['images'] as List?)?.map((e) => e.toString()).toList() ?? const <String>[];

              final latLng = _latLngFrom(d['latLng']);

              return ListTile(
                leading: const Icon(Icons.store),
                title: Text(name.isEmpty ? '(no name)' : name),
                subtitle: Text(
                  [
                    if ((d['ownerUid'] ?? '') != '') 'By: ${d['ownerUid']}',
                    if ((d['type'] ?? '') != '') d['type'],
                  ].where((s) => s.isNotEmpty).join('  •  '),
                ),
                trailing: Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: () => _setStatus(context, doc.id, 'rejected'),
                      child: const Text('Reject'),
                    ),
                    ElevatedButton(
                      onPressed: () => _setStatus(context, doc.id, 'approved'),
                      child: const Text('Approve'),
                    ),
                  ],
                ),
                // 🔹 Navigate to full Market Details on tap
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => MarketDetailsPage(
                        marketId: doc.id,
                        name: name,
                        subtitle: subtitle,
                        description: description,
                        openNow: openNow,
                        hoursText: hoursText,
                        rating: rating,
                        location: latLng,
                        images: images,
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}
