import 'package:flutter/material.dart';

import '../widgets/fleet_bottom_nav.dart';
import 'analytics/analytics_screen.dart';
import 'dashboard/dashboard_screen.dart';
import 'fleet/fleet_management_screen.dart';
import 'map/gps_map_screen.dart';
import 'trips/trips_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;
  int? _focusedTripId;

  void _navigateToTab(int index, {int? tripId}) {
    setState(() {
      _selectedIndex = index;
      if (tripId != null) {
        _focusedTripId = tripId;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardScreen(
        onNavigateTab: (index) => _navigateToTab(index),
        onOpenTripMap: (tripId) => _navigateToTab(1, tripId: tripId),
      ),
      GpsMapScreen(focusedTripId: _focusedTripId),
      TripsScreen(
        onNavigateTab: (index) => _navigateToTab(index),
        onOpenTripMap: (tripId) => _navigateToTab(1, tripId: tripId),
      ),
      const FleetManagementScreen(),
      const AnalyticsScreen(),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: pages,
      ),
      bottomNavigationBar: FleetBottomNav(
        selectedIndex: _selectedIndex,
        onSelect: (index) => _navigateToTab(index),
      ),
    );
  }
}
