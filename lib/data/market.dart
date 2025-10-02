// lib/data/market.dart
import 'package:latlong2/latlong.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class Market {
  final String id;
  final String name;
  final String subtitle;
  final String description;
  final bool openNow;                 // keep if you already have it, but we won't rely on it
  final String hoursText;
  final double rating;
  final LatLng latLng;
  final List<String> images;
  final String type;
  final bool featured;
  final String status;

  // NEW: keep the structured hours map you save from AddMarketPage
  final Map<String, dynamic>? hours;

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
    required this.featured,
    required this.hours,
    required this.status,
  });

  factory Market.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};

    // lat/lng from {lat, lng} or GeoPoint
    LatLng loc;
    if (d['latLng'] is Map) {
      final m = Map<String, dynamic>.from(d['latLng'] as Map);
      loc = LatLng(
        (m['lat'] as num?)?.toDouble() ?? 0,
        (m['lng'] as num?)?.toDouble() ?? 0,
      );
    } else if (d['latLng'] is GeoPoint) {
      final gp = d['latLng'] as GeoPoint;
      loc = LatLng(gp.latitude, gp.longitude);
    } else {
      loc = const LatLng(0, 0);
    }

    return Market(
      id: (d['id'] ?? doc.id) as String,
      name: (d['name'] ?? '') as String,
      subtitle: (d['subtitle'] ?? '') as String,
      description: (d['description'] ?? '') as String,
      openNow: (d['openNow'] ?? false) as bool,           // legacy field
      hoursText: (d['hoursText'] ?? '') as String,
      rating: (d['rating'] as num?)?.toDouble() ?? 0.0,
      latLng: loc,
      images: (d['images'] as List?)?.cast<String>() ?? const <String>[],
      type: (d['type'] ?? '') as String,
      featured: (d['featured'] ?? false) as bool,
      hours: d['hours'] == null ? null : Map<String, dynamic>.from(d['hours']),
      status: d['status'] ?? 'pending',
    );
  }

  // --- Helpers to parse structured hours ---
  bool get openDaily => (hours?['daily'] == true);

  TimeOfDay? get _openAt {
    final s = hours?['open'] as String?;
    if (s == null || !s.contains(':')) return null;
    final parts = s.split(':');
    return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
  }

  TimeOfDay? get _closeAt {
    final s = hours?['close'] as String?;
    if (s == null || !s.contains(':')) return null;
    final parts = s.split(':');
    return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
  }

  /// Compute "open now" at runtime from `hours`.
  /// (Simple same-day window; no overnight handling.)
  bool get isOpenNow {
    if (!openDaily) return false;
    final o = _openAt, c = _closeAt;
    if (o == null || c == null) return false;

    final now = TimeOfDay.now();
    final n = now.hour * 60 + now.minute;
    final s = o.hour * 60 + o.minute;
    final e = c.hour * 60 + c.minute;
    if (e <= s) return false; // avoid overnight edge cases for now
    return n >= s && n < e;
  }
}
