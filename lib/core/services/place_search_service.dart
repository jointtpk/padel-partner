import 'dart:math';
import 'backend_service.dart';

/// One Google Maps suggestion.
class PlaceSuggestion {
  const PlaceSuggestion({required this.id, required this.name, required this.address});

  final String id;
  final String name;
  final String address;
}

/// Searches Google Maps through the server, which holds the access to it.
/// Throws [BackendException] with a message that can be shown.
class PlaceSearchService {
  String _session = _newSession();

  /// Google bills one search, from the first letter to the pick, by this id.
  static String _newSession() {
    final random = Random.secure();
    return List.generate(32, (_) => random.nextInt(16).toRadixString(16)).join();
  }

  Future<List<PlaceSuggestion>> search(String input, {double? lat, double? lng}) async {
    final data = await BackendService.instance.call('searchPlaces', {
      'input': input, 'session': _session, 'lat': lat, 'lng': lng,
    });
    return [
      for (final p in (data['places'] as List? ?? const []).whereType<Map>())
        PlaceSuggestion(
          id: '${p['id']}',
          name: '${p['name'] ?? ''}',
          address: '${p['address'] ?? ''}',
        ),
    ];
  }

  Future<({double lat, double lng})> locate(PlaceSuggestion place) async {
    final data = await BackendService.instance
        .call('placeLocation', {'id': place.id, 'session': _session});
    _session = _newSession();
    return (
      lat: (data['lat'] as num).toDouble(),
      lng: (data['lng'] as num).toDouble(),
    );
  }
}
