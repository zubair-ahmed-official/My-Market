// lib/pages/market_listings_page.dart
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
          onPressed: () => Navigator.pop(context), // Back button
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
        stream: _repo.streamApprovedAll(limit: 200), // live list from Firestore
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
                        rating: m.rating,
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
                  Row(
                    children: List.generate(
                      5,
                          (i) => Icon(
                        i < market.rating.round()
                            ? Icons.star
                            : Icons.star_border,
                        size: 18,
                        color: const Color(0xFFFFC107),
                      ),
                    ),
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
