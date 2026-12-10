import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../core/constants/app_constants.dart';
import '../models/toll_station.dart';
import '../models/waypoint.dart';

class OsmRouteMap extends StatelessWidget {
  final List<Waypoint> waypoints;
  final List<LatLng> plannedPolyline;
  final List<LatLng> secondaryPolyline;
  final List<LatLng> trackedPolyline;
  final List<TollStation> tollStations;
  final Set<int> highlightedTollIds;
  final LatLng? currentPosition;
  final void Function(LatLng)? onMapTap;
  final MapController? mapController;
  final double initialZoom;

  const OsmRouteMap({
    super.key,
    this.waypoints = const [],
    this.plannedPolyline = const [],
    this.secondaryPolyline = const [],
    this.trackedPolyline = const [],
    this.tollStations = const [],
    this.highlightedTollIds = const {},
    this.currentPosition,
    this.onMapTap,
    this.mapController,
    this.initialZoom = 11.0,
  });

  LatLng _computeCenter() {
    if (currentPosition != null) return currentPosition!;
    if (waypoints.isNotEmpty) return waypoints.first.latLng;
    if (plannedPolyline.isNotEmpty) return plannedPolyline.first;
    return AppConstants.defaultMapCenter;
  }

  @override
  Widget build(BuildContext context) {
    return FlutterMap(
      mapController: mapController,
      options: MapOptions(
        initialCenter: _computeCenter(),
        initialZoom: initialZoom,
        maxZoom: 18.5,
        minZoom: 5.0,
        onTap: onMapTap != null ? (_, latLng) => onMapTap!(latLng) : null,
      ),
      children: [
        TileLayer(
          urlTemplate: AppConstants.osmTileUrl,
          userAgentPackageName: AppConstants.userAgentPackageName,
          maxNativeZoom: 19,
        ),
        PolylineLayer(
          polylines: [
            if (secondaryPolyline.length >= 2)
              Polyline(
                points: secondaryPolyline,
                color: Colors.grey.shade600,
                strokeWidth: 4.0,
                pattern: const StrokePattern.dotted(),
              ),
            if (plannedPolyline.length >= 2)
              Polyline(
                points: plannedPolyline,
                color: const Color(0xFF0F4C81),
                strokeWidth: 4.5,
              ),
            if (trackedPolyline.length >= 2)
              Polyline(
                points: trackedPolyline,
                color: const Color(0xFF16A34A),
                strokeWidth: 5.0,
              ),
          ],
        ),
        MarkerLayer(
          markers: [
            // Trạm thu phí
            ...tollStations.map((station) {
              final isHighlighted =
                  station.id != null && highlightedTollIds.contains(station.id);
              return Marker(
                point: station.latLng,
                width: 36,
                height: 36,
                child: Tooltip(
                  message: '${station.name} (${station.baseFeeVnd.round()}đ)',
                  child: Container(
                    decoration: BoxDecoration(
                      color: isHighlighted
                          ? Colors.orange.shade700
                          : Colors.amber.shade100,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isHighlighted ? Colors.white : Colors.orange,
                        width: 2,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black26,
                          blurRadius: 3,
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.toll,
                      size: 18,
                      color: isHighlighted ? Colors.white : Colors.orange.shade900,
                    ),
                  ),
                ),
              );
            }),

            // Điểm giao hàng (Waypoints)
            ...waypoints.asMap().entries.map((entry) {
              final index = entry.key;
              final wp = entry.value;
              final isStart = index == 0;
              final markerColor = isStart
                  ? Colors.teal.shade700
                  : (wp.isCompleted ? Colors.green.shade700 : Colors.red.shade600);
              return Marker(
                point: wp.latLng,
                width: 40,
                height: 44,
                alignment: Alignment.topCenter,
                child: Tooltip(
                  message: '${index + 1}. ${wp.name}',
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: markerColor,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                        child: Text(
                          isStart ? 'XP' : '${index + 1}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.location_on,
                        color: markerColor,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              );
            }),

            // Vị trí xe / người dùng hiện tại
            if (currentPosition != null)
              Marker(
                point: currentPosition!,
                width: 42,
                height: 42,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.blue.shade600,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black38,
                        blurRadius: 6,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.local_shipping,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
