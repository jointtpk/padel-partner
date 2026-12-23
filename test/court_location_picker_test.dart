import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformViewCreatedCallback;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:padel_partner/core/mock_data.dart';
import 'package:padel_partner/core/services/backend_service.dart';
import 'package:padel_partner/core/services/place_search_service.dart';
import 'package:padel_partner/screens/host/court_location_picker.dart';
import 'package:padel_partner/screens/host/host_screen.dart';

/// Stands in for the native map and records how the camera is moved.
class FakeMaps extends GoogleMapsFlutterPlatform {
  final moves = <Object>[];

  @override
  Future<void> init(int mapId) async {}

  @override
  Future<void> animateCamera(CameraUpdate cameraUpdate, {required int mapId}) async =>
      moves.add((cameraUpdate.toJson() as List).first as Object);

  @override
  Future<void> animateCameraWithConfiguration(
          CameraUpdate cameraUpdate, CameraUpdateAnimationConfiguration configuration,
          {required int mapId}) =>
      animateCamera(cameraUpdate, mapId: mapId);

  @override
  void dispose({required int mapId}) {}

  @override
  Future<void> updateClusterManagers(ClusterManagerUpdates clusterManagerUpdates,
      {required int mapId}) async {}

  @override
  Future<void> updateMapConfiguration(MapConfiguration updates, {required int mapId}) async {}

  @override
  Future<void> updatePolygons(PolygonUpdates updates, {required int mapId}) async {}

  @override
  Future<void> updatePolylines(PolylineUpdates updates, {required int mapId}) async {}

  @override
  Future<void> updateCircles(CircleUpdates updates, {required int mapId}) async {}

  @override
  Future<void> updateHeatmaps(HeatmapUpdates updates, {required int mapId}) async {}

  @override
  Future<void> updateGroundOverlays(GroundOverlayUpdates updates, {required int mapId}) async {}

  @override
  Future<void> updateTileOverlays({ required Set<TileOverlay> newTileOverlays, required int mapId }) async {}

  @override
  Future<void> updateMarkers(MarkerUpdates markerUpdates, {required int mapId}) async {}

  @override
  Stream<CameraMoveStartedEvent> onCameraMoveStarted({required int mapId}) => const Stream.empty();

  @override
  Stream<CameraMoveEvent> onCameraMove({required int mapId}) => const Stream.empty();

  @override
  Stream<CameraIdleEvent> onCameraIdle({required int mapId}) => const Stream.empty();

  @override
  Stream<MarkerTapEvent> onMarkerTap({required int mapId}) => const Stream.empty();

  @override
  Stream<InfoWindowTapEvent> onInfoWindowTap({required int mapId}) => const Stream.empty();

  @override
  Stream<MarkerDragStartEvent> onMarkerDragStart({required int mapId}) => const Stream.empty();

  @override
  Stream<MarkerDragEvent> onMarkerDrag({required int mapId}) => const Stream.empty();

  @override
  Stream<MarkerDragEndEvent> onMarkerDragEnd({required int mapId}) => const Stream.empty();

  @override
  Stream<PolylineTapEvent> onPolylineTap({required int mapId}) => const Stream.empty();

  @override
  Stream<PolygonTapEvent> onPolygonTap({required int mapId}) => const Stream.empty();

  @override
  Stream<CircleTapEvent> onCircleTap({required int mapId}) => const Stream.empty();

  @override
  Stream<MapTapEvent> onTap({required int mapId}) => const Stream.empty();

  @override
  Stream<MapLongPressEvent> onLongPress({required int mapId}) => const Stream.empty();

  @override
  Stream<ClusterTapEvent> onClusterTap({required int mapId}) => const Stream.empty();

  @override
  Stream<GroundOverlayTapEvent> onGroundOverlayTap({required int mapId}) => const Stream.empty();

  @override
  Widget buildViewWithConfiguration(
    int creationId,
    PlatformViewCreatedCallback onPlatformViewCreated, {
    required MapWidgetConfiguration widgetConfiguration,
    MapConfiguration mapConfiguration = const MapConfiguration(),
    MapObjects mapObjects = const MapObjects(),
  }) =>
      _FakeMap(() => onPlatformViewCreated(creationId));
}

class _FakeMap extends StatefulWidget {
  const _FakeMap(this.onCreated);
  final VoidCallback onCreated;

  @override
  State<_FakeMap> createState() => _FakeMapState();
}

class _FakeMapState extends State<_FakeMap> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.onCreated());
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

class FakeSearch extends PlaceSearchService {
  final searches = <String>[];
  bool offline = false;

  @override
  Future<List<PlaceSuggestion>> search(String input, {double? lat, double? lng}) async {
    searches.add(input);
    if (offline) throw const BackendException('No connection.');
    return const [PlaceSuggestion(id: 'p1', name: 'Padel Up', address: 'Clifton, Karachi')];
  }

  @override
  Future<({double lat, double lng})> locate(PlaceSuggestion place) async => (lat: 24.8, lng: 67.1);
}

void main() {
  late FakeMaps maps;
  late FakeSearch search;
  PickedLocation? picked;

  setUp(() {
    GoogleMapsFlutterPlatform.instance = maps = FakeMaps();
    search = FakeSearch();
    picked = null;
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => picked = await Navigator.of(context).push<PickedLocation>(
            MaterialPageRoute(builder: (_) => CourtLocationPicker(city: 'Karachi', search: search)),
          ),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('the buttons zoom the map in and out', (tester) async {
    await open(tester);
    await tester.tap(find.bySemanticsLabel('Zoom out'));
    await tester.tap(find.bySemanticsLabel('Zoom in'));
    await tester.pump();
    expect(maps.moves, ['zoomOut', 'zoomIn']);
  });

  testWidgets('searching picks a place, with one request per pause in typing', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'pad');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byType(TextField), 'padel');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(search.searches, ['padel']);

    await tester.tap(find.text('Clifton, Karachi'));
    await tester.pumpAndSettle();
    expect(maps.moves, ['newLatLngZoom']);
    await tester.tap(find.text('Use this location'));
    await tester.pumpAndSettle();
    expect(picked!.position, const LatLng(24.8, 67.1));
    expect(picked!.name, 'Padel Up');
  });

  testWidgets('a failed search says so, and tapping the map still works', (tester) async {
    search.offline = true;
    await open(tester);
    await tester.enterText(find.byType(TextField), 'padel');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('No connection.'), findsOneWidget);

    tester.widget<GoogleMap>(find.byType(GoogleMap)).onTap!(const LatLng(24.9, 67));
    await tester.pumpAndSettle();
    expect(find.text('No connection.'), findsNothing);
    await tester.tap(find.text('Use this location'));
    await tester.pumpAndSettle();
    expect(picked!.position, const LatLng(24.9, 67));
    expect(picked!.name, isNull);
  });

  test('a picked place fills an empty club name but never replaces one', () {
    final host = HostController();
    host.pickLocation(const PickedLocation(LatLng(1, 2), name: 'Padel Up'));
    expect(host.club.value, 'Padel Up');
    host.pickLocation(const PickedLocation(LatLng(3, 4), name: 'Other'));
    expect(host.clubCtrl.text, 'Padel Up');
    expect(host.pin.value, const LatLng(3, 4));
  });

  test('every city has a place to open the map', () {
    expect(kPkCityCenters.keys, containsAll(kPkCities));
  });
}
