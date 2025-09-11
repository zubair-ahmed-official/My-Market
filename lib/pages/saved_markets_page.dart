// lib/pages/saved_markets_page.dart
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../data/market.dart';
import '../data/market_repository.dart';
import 'market_details_page.dart';

class SavedMarketsPage extends StatelessWidget {
  const SavedMarketsPage({super.key});

  Color get _brand => const Color(0xFF8BC34A);
  MarketRepository get _repo => MarketRepository();

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;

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
          'Saved Places',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: _brand,
          ),
        ),
      ),

      body: uid == null
          ? const Center(child: Text('Please log in to see saved places.'))
          : StreamBuilder<List<String>>(
        stream: _repo.streamSavedIds(uid),
        builder: (context, idSnap) {
          if (idSnap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final ids = idSnap.data ?? const <String>[];
          if (ids.isEmpty) return const _EmptySavedState();

          return FutureBuilder<List<Market>>(
            future: _repo.fetchByIds(ids),
            builder: (context, mSnap) {
              if (mSnap.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              final markets = mSnap.data ?? const <Market>[];
              if (markets.isEmpty) return const _EmptySavedState();

              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                itemCount: markets.length,
                itemBuilder: (_, i) {
                  final m = markets[i];
                  return _SavedMarketCard(
                    name: m.name,
                    imageUrl: m.images.isNotEmpty ? m.images.first : '',
                    rating: m.rating.round(),
                    accent: _brand,
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => MarketDetailsPage(
                            marketId: m.id,               // ← IMPORTANT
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
          );
        },
      ),
    );
  }
}

class _EmptySavedState extends StatelessWidget {
  const _EmptySavedState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Text(
          'No saved markets yet.\nTap the bookmark on a market to save it here.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, color: Colors.black.withOpacity(.7)),
        ),
      ),
    );
  }
}

/// --- UI card (keeps your existing look) ---
class _SavedMarketCard extends StatelessWidget {
  final String name;
  final String imageUrl;
  final int rating;
  final Color accent;
  final VoidCallback? onTap;

  const _SavedMarketCard({
    required this.name,
    required this.imageUrl,
    required this.rating,
    required this.accent,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: accent.withOpacity(0.4)),
          color: Colors.white,
          boxShadow: const [BoxShadow(color: Color(0x11000000), blurRadius: 6)],
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image
            ClipRRect(
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(12),
                bottomLeft: Radius.circular(12),
              ),
              child: imageUrl.isEmpty
                  ? Container(
                width: 120,
                height: 120,
                color: Colors.grey.shade200,
                child: const Icon(Icons.store, size: 32),
              )
                  : Image.network(
                imageUrl,
                width: 120,
                height: 120,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 12),

            // Details
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 12, 0, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: List.generate(
                        5,
                            (i) => Icon(
                          i < rating ? Icons.star : Icons.star_border,
                          size: 16,
                          color: const Color(0xFFFFC107),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Bookmark icon (static display)
            Padding(
              padding: const EdgeInsets.all(12.0),
              child: Icon(Icons.bookmark, color: accent),
            ),
          ],
        ),
      ),
    );
  }
}
