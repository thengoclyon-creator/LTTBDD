import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../core/constants/app_constants.dart';
import '../core/theme/app_theme.dart';
import '../models/toll_station.dart';
import '../models/waypoint.dart';
import '../services/sync_service.dart';

class OsmRouteMap extends StatefulWidget {
  final List<Waypoint> waypoints;
  final List<LatLng> plannedPolyline;
  final List<LatLng> secondaryPolyline;
  final List<LatLng> trackedPolyline;
  final List<TollStation> tollStations;
  final Set<int> highlightedTollIds;
  final LatLng? currentPosition;
  final String? activeVehiclePlate;
  final List<RemoteLiveVehicle> remoteVehicles;
  final Map<String, List<LatLng>> remoteTracks;
  final void Function(LatLng)? onMapTap;
  final MapController? mapController;
  final double initialZoom;
  final bool showZoomControls;
  final bool followCurrentPosition;
  final String? topRightBadge;
  final String? bottomLeftBadge;

  const OsmRouteMap({
    super.key,
    this.waypoints = const [],
    this.plannedPolyline = const [],
    this.secondaryPolyline = const [],
    this.trackedPolyline = const [],
    this.tollStations = const [],
    this.highlightedTollIds = const {},
    this.currentPosition,
    this.activeVehiclePlate,
    this.remoteVehicles = const [],
    this.remoteTracks = const {},
    this.onMapTap,
    this.mapController,
    this.initialZoom = 11.0,
    this.showZoomControls = true,
    this.followCurrentPosition = false,
    this.topRightBadge,
    this.bottomLeftBadge,
  });

  /// Tính góc hướng di chuyển (radian theo chiều kim đồng hồ từ hướng Bắc = 0)
  /// dựa trên vết GPS đang chạy hoặc tuyến đường chỉ định.
  static double? computeHeadingRadians({
    required LatLng? currentPosition,
    List<LatLng> trackedPolyline = const [],
    List<LatLng> plannedPolyline = const [],
    List<Waypoint> waypoints = const [],
  }) {
    if (currentPosition == null) return null;
    const distance = Distance();

    // 1. Ưu tiên hướng của đoạn cuối trên vết GPS thực tế / mô phỏng
    if (trackedPolyline.length >= 2) {
      final tail = trackedPolyline.last;
      for (var i = trackedPolyline.length - 2; i >= 0; i--) {
        if (distance.as(LengthUnit.Meter, trackedPolyline[i], tail) >= 3.0) {
          return distance.bearing(trackedPolyline[i], tail) * math.pi / 180.0;
        }
      }
    }

    // 2. Nếu chưa có vết di chuyển, bám hướng đoạn tuyến chỉ định gần xe nhất
    if (plannedPolyline.length >= 2) {
      var bestDist = double.infinity;
      double? bestBearingDeg;
      for (var i = 0; i < plannedPolyline.length - 1; i++) {
        final a = plannedPolyline[i];
        final b = plannedPolyline[i + 1];
        if (distance.as(LengthUnit.Meter, a, b) < 3.0) continue;
        final mid = LatLng(
          (a.latitude + b.latitude) / 2,
          (a.longitude + b.longitude) / 2,
        );
        final d = distance.as(LengthUnit.Meter, currentPosition, mid);
        if (d < bestDist) {
          bestDist = d;
          bestBearingDeg = distance.bearing(a, b);
        }
      }
      if (bestBearingDeg != null) {
        return bestBearingDeg * math.pi / 180.0;
      }
    }

    // 3. Fallback theo hướng từ điểm xuất phát đến điểm tiếp theo
    if (waypoints.length >= 2 &&
        distance.as(LengthUnit.Meter, waypoints[0].latLng, waypoints[1].latLng) >=
            3.0) {
      return distance.bearing(waypoints[0].latLng, waypoints[1].latLng) *
          math.pi /
          180.0;
    }

    return null;
  }

  @override
  State<OsmRouteMap> createState() => _OsmRouteMapState();
}

class _OsmRouteMapState extends State<OsmRouteMap> {
  late final MapController _internalController;
  double _currentZoom = 11.0;
  bool _userPannedAway = false;
  double _lastHeadingRad = 0.0;

  MapController get _controller => widget.mapController ?? _internalController;

