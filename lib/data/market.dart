// lib/data/market.dart (or wherever your model is)
import 'package:latlong2/latlong.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class Market {
  final String id;
  final String name;
  final String subtitle;
  final String description;
  final bool openNow;
  final String hoursText;
  final double rating;
  final LatLng latLng;
  final List<String> images;
  final String type;

  Market({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.description,
    required this.openNow,
    required this.hoursText,
    required this.rating,
    required this.latLng,
    required this.images,
    required this.type,
  });

  factory Market.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data()!;
    LatLng loc;

    // If you store as map {lat, lng}
    if (d['latLng'] is Map) {
      final m = (d['latLng'] as Map).cast<String, dynamic>();
      final lat = (m['lat'] as num?)?.toDouble();
      final lng = (m['lng'] as num?)?.toDouble();
      loc = LatLng(lat ?? 0, lng ?? 0); // latitude first, longitude second
    }
    // If you ever switch to GeoPoint
    else if (d['latLng'] is GeoPoint) {
      final gp = d['latLng'] as GeoPoint;
      loc = LatLng(gp.latitude, gp.longitude);
    } else {
      loc = const LatLng(0, 0);
    }

    return Market(
      id: d['id'] ?? doc.id,
      name: d['name'] ?? '',
      subtitle: d['subtitle'] ?? '',
      description: d['description'] ?? '',
      openNow: (d['openNow'] as bool?) ?? false,
      hoursText: d['hoursText'] ?? '',
      rating: (d['rating'] as num?)?.toDouble() ?? 0.0,
      latLng: loc,
      images: (d['images'] as List?)?.cast<String>() ?? const <String>[],
      type: d['type'] ?? '',
    );
  }
}
