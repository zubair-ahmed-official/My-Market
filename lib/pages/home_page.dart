import 'package:flutter/material.dart';

import 'market_listings_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _activeFilter = 'featured'; // 'featured' is default
  Color get _brand => const Color(0xFF8BC34A); // green

  // TODO: Replace with Firestore data
  final List<_Market> _featured = const [

    _Market('Night Market',
        'https://images.unsplash.com/photo-1520986606214-8b456906c813?auto=format&fit=crop&w=1200&q=60', 4),
    _Market('Local Lentils',
        'https://images.unsplash.com/photo-1526318472351-c75fcf070305?auto=format&fit=crop&w=1200&q=60', 4),

  ];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }



  void _submitSearch(String q) {
    FocusScope.of(context).unfocus();
    // TODO: hook to Firestore query / geocoding
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Search: "$q"')));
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
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    prefixIcon: const Icon(Icons.search, color: Colors.black54),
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
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: _brand),
              ),
            ),
          ),

          // GRID of featured markets (2 columns)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid( // <-- use 'sliver:' not 'child:'
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 3 / 2,
              ),
              delegate: SliverChildBuilderDelegate(
                    (context, index) {
                  final m = _featured[index];
                  return _MarketCard(market: m, accent: _brand);
                },
                childCount: _featured.length,
              ),
            ),
          ),

          // "See all" link
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () {/* TODO: navigate to all markets */},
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
  Widget _chipButton({required String label, required bool active, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: active ? _brand.withValues(alpha: .12) : Colors.white, // <- withValues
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

// --- Simple models & cards (replace with Firestore later) ---

class _Market {
  final String name;
  final String imageUrl;
  final int stars; // 0-5
  const _Market(this.name, this.imageUrl, this.stars);
}

class _MarketCard extends StatelessWidget {
  final _Market market;
  final Color accent;
  const _MarketCard({required this.market, required this.accent});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: .5)), // <- withValues
        boxShadow: const [BoxShadow(color: Color(0x11000000), blurRadius: 6, offset: Offset(0, 2))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Image.network(market.imageUrl, fit: BoxFit.cover, width: double.infinity),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(market.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Row(
                  children: List.generate(
                    5,
                        (i) => Icon(
                      i < market.stars ? Icons.star : Icons.star_border,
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
    );
  }
}
