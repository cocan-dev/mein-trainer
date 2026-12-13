/// The map of the drawing screen: OpenFreeMap's map of OpenStreetMap, shown
/// with MapLibre.
library;

import 'dart:async';
import 'dart:math';

import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';

import '../drawing/road_finder.dart';
import 'route_map.dart';

const _style = 'https://tiles.openfreemap.org/styles/liberty';

/// The road's features are numbered from here, the points' from nought.
const _firstLeg = 1000;

Widget mapLibreMap(RouteMapView view) => _MapLibreRouteMap(view);

class _MapLibreRouteMap extends StatefulWidget {
  const _MapLibreRouteMap(this.view);

  final RouteMapView view;

  @override
  State<_MapLibreRouteMap> createState() => _MapLibreRouteMapState();
}

class _MapLibreRouteMapState extends State<_MapLibreRouteMap> {
  MapLibreMapController? _map;
  bool _ready = false;

  /// The point under the finger, and where it has got to.
  (int, LatLng)? _moving;

  /// Where the road is being dragged to.
  LatLng? _pulling;

  @override
  void initState() {
    super.initState();
    widget.view.aim.addListener(_look);
  }

  @override
  void didUpdateWidget(_MapLibreRouteMap old) {
    super.didUpdateWidget(old);
    _draw();
  }

  @override
  void dispose() {
    widget.view.aim.removeListener(_look);
    super.dispose();
  }

  void _created(MapLibreMapController map) {
    _map = map;
    map.onFeatureTapped.add(_tapped);
    map.onFeatureDrag.add(_dragged);
  }

  Future<void> _styleLoaded() async {
    final map = _map;
    if (map == null) return;
    await map.addGeoJsonSource('legs', _legs());
    await map.addLineLayer(
      'legs',
      'legs-line',
      const LineLayerProperties(
        lineColor: '#2f4fa8',
        lineWidth: 7,
        lineCap: 'round',
        lineJoin: 'round',
      ),
    );
    await map.addGeoJsonSource('points', _points());
    await map.addCircleLayer(
      'points',
      'points-dot',
      const CircleLayerProperties(
        circleRadius: [
          'case',
          ['get', 'selected'],
          18,
          13,
        ],
        circleColor: [
          'case',
          ['get', 'first'],
          '#1d9e75',
          '#2f4fa8',
        ],
        circleStrokeColor: [
          'case',
          ['get', 'selected'],
          '#f2d34b',
          '#ffffff',
        ],
        circleStrokeWidth: 3,
      ),
    );
    await map.addSymbolLayer(
      'points',
      'points-number',
      const SymbolLayerProperties(
        textField: ['get', 'number'],
        textFont: ['Noto Sans Bold'],
        textSize: 13,
        textColor: '#ffffff',
        textAllowOverlap: true,
        textIgnorePlacement: true,
      ),
      enableInteraction: false,
    );
    if (!mounted) return;
    _ready = true;
    _draw();
    _look();
  }

  static List<double> _at(Place place) => [place.lon, place.lat];

  static Map<String, dynamic> _collection(
    List<Map<String, dynamic>> features,
  ) => {'type': 'FeatureCollection', 'features': features};

  Map<String, dynamic> _legs() {
    final pulling = _pulling;
    return _collection([
      for (final (i, leg) in widget.view.legs.indexed)
        {
          'type': 'Feature',
          'id': _firstLeg + i,
          'properties': {'draggable': true},
          'geometry': {
            'type': 'LineString',
            'coordinates': [for (final place in leg) _at(place)],
          },
        },
      // A dot under the finger while the road is dragged.
      if (pulling != null)
        {
          'type': 'Feature',
          'properties': const <String, dynamic>{},
          'geometry': {
            'type': 'LineString',
            'coordinates': [
              [pulling.longitude, pulling.latitude],
              [pulling.longitude + 1e-7, pulling.latitude],
            ],
          },
        },
    ]);
  }

  Map<String, dynamic> _points() {
    final points = widget.view.points;
    // A round trip ends under its start, which is drawn once.
    final loop = points.length > 2 && points.first == points.last;
    return _collection([
      for (var i = 0; i < points.length - (loop ? 1 : 0); i++)
        {
          'type': 'Feature',
          'id': i,
          'properties': {
            'draggable': true,
            'number': '${i + 1}',
            'first': i == 0,
            'selected': widget.view.selected == i,
          },
          'geometry': {
            'type': 'Point',
            'coordinates': _moving?.$1 == i
                ? [_moving!.$2.longitude, _moving!.$2.latitude]
                : _at(points[i]),
          },
        },
    ]);
  }

  void _draw() {
    final map = _map;
    if (map == null || !_ready) return;
    unawaited(map.setGeoJsonSource('legs', _legs()));
    unawaited(map.setGeoJsonSource('points', _points()));
  }

  void _look() {
    final map = _map;
    final places = widget.view.aim.value.places;
    if (map == null || !_ready || places.isEmpty) return;
    if (places.length == 1) {
      unawaited(
        map.animateCamera(
          CameraUpdate.newLatLngZoom(
            LatLng(places.first.lat, places.first.lon),
            widget.view.aim.value.zoom,
          ),
        ),
      );
      return;
    }
    final lats = places.map((p) => p.lat), lons = places.map((p) => p.lon);
    unawaited(
      map.animateCamera(
        CameraUpdate.newLatLngBounds(
          LatLngBounds(
            southwest: LatLng(lats.reduce(min), lons.reduce(min)),
            northeast: LatLng(lats.reduce(max), lons.reduce(max)),
          ),
          left: 50,
          top: 90,
          right: 50,
          bottom: 50,
        ),
      ),
    );
  }

  static Place _place(LatLng at) => (lat: at.latitude, lon: at.longitude);

  void _tapped(
    Point<double> point,
    LatLng at,
    String id,
    String layer,
    Annotation? annotation,
  ) {
    final number = int.tryParse(id);
    if (number == null) return;
    if (number >= _firstLeg) {
      widget.view.onLeg(number - _firstLeg, _place(at));
    } else {
      widget.view.onTapPoint(number);
    }
  }

  void _dragged(
    Point<double> point,
    LatLng origin,
    LatLng current,
    LatLng delta,
    String id,
    Annotation? annotation,
    DragEventType event,
  ) {
    final number = int.tryParse(id);
    if (number == null) return;
    final ended = event == DragEventType.end;
    if (number >= _firstLeg) {
      _pulling = ended ? null : current;
      _draw();
      if (ended) widget.view.onLeg(number - _firstLeg, _place(current));
    } else {
      _moving = ended ? null : (number, current);
      if (ended) widget.view.onMovePoint(number, _place(current));
      _draw();
    }
  }

  @override
  Widget build(BuildContext context) {
    final aim = widget.view.aim.value;
    final first = aim.places.first;
    return MapLibreMap(
      styleString: _style,
      initialCameraPosition: CameraPosition(
        target: LatLng(first.lat, first.lon),
        zoom: aim.zoom,
      ),
      onMapCreated: _created,
      onStyleLoadedCallback: _styleLoaded,
      onMapClick: (_, at) => widget.view.onTap(_place(at)),
      compassEnabled: false,
      rotateGesturesEnabled: false,
      tiltGesturesEnabled: false,
      attributionButtonPosition: AttributionButtonPosition.bottomLeft,
    );
  }
}
