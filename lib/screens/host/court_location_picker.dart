import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../core/mock_data.dart';
import '../../core/services/backend_service.dart';
import '../../core/services/place_search_service.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/circle_icon_button.dart';

class PickedLocation {
  const PickedLocation(this.position, {this.name});

  final LatLng position;

  /// The place's name, when it was found by searching.
  final String? name;
}

LatLng _cityCenter(String city) {
  final (lat, lng) = kPkCityCenters[city] ?? kPkCityCenters['Karachi']!;
  return LatLng(lat, lng);
}

/// Preview in the host form. The form scrolls, which fights with moving a map,
/// so tapping opens [CourtLocationPicker] on a full screen instead.
class CourtLocationField extends StatelessWidget {
  const CourtLocationField({
    super.key,
    required this.city,
    required this.pin,
    required this.onPicked,
    required this.onCleared,
  });

  final String city;
  final LatLng? pin;
  final ValueChanged<PickedLocation> onPicked;
  final VoidCallback onCleared;

  Future<void> _open(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await Navigator.of(context).push<PickedLocation>(
      MaterialPageRoute(builder: (_) => CourtLocationPicker(city: city, initial: pin)),
    );
    if (picked != null) onPicked(picked);
  }

  @override
  Widget build(BuildContext context) {
    final p = pin;
    final target = p ?? _cityCenter(city);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          button: true,
          label: p == null ? 'Search or pick on map' : 'Change location',
          excludeSemantics: true,
          onTap: () => _open(context),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _open(context),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                height: 180,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    IgnorePointer(
                      child: GoogleMap(
                        key: ValueKey(target), // the camera only reads its start
                        initialCameraPosition:
                            CameraPosition(target: target, zoom: p == null ? 11 : 15),
                        markers: {
                          if (p != null)
                            Marker(markerId: const MarkerId('host-pin'), position: p),
                        },
                        myLocationButtonEnabled: false,
                        zoomControlsEnabled: false,
                        mapToolbarEnabled: false,
                        compassEnabled: false,
                      ),
                    ),
                    Positioned(
                      bottom: 28, // clear of the Google logo
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        decoration: BoxDecoration(
                          color: AppColors.ball,
                          borderRadius: BorderRadius.circular(kBorderRadiusPill),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.search_rounded, size: 18, color: AppColors.ink),
                            const SizedBox(width: 8),
                            Text(
                              p == null ? 'Search or pick on map' : 'Change location',
                              style: AppFonts.body(14, color: AppColors.ink, weight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (p != null)
          TextButton(
            onPressed: onCleared,
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            child: Text('Remove pin', style: AppFonts.body(13, color: Colors.white.withOpacity(0.70))),
          ),
      ],
    );
  }
}

/// Full-screen map with search and zoom buttons. Pops a [PickedLocation].
class CourtLocationPicker extends StatefulWidget {
  const CourtLocationPicker({super.key, required this.city, this.initial, this.search});

  final String city;
  final LatLng? initial;

  /// Replaced in tests.
  final PlaceSearchService? search;

  @override
  State<CourtLocationPicker> createState() => _CourtLocationPickerState();
}

class _CourtLocationPickerState extends State<CourtLocationPicker> {
  late final _search = widget.search ?? PlaceSearchService();
  late LatLng? _pin = widget.initial;
  final _input = TextEditingController();
  GoogleMapController? _map;
  Timer? _debounce;

  /// Goes up whenever earlier answers stop mattering.
  int _request = 0;
  bool _busy = false;
  String? _placeName;
  String? _message;
  List<PlaceSuggestion> _results = const [];

  @override
  void dispose() {
    _debounce?.cancel();
    _input.dispose();
    super.dispose();
  }

  void _onTyped(String value) {
    _debounce?.cancel();
    final query = value.trim();
    final request = ++_request;
    setState(() {
      _message = null;
      _busy = query.length >= 3;
      if (!_busy) _results = const [];
    });
    if (_busy) {
      _debounce = Timer(const Duration(milliseconds: 400), () => _find(query, request));
    }
  }

  Future<void> _find(String query, int request) async {
    final near = _cityCenter(widget.city);
    try {
      final results = await _search.search(query, lat: near.latitude, lng: near.longitude);
      if (!mounted || request != _request) return;
      setState(() {
        _busy = false;
        _results = results;
        _message = results.isEmpty
            ? 'Nothing found. Try another name, or tap the map.'
            : null;
      });
    } on BackendException catch (e) {
      _fail(e, request);
    }
  }

  Future<void> _choose(PlaceSuggestion place) async {
    _debounce?.cancel();
    FocusManager.instance.primaryFocus?.unfocus();
    final request = ++_request;
    setState(() {
      _busy = true;
      _message = null;
      _results = const [];
      _input.text = place.name;
    });
    try {
      final at = await _search.locate(place);
      if (!mounted || request != _request) return;
      final position = LatLng(at.lat, at.lng);
      setState(() {
        _busy = false;
        _pin = position;
        _placeName = place.name;
      });
      _map?.animateCamera(CameraUpdate.newLatLngZoom(position, 16));
    } on BackendException catch (e) {
      _fail(e, request);
    }
  }

