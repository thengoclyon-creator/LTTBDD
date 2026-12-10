import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
