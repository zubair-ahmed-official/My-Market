import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

class MarketDetailsPage extends StatefulWidget {
  final String name;
  final String subtitle;        // e.g., "Fresh Baked"
  final String description;     // long text
  final bool openNow;
  final String hoursText;       // e.g., "9am to 4pm"
  final double rating;          // 0..5
  final LatLng location;        // map location
  final List<String> images;    // gallery

  const MarketDetailsPage({
    super.key,
    required this.name,
    required this.subtitle,
    required this.description,
    required this.openNow,
    required this.hoursText,
    required this.rating,
    required this.location,
    required this.images,
  });

  @override
  State<MarketDetailsPage> createState() => _MarketDetailsPageState();
}

class _MarketDetailsPageState extends State<MarketDetailsPage> {
  final Color _brand = const Color(0xFF8BC34A);
  final PageController _pageCtrl = PageController();
  int _page = 0;
  bool _saved = false;

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  Future<void> _openDirections() async {
    final lat = widget.location.latitude;
    final lng = widget.location.longitude;
    final uri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _share() {
    // TODO: use share_plus
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Share tapped')));
  }

  void _writeReview() {
    // TODO: navigate to review page
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Write a Review')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 2,
        title: Row(
          children: [
            Text('My', style: TextStyle(color: _brand, fontWeight: FontWeight.w800, fontSize: 24)),
            Text('Market', style: TextStyle(color: _brand, fontWeight: FontWeight.w800, fontSize: 24)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: _saved ? 'Saved' : 'Save',
            onPressed: () => setState(() => _saved = !_saved),
            icon: Icon(_saved ? Icons.bookmark : Icons.bookmark_border, color: _brand),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          // --- Image carousel ---
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: PageView.builder(
                controller: _pageCtrl,
                onPageChanged: (i) => setState(() => _page = i),
                itemCount: widget.images.length,
                itemBuilder: (_, i) => Image.network(widget.images[i], fit: BoxFit.cover),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              widget.images.length,
                  (i) => Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: i == _page ? _brand : _brand.withValues(alpha: .35),
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // --- Title + subtitle + Open Now ---
          Center(
            child: Column(
              children: [
                Text(widget.name,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: _brand)),
                const SizedBox(height: 4),
                Text(widget.subtitle,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.black87)),
                const SizedBox(height: 8),
                if (widget.openNow)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                    decoration: BoxDecoration(
                      border: Border.all(color: _brand),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text('Open Now', style: TextStyle(color: _brand, fontWeight: FontWeight.w700)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // --- Description ---
          Text(
            widget.description,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15, height: 1.4),
          ),
          const SizedBox(height: 14),
          const Divider(),

          // --- Hours + rating ---
          Row(
            children: [
              const Text('Opening Hours', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const Spacer(),
              Text(widget.hoursText,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: _brand)),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: List.generate(
              5,
                  (i) => Icon(
                i < widget.rating.round() ? Icons.star : Icons.star_border,
                size: 18,
                color: const Color(0xFFFFC107),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // --- Mini Map ---
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 180,
              child: FlutterMap(
                options: MapOptions(
                  initialCenter: widget.location,
                  initialZoom: 13,
                  interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.example.my_market_mobile_app_project',
                  ),
                  MarkerLayer(markers: [
                    Marker(
                      point: widget.location,
                      width: 40,
                      height: 40,
                      child: const Icon(Icons.location_on, color: Colors.red, size: 36),
                    ),
                  ]),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // --- Actions grid (2 x 2) ---
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 3.8,
            ),
            children: [
              _actionButton(icon: Icons.near_me, label: 'Directions', onTap: _openDirections),
              _actionButton(
                icon: _saved ? Icons.bookmark : Icons.bookmark_border,
                label: 'Saved Places',
                onTap: () => setState(() => _saved = !_saved),
                active: _saved,
              ),
              _actionButton(icon: Icons.share, label: 'Share', onTap: _share),
              _actionButton(icon: Icons.rate_review, label: 'Write a Review', onTap: _writeReview),
            ],
          ),
        ],
      ),
    );
  }

  Widget _actionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool active = false,
  }) {
    return OutlinedButton.icon(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        side: BorderSide(color: _brand),
        foregroundColor: Colors.black87,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        backgroundColor: active ? _brand.withValues(alpha: .10) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      icon: Icon(icon, color: _brand),
      label: Text(label, overflow: TextOverflow.ellipsis),
    );
  }
}