  void _fail(BackendException e, int request) {
    if (!mounted || request != _request) return;
    setState(() {
      _busy = false;
      _results = const [];
      _message = e.message;
    });
  }

  void _dropPin(LatLng position) {
    _debounce?.cancel();
    FocusManager.instance.primaryFocus?.unfocus();
    _request++;
    setState(() {
      _busy = false;
      _message = null;
      _results = const [];
      _pin = position;
      _placeName = null;
      _input.clear();
    });
  }

  void _clearSearch() {
    _input.clear();
    _onTyped('');
  }

  @override
  Widget build(BuildContext context) {
    final pin = _pin;
    return Scaffold(
      backgroundColor: AppColors.blue900,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  CircleIconButton.back(onTap: () => Navigator.of(context).pop()),
                  const SizedBox(width: 12),
                  Expanded(child: _searchBox()),
                ],
              ),
            ),
            Expanded(
              child: Stack(
                children: [
                  GoogleMap(
                    initialCameraPosition: CameraPosition(
                      target: pin ?? _cityCenter(widget.city),
                      zoom: pin == null ? 11 : 16,
                    ),
                    onMapCreated: (map) => _map = map,
                    onTap: _dropPin,
                    markers: {
                      if (pin != null)
                        Marker(
                          markerId: const MarkerId('host-pin'),
                          position: pin,
                          draggable: true,
                          onDragEnd: _dropPin,
                        ),
                    },
                    myLocationButtonEnabled: false,
                    zoomControlsEnabled: false, // Android only, so we draw our own
                    mapToolbarEnabled: false,
                  ),
                  Positioned(
                    right: 16,
                    bottom: 32,
                    child: Column(
                      children: [
                        _zoomButton(Icons.add_rounded, 'Zoom in', CameraUpdate.zoomIn()),
                        const SizedBox(height: 10),
                        _zoomButton(Icons.remove_rounded, 'Zoom out', CameraUpdate.zoomOut()),
                      ],
                    ),
                  ),
                  if (_results.isNotEmpty || _message != null)
                    Positioned(top: 0, left: 16, right: 16, bottom: 16, child: _resultList()),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Column(
                children: [
                  Text(
                    pin == null
                        ? 'Search, or tap the map to drop a pin'
                        : _placeName ?? 'Pin dropped. Tap elsewhere to move it',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.body(13, color: Colors.white.withOpacity(0.75)),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: pin == null || _busy
                          ? null
                          : () => Navigator.of(context)
                              .pop(PickedLocation(pin, name: _placeName)),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.ball,
                        foregroundColor: AppColors.ink,
                        disabledBackgroundColor: Colors.white.withOpacity(0.10),
                        disabledForegroundColor: Colors.white.withOpacity(0.35),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        textStyle: AppFonts.body(16, color: AppColors.ink, weight: FontWeight.w700),
                      ),
                      child: const Text('Use this location'),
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

  Widget _searchBox() => TextField(
        controller: _input,
        onChanged: _onTyped,
        textInputAction: TextInputAction.search,
        autocorrect: false,
        style: AppFonts.body(15, color: Colors.white),
        cursorColor: AppColors.ball,
        decoration: InputDecoration(
          hintText: 'Search Google Maps',
          hintStyle: AppFonts.body(15, color: Colors.white.withOpacity(0.45)),
          filled: true,
          fillColor: Colors.white.withOpacity(0.10),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          suffixIcon: _busy
              ? const Padding(
                  padding: EdgeInsets.all(14),
                  child: SizedBox(
                    width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.ball),
                  ),
                )
              : _input.text.isEmpty
                  ? Icon(Icons.search_rounded, color: Colors.white.withOpacity(0.55))
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: _clearSearch,
                      icon: Icon(Icons.close_rounded, color: Colors.white.withOpacity(0.70)),
                    ),
        ),
      );

  Widget _zoomButton(IconData icon, String label, CameraUpdate update) => CircleIconButton(
        icon: icon,
        label: label,
        background: AppColors.blue900,
        border: Border.all(color: Colors.white.withOpacity(0.25)),
        onTap: () => _map?.animateCamera(update),
      );

  Widget _resultList() => Align(
        alignment: Alignment.topCenter,
        child: Material(
          color: Colors.white,
          elevation: 6,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(vertical: 4),
            children: [
              if (_message != null)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(_message!, style: AppFonts.body(14, color: AppColors.ink)),
                ),
              for (final place in _results)
                ListTile(
                  onTap: () => _choose(place),
                  leading: const Icon(Icons.place_outlined, color: AppColors.ink),
                  title: Text(place.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.body(15, color: AppColors.ink, weight: FontWeight.w600)),
                  subtitle: place.address.isEmpty
                      ? null
                      : Text(place.address,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.65))),
                ),
              if (_results.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Text('Google Maps',
                      style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.65))),
                ),
            ],
          ),
        ),
      );
}
