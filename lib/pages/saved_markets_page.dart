import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../data/market.dart';
import 'market_details_page.dart';

class SavedMarketsPage extends StatelessWidget {
  const SavedMarketsPage({super.key});

  Color get _brand => const Color(0xFF8BC34A);

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  Stream<QuerySnapshot<Map<String, dynamic>>> _savedStream(String uid) {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('saved')
        .orderBy('savedAt', descending: true)
        .snapshots();
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    if (uid == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Saved Markets')),
        body: const Center(child: Text('Please log in to view saved markets.')),
      );
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('Saved Markets',
            style: TextStyle(color: _brand, fontWeight: FontWeight.w800)),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _savedStream(uid),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snap.data?.docs ?? [];
          if (docs.isEmpty) {
            return const Center(
              child: Text(
                'No saved markets yet.\nTap the bookmark on a market to save it here.',
                textAlign: TextAlign.center,
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            itemCount: docs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, i) {
              final d = docs[i].data();
              final marketId = d['marketId'] as String? ?? docs[i].id;
              final name = (d['name'] as String?) ?? 'Unnamed Market';
              final subtitle = (d['subtitle'] as String?) ?? '';
              final thumb = (d['thumb'] as String?);
              final hoursText = (d['hoursText'] as String?) ?? '';

              return _SavedRow(
                marketId: marketId,
                name: name,
                subtitle: subtitle,
                hoursText: hoursText,
                thumb: thumb,
                onTap: () async {
                  final mSnap = await FirebaseFirestore.instance
                      .collection('markets')
                      .doc(marketId)
                      .get();
                  if (!mSnap.exists) return;

                  final m = mSnap.data()!;
                  final locMap = (m['latLng'] as Map?) ?? {};
                  final lat = (locMap['lat'] as num?)?.toDouble() ?? 0;
                  final lng = (locMap['lng'] as num?)?.toDouble() ?? 0;
                  final images = (m['images'] as List?)?.cast<String>() ?? const <String>[];

                  if (context.mounted) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => MarketDetailsPage(
                          marketId: marketId,
                          name: (m['name'] as String?) ?? name,
                          subtitle: (m['subtitle'] as String?) ?? subtitle,
                          description: (m['description'] as String?) ?? '',
                          openNow: (m['openNow'] as bool?) ?? false,
                          hoursText: (m['hoursText'] as String?) ?? hoursText,
                          rating: ((m['rating'] ?? 0) as num).toDouble(),
                          location: LatLng(lat, lng),
                          images: images,
                        ),
                      ),
                    );
                  }
                },
                onRemove: () async {
                  await docs[i].reference.delete();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Removed from saved markets.')),
                    );
                  }
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _SavedRow extends StatelessWidget {
  final String marketId;
  final String name;
  final String subtitle;
  final String hoursText;
  final String? thumb;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  const _SavedRow({
    required this.marketId,
    required this.name,
    required this.subtitle,
    required this.hoursText,
    required this.thumb,
    required this.onTap,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: (thumb == null || thumb!.isEmpty)
                ? Container(
              width: 80, height: 80,
              color: Colors.grey.shade200,
              child: const Icon(Icons.store, size: 28),
            )
                : Image.network(thumb!, width: 80, height: 80, fit: BoxFit.cover),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700)),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.black54)),
                ],
                if (hoursText.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(hoursText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: Colors.black54)),
                ],
              ],
            ),
          ),
          IconButton(
            tooltip: 'Remove',
            icon: const Icon(Icons.delete_outline),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}
