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

  void _openSearch() {
    showSearch(
      context: context,
      delegate: MarketSearchDelegate(
        repo: _repo,
        accent: _brand,
      ),
    );
  }

  void _submitSearch(String q) {
    FocusScope.of(context).unfocus();
    // Open the full-screen search just like the map page UX
    _openSearch();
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
                  readOnly: true, // tap opens SearchDelegate like the map page
                  onTap: _openSearch,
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
                      icon: Icon(Icons.tune_rounded, color: _brand),
                      onPressed: _openSearch,
                      tooltip: 'Search',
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

/// === Search, same UX pattern as your map page ===
class MarketSearchDelegate extends SearchDelegate<String> {
  final MarketRepository repo;
  final Color accent;

  MarketSearchDelegate({
    required this.repo,
    required this.accent,
  }) : super(
    searchFieldLabel: 'Search markets by name or tags',
    textInputAction: TextInputAction.search,
  );

  @override
  ThemeData appBarTheme(BuildContext context) {
    final base = Theme.of(context);
    return base.copyWith(
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        hintStyle: base.textTheme.bodyMedium?.copyWith(color: Colors.white70),
        border: InputBorder.none,
      ),
      appBarTheme: base.appBarTheme.copyWith(
        backgroundColor: accent,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: Colors.white,
      ),
    );
  }

  @override
  List<Widget>? buildActions(BuildContext context) {
    return [
      if (query.isNotEmpty)
        IconButton(
          tooltip: 'Clear',
          icon: const Icon(Icons.clear),
          onPressed: () => query = '',
        ),
    ];
  }

  @override
  Widget? buildLeading(BuildContext context) {
    return IconButton(
      tooltip: 'Back',
      icon: const Icon(Icons.arrow_back),
      onPressed: () => close(context, ''),
    );
  }

  @override
  Widget buildSuggestions(BuildContext context) {
    // Lightweight suggestion list. If you already have keywords in your DB,
    // you can wire them here; for now, we filter the featured stream client-side.
    return _SearchResultsList(
      repo: repo,
      accent: accent,
      filter: query,
      emptyHint: query.isEmpty
          ? 'Try: “Farmers”, “Night”, “Organic”, “Hobart CBD”'
          : 'No suggestions',
    );
  }

  @override
  Widget buildResults(BuildContext context) {
    return _SearchResultsList(
      repo: repo,
      accent: accent,
      filter: query,
      emptyHint: 'No markets found for “$query”.',
    );
  }
}

class _SearchResultsList extends StatelessWidget {
  final MarketRepository repo;
  final Color accent;
  final String filter;
  final String emptyHint;

  const _SearchResultsList({
    required this.repo,
    required this.accent,
    required this.filter,
    required this.emptyHint,
  });

  @override
  Widget build(BuildContext context) {
    // NOTE:
    // If your MarketRepository has a dedicated search stream (e.g., repo.streamSearch(filter)),
    // replace streamFeatured(...) below with that for full DB coverage.
    return StreamBuilder<List<Market>>(
      stream: repo.streamFeatured(limit: 100),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: Padding(
            padding: EdgeInsets.all(24.0),
            child: CircularProgressIndicator(),
          ));
        }
        final all = snap.data ?? const <Market>[];
        final q = filter.trim().toLowerCase();

        final results = q.isEmpty
            ? all
            : all.where((m) {
          final hay = '${m.name} ${m.subtitle} ${m.description}'
              .toLowerCase();
          return hay.contains(q);
        }).toList();

        if (results.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Text(emptyHint, textAlign: TextAlign.center),
            ),
          );
        }

        return ListView.separated(
          itemCount: results.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, i) {
            final m = results[i];
            final img = (m.images.isNotEmpty) ? m.images.first : null;

            return ListTile(
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: img == null
                    ? Container(
                  width: 48,
                  height: 48,
                  color: Colors.grey.shade200,
                  child: const Icon(Icons.store, size: 24),
                )
                    : Image.network(img, width: 48, height: 48, fit: BoxFit.cover),
              ),
              title: Text(
                m.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                m.subtitle.isNotEmpty ? m.subtitle : m.hoursText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.star, size: 16, color: Color(0xFFFFC107)),
                  const SizedBox(width: 4),
                  Text(m.rating.toStringAsFixed(1)),
                ],
              ),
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
    );
  }
}
