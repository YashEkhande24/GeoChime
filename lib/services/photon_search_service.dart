import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class PlaceSearchResult {
  const PlaceSearchResult({
    required this.name,
    required this.subtitle,
    required this.point,
  });

  final String name;
  final String subtitle;
  final LatLng point;
}

class PhotonSearchService {
  PhotonSearchService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// Searches OpenStreetMap places via the free Photon API (no API key needed).
  Future<List<PlaceSearchResult>> search(
    String query, {
    LatLng? biasCenter,
  }) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return const [];

    final params = <String, String>{
      'q': trimmed,
      'limit': '6',
      'lang': 'en',
    };
    if (biasCenter != null) {
      params['lat'] = biasCenter.latitude.toStringAsFixed(5);
      params['lon'] = biasCenter.longitude.toStringAsFixed(5);
    }

    final uri = Uri.https('photon.komoot.io', '/api/', params);
    final response = await _client.get(
      uri,
      headers: const {'User-Agent': 'GeoChime/1.0 (Android)'},
    ).timeout(const Duration(seconds: 8));

    if (response.statusCode != 200) return const [];

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final features = decoded['features'] as List<dynamic>? ?? const [];

    final results = <PlaceSearchResult>[];
    for (final raw in features) {
      final feature = raw as Map<String, dynamic>;
      final geometry = feature['geometry'] as Map<String, dynamic>?;
      final coords = geometry?['coordinates'] as List<dynamic>?;
      final props = feature['properties'] as Map<String, dynamic>?;
      if (coords == null || coords.length < 2 || props == null) continue;

      final lon = (coords[0] as num).toDouble();
      final lat = (coords[1] as num).toDouble();
      final name = (props['name'] as String?) ??
          (props['street'] as String?) ??
          (props['city'] as String?) ??
          'Pinned Location';

      final parts = <String>[
        if (props['street'] is String && props['street'] != name)
          props['street'] as String,
        if (props['city'] is String) props['city'] as String,
        if (props['state'] is String) props['state'] as String,
        if (props['country'] is String) props['country'] as String,
      ];

      results.add(
        PlaceSearchResult(
          name: name,
          subtitle: parts.join(', '),
          point: LatLng(lat, lon),
        ),
      );
    }
    return results;
  }
}