  static const List<Color> _remotePalette = [
    Color(0xFF0284C7),
    Color(0xFFEA580C),
    Color(0xFF9333EA),
    Color(0xFF0D9488),
  ];

  Color _remoteColorForTrip(String tripCode) {
    final idx = widget.remoteVehicles.indexWhere((v) => v.tripCode == tripCode);
    if (idx >= 0) return _remotePalette[idx % _remotePalette.length];
    return _remotePalette[tripCode.hashCode.abs() % _remotePalette.length];
  }

  @override
  void initState() {
    super.initState();
    _internalController = MapController();
    _currentZoom = widget.initialZoom;
    _updateHeading();
  }

  void _updateHeading() {
    final computed = OsmRouteMap.computeHeadingRadians(
      currentPosition: widget.currentPosition,
      trackedPolyline: widget.trackedPolyline,
      plannedPolyline: widget.plannedPolyline,
      waypoints: widget.waypoints,
    );
    if (computed != null) {
      _lastHeadingRad = computed;
    }
  }

  @override
  void didUpdateWidget(covariant OsmRouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    _updateHeading();
    final oldStart =
        oldWidget.waypoints.isNotEmpty ? oldWidget.waypoints.first.latLng : null;
    final newStart =
        widget.waypoints.isNotEmpty ? widget.waypoints.first.latLng : null;
    final tripChanged = oldStart != newStart;
    final followJustEnabled =
        widget.followCurrentPosition && !oldWidget.followCurrentPosition;
    if (tripChanged || followJustEnabled) {
      _userPannedAway = false;
    }

    final oldCenter = _centerFrom(oldWidget);
    final newCenter = _computeCenter();
    final movedFar = const Distance().as(
          LengthUnit.Kilometer,
          oldCenter,
          newCenter,
        ) >
        50.0;
    final currentMoved = widget.followCurrentPosition &&
        !_userPannedAway &&
        widget.currentPosition != null &&
        widget.currentPosition != oldWidget.currentPosition;

    if (tripChanged || movedFar || followJustEnabled || currentMoved) {
      final target = currentMoved || followJustEnabled
          ? (widget.currentPosition ?? newCenter)
          : newCenter;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _controller.move(target, _currentZoom);
        }
      });
    }
  }

  LatLng _centerFrom(OsmRouteMap w) {
    if (w.currentPosition != null) return w.currentPosition!;
    if (w.waypoints.isNotEmpty) return w.waypoints.first.latLng;
    if (w.plannedPolyline.isNotEmpty) return w.plannedPolyline.first;
    return AppConstants.defaultMapCenter;
  }

  LatLng _computeCenter() => _centerFrom(widget);

  void _recenterOnVehicle() {
    final pos = widget.currentPosition;
    if (pos == null) return;
    setState(() => _userPannedAway = false);
    _controller.move(pos, _currentZoom);
  }

  void _zoomBy(double delta) {
    final next = (_currentZoom + delta).clamp(5.0, 18.5);
    setState(() => _currentZoom = next);
    _controller.move(_controller.camera.center, next);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        FlutterMap(
          mapController: _controller,
          options: MapOptions(
            initialCenter: _computeCenter(),
            initialZoom: widget.initialZoom,
            maxZoom: 18.5,
            minZoom: 5.0,
            onPositionChanged: (camera, hasGesture) {
              _currentZoom = camera.zoom;
              if (hasGesture && widget.followCurrentPosition && !_userPannedAway) {
                setState(() => _userPannedAway = true);
              }
            },
            onTap: widget.onMapTap != null
                ? (_, latLng) => widget.onMapTap!(latLng)
                : null,
          ),
          children: [
            TileLayer(
              urlTemplate: AppConstants.osmTileUrl,
              userAgentPackageName: AppConstants.userAgentPackageName,
              maxNativeZoom: 19,
            ),
            // Vòng bán kính phát hiện trạm BOT (theo thiết kế màn hình 05)
            if (widget.tollStations.isNotEmpty)
              CircleLayer(
                circles: widget.tollStations.map((station) {
                  final isHighlighted = station.id != null &&
                      widget.highlightedTollIds.contains(station.id);
                  return CircleMarker(
                    point: station.latLng,
                    radius: AppConstants.tollDetectionRadiusMeters,
                    useRadiusInMeter: true,
                    color: (isHighlighted
                            ? AppTheme.accentAmber
                            : Colors.amber.shade400)
                        .withValues(alpha: isHighlighted ? 0.22 : 0.08),
                    borderColor: isHighlighted
                        ? const Color(0xFFB45309)
                        : Colors.amber.shade700.withValues(alpha: 0.45),
                    borderStrokeWidth: isHighlighted ? 1.8 : 1.0,
                  );
                }).toList(),
              ),
            PolylineLayer(
              polylines: [
                if (widget.secondaryPolyline.length >= 2)
                  Polyline(
                    points: widget.secondaryPolyline,
                    color: const Color(0xFF7D8E84),
                    strokeWidth: 4.0,
                    pattern: const StrokePattern.dotted(spacingFactor: 1.6),
                  ),
                if (widget.plannedPolyline.length >= 2)
                  Polyline(
                    points: widget.plannedPolyline,
                    color: AppTheme.forestDark.withValues(alpha: 0.38),
                    strokeWidth: 4.4,
                  ),
                if (widget.trackedPolyline.length >= 2) ...[
                  Polyline(
                    points: widget.trackedPolyline,
                    color: Colors.white,
                    strokeWidth: 8.6,
                  ),
                  Polyline(
                    points: widget.trackedPolyline,
                    color: const Color(0xFF16A34A),
                    strokeWidth: 5.4,
                  ),
                ],
                ...widget.remoteTracks.entries
                    .where((entry) => entry.value.length >= 2)
                    .expand(
                      (entry) => [
                        Polyline(
                          points: entry.value,
                          color: Colors.white,
                          strokeWidth: 7.6,
                        ),
                        Polyline(
                          points: entry.value,
                          color: _remoteColorForTrip(entry.key),
                          strokeWidth: 4.8,
                        ),
                      ],
                    ),
              ],
            ),
            MarkerLayer(
              markers: [
                // Trạm thu phí BOT
                ...widget.tollStations.map((station) {
                  final isHighlighted = station.id != null &&
                      widget.highlightedTollIds.contains(station.id);
                  return Marker(
                    point: station.latLng,
                    width: isHighlighted ? 96 : 36,
                    height: isHighlighted ? 34 : 36,
                    child: Tooltip(
                      message:
                          '${station.name} (${station.baseFeeVnd.round()}đ)',
                      child: isHighlighted
                          ? Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 5),
                              decoration: BoxDecoration(
                                color: AppTheme.amberBg,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                    color: const Color(0xFFD97706), width: 1.2),
                                boxShadow: const [
                                  BoxShadow(
                                      color: Colors.black12, blurRadius: 3),
                                ],
                              ),
                              child: const Center(
                                child: Text(
                                  'TRẠM BOT',
                                  style: TextStyle(
                                    color: AppTheme.amberText,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            )
                          : Container(
                              decoration: BoxDecoration(
                                color: AppTheme.amberBg,
                                shape: BoxShape.circle,
                                border: Border.all(
                                    color: const Color(0xFFD97706), width: 1.5),
                              ),
                              child: const Icon(
                                Icons.toll,
                                size: 17,
                                color: AppTheme.amberText,
                              ),
                            ),
                    ),
                  );
                }),

                // Các điểm giao hàng đánh số 1, 2, 3... theo thiết kế Figma
                ...widget.waypoints.asMap().entries.map((entry) {
                  final index = entry.key;
                  final wp = entry.value;
                  return Marker(
                    point: wp.latLng,
                    width: 30,
                    height: 30,
                    child: Tooltip(
                      message: '${index + 1}. ${wp.name}',
                      child: Container(
                        decoration: BoxDecoration(
                          color: wp.isCompleted
                              ? AppTheme.softGreenText
                              : AppTheme.forestDark,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2.2),
                          boxShadow: const [
                            BoxShadow(color: Colors.black26, blurRadius: 4),
                          ],
                        ),
                        child: Center(
                          child: Text(
                            '${index + 1}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }),

                // Các xe đồng bộ trực tuyến từ MySQL (tài xế khác)
                ...widget.remoteVehicles.map((rv) {
                  const rvWidth = 178.0;
                  const rvHeight = 36.0;
                  final rvColor = _remoteColorForTrip(rv.tripCode);
                  return Marker(
                    point: rv.position,
                    width: rvWidth,
                    height: rvHeight,
                    // Đặt tâm icon tròn 28x28 (tại left=14, top=18) khớp đúng tọa độ trên đường
                    alignment: Marker.computePixelAlignment(
                      width: rvWidth,
                      height: rvHeight,
                      left: 14.0,
                      top: rvHeight / 2,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: rvColor,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.2),
                            boxShadow: const [
                              BoxShadow(color: Colors.black26, blurRadius: 5),
                            ],
                          ),
                          child: const Icon(
                            Icons.local_shipping_rounded,
                            color: Colors.white,
                            size: 14,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 4),
                          decoration: BoxDecoration(
                            color: rvColor,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: Colors.white.withValues(alpha: 0.75),
                                width: 1),
                          ),
                          child: Text(
                            '${rv.vehiclePlate} · ${rv.speedKmh.toStringAsFixed(0)} km/h',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),

                // Vị trí xe / tài xế hiện tại + nhãn biển số (màn hình 05)
                if (widget.currentPosition != null)
                  Marker(
                    point: widget.currentPosition!,
                    width: widget.activeVehiclePlate != null ? 150.0 : 28.0,
                    height: 34.0,
                    // Đặt tâm mũi tên tròn 28x28 khớp chính xác vào tọa độ đường đi
                    alignment: widget.activeVehiclePlate != null
                        ? Marker.computePixelAlignment(
                            width: 150.0,
                            height: 34.0,
                            left: 14.0,
                            top: 17.0,
                          )
                        : Alignment.center,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: AppTheme.softGreenText,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.5),
                            boxShadow: const [
                              BoxShadow(color: Colors.black26, blurRadius: 5),
                            ],
                          ),
                          child: Transform.rotate(
                            angle: _lastHeadingRad,
                            child: const Icon(
                              Icons.navigation_rounded,
                              color: Colors.white,
                              size: 14,
                            ),
                          ),
                        ),
                        if (widget.activeVehiclePlate != null) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 5),
                              decoration: BoxDecoration(
                                color: AppTheme.forestDark,
                                borderRadius: BorderRadius.circular(8),
                                boxShadow: const [
                                  BoxShadow(
                                      color: Colors.black26, blurRadius: 4),
                                ],
                              ),
                              child: Text(
                                widget.activeVehiclePlate!,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),

        // Chip chú thích góc trên phải ("SƠ ĐỒ TUYẾN")
        if (widget.topRightBadge != null)
          Positioned(
            top: 10,
            right: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                boxShadow: const [
                  BoxShadow(color: Colors.black12, blurRadius: 4),
                ],
              ),
              child: Text(
                widget.topRightBadge!,
                style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
            ),
          ),

        // Chip tham chiếu góc dưới trái ("QL 1A" / OSM)
        if (widget.bottomLeftBadge != null)
          Positioned(
            bottom: 10,
            left: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                boxShadow: const [
                  BoxShadow(color: Colors.black12, blurRadius: 4),
                ],
              ),
              child: Text(
                widget.bottomLeftBadge!,
                style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
            ),
          ),

        // Nút tâm xe & + / - zoom góc dưới phải (theo màn hình 05)
        if (widget.showZoomControls)
          Positioned(
            bottom: 10,
            right: 10,
            child: Column(
              children: [
                if (widget.currentPosition != null) ...[
                  Material(
                    color: _userPannedAway || !widget.followCurrentPosition
                        ? Colors.white
                        : AppTheme.forestDark,
                    borderRadius: BorderRadius.circular(8),
                    elevation: 2,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: _recenterOnVehicle,
                      child: SizedBox(
                        width: 28,
                        height: 28,
                        child: Icon(
                          Icons.my_location_rounded,
                          size: 16,
                          color: _userPannedAway || !widget.followCurrentPosition
                              ? AppTheme.textPrimary
                              : Colors.white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                _MapZoomButton(label: '+', onTap: () => _zoomBy(1.0)),
                const SizedBox(height: 6),
                _MapZoomButton(label: '−', onTap: () => _zoomBy(-1.0)),
              ],
            ),
          ),
      ],
    );
  }
}

class _MapZoomButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _MapZoomButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
      elevation: 2,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: SizedBox(
          width: 28,
          height: 28,
          child: Center(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
