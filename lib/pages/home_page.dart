// lib/pages/home_page.dart
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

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

  LatLng? _me; // current user location (for "Near me")

  @override
  void initState() {
    super.initState();
    _initLocation();
  }

  Future<void> _initLocation() async {
    try {
      LocationPermission p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) {
        p = await Geolocator.requestPermission();
      }
      if (p == LocationPermission.deniedForever ||
          (p != LocationPermission.always && p != LocationPermission.whileInUse)) {
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      setState(() => _me = LatLng(pos.latitude, pos.longitude));
    } catch (e) {
      debugPrint('Location error: $e');
    }
  }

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
        rootContext: context,
      ),
    );
  }

  void _submitSearch(String q) {
    FocusScope.of(context).unfocus();
    _openSearch();
  }

  // -------- Open Now helpers (supports overnight) --------
  int? _parseHhmm(String? s) {
    if (s == null) return null;
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(s.trim());
    if (m == null) return null;
    final h = int.tryParse(m.group(1)!);
    final mm = int.tryParse(m.group(2)!);
    if (h == null || mm == null) return null;
    return h * 60 + mm;
  }

  bool _isOpenNowFromHours(Map<String, dynamic> hours) {
    final now = TimeOfDay.now();
    final n = now.hour * 60 + now.minute;

    final schema = (hours['schema'] as String?) ?? 'daily';
    final o = _parseHhmm(hours['open'] as String?);
    final c = _parseHhmm(hours['close'] as String?);
    if (o == null || c == null) return false;

    if (schema == 'weekly') {
      final days = (hours['days'] as List?)?.whereType<int>().toList() ?? const <int>[];
      final today = DateTime.now().weekday; // 1..7
      final yesterday = today == 1 ? 7 : (today - 1);

      if (c > o) {
        // same-day window
        return days.contains(today) && n >= o && n < c;
      } else {
        // overnight: either after today's open or before close from yesterday
        return (days.contains(yesterday) && n < c) || (days.contains(today) && n >= o);
      }
    } else {
      // daily schema
      final daily = (hours['daily'] as bool?) ?? false;
      if (!daily) return false;

      if (c > o) {
        return n >= o && n < c;
      } else {
        // overnight daily
        return n >= o || n < c;
      }
    }
  }

  bool _marketIsOpenNow(Market m) {
    final hours = (m as dynamic).hours as Map<String, dynamic>?; // allow Market without hours field
    if (hours != null && hours.isNotEmpty) {
      return _isOpenNowFromHours(hours);
    }
    return m.openNow; // legacy fallback
  }
  // ------------------------------------------------------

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
                  readOnly: true,
                  onTap: _openSearch,
                  textInputAction: TextInputAction.search,
                  onSubmitted: _submitSearch,
                  decoration: InputDecoration(
                    hintText: 'Search Markets',
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    prefixIcon: const Icon(Icons.search, color: Colors.black54),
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
                _activeFilter == 'open'
                    ? 'Open Now'
                    : _activeFilter == 'near'
                    ? 'Markets Near Me'
                    : 'Featured Market',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: _brand,
                ),
              ),
            ),
          ),

          // GRID of markets depending on filter
          StreamBuilder<List<Market>>(
            stream: _repo.streamSearch("", limit: 100),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                );
              }
              var items = snap.data ?? const <Market>[];

              // --- Apply filters ---
              if (_activeFilter == 'open') {
                items = items.where(_marketIsOpenNow).toList();
              } else if (_activeFilter == 'near' && _me != null) {
                // your near-me logic (optional)
              } else if (_activeFilter == 'featured') {
                // Ratings 4.0–5.0 only, highest first
                items = items
                    .where((m) {
                  final r = (m.rating).toDouble();
                  return r >= 4.0 && r.isFinite;
                })
                    .toList()
                  ..sort((a, b) => (b.rating).compareTo(a.rating));
              }

              if (items.isEmpty) {
                return const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No markets found.'),
                  ),
                );
              }

              return SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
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
                                marketId: m.id,
                                name: m.name,
                                subtitle: m.subtitle,
                                description: m.description,
                                openNow: _marketIsOpenNow(m),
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
          color: active ? _brand.withValues(alpha: .12) : Colors.white,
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
          border: Border.all(color: accent.withValues(alpha: .5)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x11000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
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
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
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

/// === Search Delegate ===
class MarketSearchDelegate extends SearchDelegate<String> {
  final MarketRepository repo;
  final Color accent;
  final BuildContext rootContext;

  MarketSearchDelegate({
    required this.repo,
    required this.accent,
    required this.rootContext,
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
      textSelectionTheme: const TextSelectionThemeData(cursorColor: Colors.white),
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

  // Duplicate helper here so this class compiles independently
  int? _parseHhmm(String? s) {
    if (s == null) return null;
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(s.trim());
    if (m == null) return null;
    final h = int.tryParse(m.group(1)!);
    final mm = int.tryParse(m.group(2)!);
    if (h == null || mm == null) return null;
    return h * 60 + mm;
  }

  bool _isOpenNowFromHours(Map<String, dynamic> hours) {
    final now = TimeOfDay.now();
    final n = now.hour * 60 + now.minute;

    final schema = (hours['schema'] as String?) ?? 'daily';
    final o = _parseHhmm(hours['open'] as String?);
    final c = _parseHhmm(hours['close'] as String?);
    if (o == null || c == null) return false;

    if (schema == 'weekly') {
      final days = (hours['days'] as List?)?.whereType<int>().toList() ?? const <int>[];
      final today = DateTime.now().weekday; // 1..7
      final yesterday = today == 1 ? 7 : (today - 1);
      if (c > o) {
        return days.contains(today) && n >= o && n < c;
      } else {
        return (days.contains(yesterday) && n < c) || (days.contains(today) && n >= o);
      }
    } else {
      final daily = (hours['daily'] as bool?) ?? false;
      if (!daily) return false;
      return (c > o) ? (n >= o && n < c) : (n >= o || n < c);
    }
  }

  void _openDetails(Market m, BuildContext context) {
    close(context, m.id);
    // Navigate after closing the search
    Future.microtask(() {
      final hours = (m as dynamic).hours as Map<String, dynamic>? ?? const {};
      Navigator.of(rootContext).push(
        MaterialPageRoute(
          builder: (_) => MarketDetailsPage(
            marketId: m.id,
            name: m.name,
            subtitle: m.subtitle,
            description: m.description,
            openNow: hours.isNotEmpty ? _isOpenNowFromHours(hours) : m.openNow,
            hoursText: m.hoursText,
            rating: m.rating,
            location: m.latLng,
            images: m.images,
          ),
        ),
      );
    });
  }

  @override
  Widget buildSuggestions(BuildContext context) {
    return _SearchResultsList(
      repo: repo,
      accent: accent,
      filter: query,
      emptyHint: query.isEmpty
          ? 'Try: “Farmers”, “Night”, “Organic”, “Hobart CBD”'
          : 'No suggestions',
      onSelected: (m) => _openDetails(m, context),
    );
  }

  @override
  Widget buildResults(BuildContext context) {
    return _SearchResultsList(
      repo: repo,
      accent: accent,
      filter: query,
      emptyHint: 'No markets found for “$query”.',
      onSelected: (m) => _openDetails(m, context),
    );
  }
}

class _SearchResultsList extends StatelessWidget {
  final MarketRepository repo;
  final Color accent;
  final String filter;
  final String emptyHint;
  final void Function(Market) onSelected;

  const _SearchResultsList({
    required this.repo,
    required this.accent,
    required this.filter,
    required this.emptyHint,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Market>>(
      stream: repo.streamSearch(filter, limit: 100),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24.0),
              child: CircularProgressIndicator(),
            ),
          );
        }
        final results = snap.data ?? const <Market>[];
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
                    : Image.network(
                  img,
                  width: 48,
                  height: 48,
                  fit: BoxFit.cover,
                ),
              ),
              title: Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                m.subtitle.isNotEmpty ? m.subtitle : m.hoursText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => onSelected(m),
            );
          },
        );
      },
    );
  }
}
