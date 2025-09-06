import 'package:flutter/material.dart';

import 'home_page.dart';

class MarketListingsPage extends StatelessWidget {
  const MarketListingsPage({super.key});

  Color get _brand => const Color(0xFF8BC34A);

  // TODO: replace with Firestore data
  List<_MarketListItem> get _items => const [
    _MarketListItem(
      name: 'Frankie Local Lentils',
      imageUrl:
      'https://images.unsplash.com/photo-1526318472351-c75fcf070305?auto=format&fit=crop&w=1200&q=60',
      rating: 4,
      description: 'market description/\nproduct description',
    ),
    _MarketListItem(
      name: 'Frankie Local Lentils',
      imageUrl:
      'https://images.unsplash.com/photo-1526318472351-c75fcf070305?auto=format&fit=crop&w=1200&q=60',
      rating: 4,
      description: 'market description/\nproduct description',
    ),
    _MarketListItem(
      name: 'Frankie Local Lentils',
      imageUrl:
      'https://images.unsplash.com/photo-1526318472351-c75fcf070305?auto=format&fit=crop&w=1200&q=60',
      rating: 4,
      description: 'market description/\nproduct description',
    ),
    _MarketListItem(
      name: 'Night Market',
      imageUrl:
      'https://images.unsplash.com/photo-1520986606214-8b456906c813?auto=format&fit=crop&w=1200&q=60',
      rating: 4,
      description: 'market description/\nproduct description',
    ),
  ];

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
          'Market Listings',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: _brand,
          ),
        ),
      ),

      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        itemCount: _items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 14),
        itemBuilder: (context, i) {
          final m = _items[i];
          return _MarketRow(
            item: m,
            onTap: () {
              // TODO: Navigate to Market Details page
            },
          );
        },
      ),
    );
  }
}

/// --- UI widgets & models ---
class _MarketListItem {
  final String name;
  final String imageUrl;
  final int rating; // 0..5
  final String description;
  const _MarketListItem({
    required this.name,
    required this.imageUrl,
    required this.rating,
    required this.description,
  });
}

class _MarketRow extends StatelessWidget {
  final _MarketListItem item;
  final VoidCallback? onTap;
  const _MarketRow({required this.item, this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // image
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              item.imageUrl,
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
                  Text(item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  Row(
                    children: List.generate(
                      5,
                          (i) => Icon(
                        i < item.rating ? Icons.star : Icons.star_border,
                        size: 18,
                        color: const Color(0xFFFFC107),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.description,
                    style: const TextStyle(
                        fontSize: 14,
                        color: Colors.black87,
                        height: 1.25),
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
