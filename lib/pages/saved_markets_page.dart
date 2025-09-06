// lib/pages/saved_markets_page.dart
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'market_details_page.dart'; // <-- details page

class SavedMarketsPage extends StatelessWidget {
  const SavedMarketsPage({super.key});

  Color get _brand => const Color(0xFF8BC34A);

  // TODO: Replace with Firestore (user-specific saved markets)
  final List<_SavedMarket> _saved = const [
    _SavedMarket(
      name: 'Night Market',
      imageUrl:
      'https://images.unsplash.com/photo-1520986606214-8b456906c813?auto=format&fit=crop&w=1200&q=60',
      rating: 4,
    ),
  ];

  void _openDetails(BuildContext context, _SavedMarket m) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MarketDetailsPage(
          name: m.name,
          subtitle: 'Featured Vendor',
          description:
          'This is a placeholder description for ${m.name}. Replace with real data from Firestore.',
          openNow: true,
          hoursText: '9am to 4pm',
          rating: m.rating.toDouble(),
          location: const LatLng(-42.8821, 147.3272),
          images: [
            m.imageUrl,
            'https://images.unsplash.com/photo-1556767576-5ec41e3239ec?auto=format&fit=crop&w=1200&q=60',
            'https://images.unsplash.com/photo-1520986606214-8b456906c813?auto=format&fit=crop&w=1200&q=60',
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,

      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context), // <-- Back button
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

      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          // Market cards
          ..._saved.map(
                (m) => _SavedMarketCard(
              market: m,
              accent: _brand,
              onTap: () => _openDetails(context, m),
            ),
          ),
        ],
      ),
    );
  }
}

// --- Model
class _SavedMarket {
  final String name;
  final String imageUrl;
  final int rating;
  const _SavedMarket({
    required this.name,
    required this.imageUrl,
    required this.rating,
  });
}

// --- UI widget
class _SavedMarketCard extends StatelessWidget {
  final _SavedMarket market;
  final Color accent;
  final VoidCallback? onTap;

  const _SavedMarketCard({
    required this.market,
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
            ClipRRect(
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(12),
                bottomLeft: Radius.circular(12),
              ),
              child: Image.network(
                market.imageUrl,
                width: 120,
                height: 120,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 12, 0, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      market.name,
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
                          i < market.rating ? Icons.star : Icons.star_border,
                          size: 16,
                          color: const Color(0xFFFFC107),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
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
