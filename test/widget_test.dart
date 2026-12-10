import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:fleet_delivery_app/widgets/osm_route_map.dart';
import 'package:fleet_delivery_app/widgets/stat_summary_card.dart';
import 'package:fleet_delivery_app/widgets/status_badge.dart';

void main() {
  testWidgets('Hiển thị thẻ thống kê và huy hiệu trạng thái', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              StatSummaryCard(
                title: 'Tổng chi phí xăng',
                value: '170.000 đ',
                subtitle: '100.0 km',
                icon: Icons.local_gas_station,
                color: Colors.deepOrange,
              ),
              StatusBadge(label: 'Sẵn sàng', color: Colors.green),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Tổng chi phí xăng'), findsOneWidget);
    expect(find.text('170.000 đ'), findsOneWidget);
    expect(find.text('Sẵn sàng'), findsOneWidget);
  });

  test('OsmRouteMap.computeHeadingRadians xoay mũi tên theo hướng vết đi', () {
    // Đi về hướng Đông (~ +pi/2 rad)
    final eastRad = OsmRouteMap.computeHeadingRadians(
      currentPosition: const LatLng(10.7769, 106.7109),
      trackedPolyline: const [
        LatLng(10.7769, 106.7009),
        LatLng(10.7769, 106.7109),
      ],
    );
    expect(eastRad, isNotNull);
    expect(eastRad!, closeTo(math.pi / 2, 0.05));

    // Khi chưa có vết đi, fallback bám theo tuyến đường chỉ định về hướng Nam (~ pi rad)
    final southRad = OsmRouteMap.computeHeadingRadians(
      currentPosition: const LatLng(10.7769, 106.7009),
      plannedPolyline: const [
        LatLng(10.7769, 106.7009),
        LatLng(10.7669, 106.7009),
      ],
    );
    expect(southRad, isNotNull);
    expect(southRad!.abs(), closeTo(math.pi, 0.05));
  });
}
