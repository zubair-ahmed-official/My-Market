// lib/data/market.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:latlong2/latlong.dart';

class Market {
  final String id;
  final String name;
  final String subtitle;
  final String description;
  final List<String> images;
  final double rating;
  final bool openNow;
  final String hoursText;
  final double lat;
  final double lng;
  final bool featured;
  final List<String> types;
  final String? address; // optional

  Market({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.description,
    required this.images,
    required this.rating,
    required this.openNow,
    required this.hoursText,
    required this.lat,
    required this.lng,
    required this.featured,
    required this.types,
    this.address,
  });

  LatLng get latLng => LatLng(lat, lng);

  /// Factory for DocumentSnapshot (what you have now)
  factory Market.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? <String, dynamic>{};
    return Market.fromMap(doc.id, d);
  }

  /// Factory for raw map (handy for QuerySnapshot mapping or tests)
  factory Market.fromMap(String id, Map<String, dynamic> d) {
    // Try standard 'images' array first; if missing, fall back to any string values (handles "0","1",... fields)
    final List<String> images =
        (d['images'] as List?)?.map((e) => e.toString()).toList() ??
            d.values.whereType<String>().where((s) => s.startsWith('http')).toList();

    double _toD(dynamic v) => (v is num) ? v.toDouble() : double.tryParse('$v') ?? 0.0;

    return Market(
      id: id,
      name: (d['name'] ?? '') as String,
      subtitle: (d['subtitle'] ?? '') as String,
      description: (d['description'] ?? '') as String,
      images: images,
      rating: _toD(d['rating']),
      openNow: (d['openNow'] ?? false) as bool,
      hoursText: (d['hoursText'] ?? '') as String,
      lat: _toD(d['lat']),
      lng: _toD(d['lng']),
      featured: (d['featured'] ?? false) as bool,
      types: ((d['types'] ?? const <dynamic>[]) as List)
          .map((e) => e.toString())
          .toList(),
      address: (d['address'] as String?)?.trim(),
    );
  }

  Map<String, dynamic> toMap() => {
    'name': name,
    'subtitle': subtitle,
    'description': description,
    'images': images,
    'rating': rating,
    'openNow': openNow,
    'hoursText': hoursText,
    'lat': lat,
    'lng': lng,
    'featured': featured,
    'types': types,
    if (address != null) 'address': address,
  };
}
