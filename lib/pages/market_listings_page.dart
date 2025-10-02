// lib/pages/market_listings_page.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../data/market.dart';
import '../data/market_repository.dart';
import 'market_details_page.dart';

class MarketListingsPage extends StatelessWidget {
  const MarketListingsPage({super.key});

  Color get _brand => const Color(0xFF8BC34A);
  MarketRepository get _repo => MarketRepository();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,

      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Market Listings',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: _brand,
          ),
        ),
      ),

      body: StreamBuilder<List<Market>>(
        stream: _repo.streamApprovedAll(limit: 200),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = snap.data ?? const <Market>[];
          if (items.isEmpty) {
            return const Center(child: Text('No markets found.'));
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 14),
            itemBuilder: (context, i) {
              final m = items[i];
              return _MarketRow(
                market: m,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => MarketDetailsPage(
                        marketId: m.id,
                        name: m.name,
                        subtitle: m.subtitle,
                        description: m.description,
                        openNow: m.openNow,
                        hoursText: m.hoursText,
                        rating: m.rating,        // initial hint; details recomputes live
                        location: m.latLng,
                        images: m.images,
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

/// --- Row widget bound to Firestore Market model ---
class _MarketRow extends StatelessWidget {
  final Market market;
  final VoidCallback? onTap;
  const _MarketRow({required this.market, this.onTap});

  @override
  Widget build(BuildContext context) {
    final img = (market.images.isNotEmpty) ? market.images.first : null;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // image
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: img == null
                ? Container(
              width: 120,
              height: 120,
              color: Colors.grey.shade200,
              child: const Icon(Icons.store, size: 32),
            )
                : Image.network(
              img,
              width: 120,
              height: 120,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(width: 12),

          // text
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    market.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),

                  // ⭐ Live rating from reviews subcollection
                  _LiveRatingStars(
                    marketId: market.id,
                    initialRating: market.rating, // fallback until stream shows
                  ),

                  const SizedBox(height: 6),
                  Text(
                    market.description.isEmpty
                        ? 'No description'
                        : market.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      color: Colors.black87,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Streams `markets/{marketId}/reviews` and renders avg stars (+ count).
class _LiveRatingStars extends StatelessWidget {
  final String marketId;
  final double initialRating;
  const _LiveRatingStars({
    required this.marketId,
    required this.initialRating,
  });

  @override
  Widget build(BuildContext context) {
    final stream = FirebaseFirestore.instance
        .collection('markets')
        .doc(marketId)
        .collection('reviews')
        .snapshots();

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snap) {
        double avg = initialRating;
        int count = 0;

        if (snap.hasData) {
          final docs = snap.data!.docs;
          count = docs.length;
          if (count > 0) {
            num sum = 0;
            for (final d in docs) {
              final r = d.data()['rating'];
              if (r is num) sum += r;
            }
            avg = (sum / count).toDouble();
          } else {
            avg = 0;
          }
        }

        final rounded = avg.round();

        return Row(
          children: [
            ...List.generate(
              5,
                  (i) => Icon(
                i < rounded ? Icons.star : Icons.star_border,
                size: 18,
                color: const Color(0xFFFFC107),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              count > 0 ? '${avg.toStringAsFixed(1)} ($count)' : 'No ratings',
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
        );
      },
    );
  }
}
