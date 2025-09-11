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
  });

  LatLng get latLng => LatLng(lat, lng);

  factory Market.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data()!;
    return Market(
      id: doc.id,
      name: d['name'] ?? '',
      subtitle: d['subtitle'] ?? '',
      description: d['description'] ?? '',
      images: (d['images'] as List?)?.cast<String>() ?? const [],
      rating: (d['rating'] ?? 0).toDouble(),
      openNow: (d['openNow'] ?? false) as bool,
      hoursText: d['hoursText'] ?? '',
      lat: (d['lat'] ?? 0).toDouble(),
      lng: (d['lng'] ?? 0).toDouble(),
      featured: (d['featured'] ?? false) as bool,
      types: (d['types'] as List?)?.cast<String>() ?? const [],
    );
  }
}
