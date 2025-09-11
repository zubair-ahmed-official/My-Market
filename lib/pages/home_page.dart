// lib/pages/home_page.dart
import 'package:flutter/material.dart';

import '../data/market.dart';
import '../data/market_repository.dart';
import 'market_details_page.dart';
import 'market_listings_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final TextEditingController _searchCtrl = TextEditingController();
  final MarketRepository _repo = MarketRepository();

  String _activeFilter = 'featured'; // 'featured' | 'open' | 'near'
  Color get _brand => const Color(0xFF8BC34A);

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _submitSearch(String q) {
    FocusScope.of(context).unfocus();
    // TODO: hook this to a Firestore name/keyword query
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Search: "$q"')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,

      body: CustomScrollView(
        slivers: [
          // Search bar
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Material(
                elevation: 2,
                borderRadius: BorderRadius.circular(14),
                child: TextField(
                  controller: _searchCtrl,
                  textInputAction: TextInputAction.search,
                  onSubmitted: _submitSearch,
                  decoration: InputDecoration(
                    hintText: 'Search Markets',
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    prefixIcon:
                    const Icon(Icons.search, color: Colors.black54),
                    suffixIcon: IconButton(
                      icon: Icon(Icons.search, color: _brand),
                      onPressed: () => _submitSearch(_searchCtrl.text),
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Filter buttons
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _chipButton(
                    label: 'Open Now',
                    active: _activeFilter == 'open',
                    onTap: () => setState(() => _activeFilter = 'open'),
                  ),
                  _chipButton(
                    label: 'Featured Market',
                    active: _activeFilter == 'featured',
                    onTap: () => setState(() => _activeFilter = 'featured'),
                  ),
                  _chipButton(
                    label: 'Near me',
                    active: _activeFilter == 'near',
                    onTap: () => setState(() => _activeFilter = 'near'),
                  ),
                ],
              ),
            ),
          ),

          // Section title
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Featured Market',
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: _brand),
              ),
            ),
          ),

          // GRID of featured markets from Firestore
          StreamBuilder<List<Market>>(
            stream: _repo.streamFeatured(limit: 20),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                );
              }
              final items = snap.data ?? const <Market>[];
              if (items.isEmpty) {
                return const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No featured markets yet.'),
                  ),
                );
              }

              return SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverGrid(
                  gridDelegate:
                  const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 3 / 2,
                  ),
                  delegate: SliverChildBuilderDelegate(
                        (context, index) {
                      final m = items[index];
                      return _MarketCard(
                        market: m,
                        accent: _brand,
                        onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => MarketDetailsPage(
                                    marketId: m.id, // pass Firestore doc id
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
                    childCount: items.length,
                  ),
                ),
              );
            },
          ),

          // "See all" link → Market Listings
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const MarketListingsPage(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.arrow_right_alt_rounded),
                  label: const Text('See all Markets'),
                  style: TextButton.styleFrom(foregroundColor: _brand),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // pill buttons
  Widget _chipButton({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: active ? _brand.withOpacity(.12) : Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: _brand),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: _brand,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// --- Card for a Firestore Market ---
class _MarketCard extends StatelessWidget {
  final Market market;
  final Color accent;
  final VoidCallback? onTap;

  const _MarketCard({
    required this.market,
    required this.accent,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final img = (market.images.isNotEmpty) ? market.images.first : null;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: accent.withOpacity(.5)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x11000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            )
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: img == null
                  ? Container(
                color: Colors.grey.shade200,
                child: const Center(child: Icon(Icons.store, size: 32)),
              )
                  : Image.network(
                img,
                fit: BoxFit.cover,
                width: double.infinity,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    market.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: List.generate(
                      5,
                          (i) => Icon(
                        i < market.rating.round()
                            ? Icons.star
                            : Icons.star_border,
                        size: 14,
                        color: const Color(0xFFFFC107),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
