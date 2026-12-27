// ============================================
// FILE: lib/fatures/main/screens/main_screen.dart
// ============================================

import 'package:albayan/fatures/home/screens/home_screen.dart';
import 'package:albayan/fatures/library/screens/library_screen.dart';
import 'package:albayan/fatures/search/screens/search_screen.dart';
import 'package:albayan/fatures/settings/screens/settings_screen.dart';
import 'package:albayan/utils/constants.dart';
import 'package:albayan/widgets/main_bottom_nav_bar.dart';
import 'package:flutter/material.dart';

class MainScreen extends StatefulWidget {
  final int initialIndex;

  const MainScreen({Key? key, this.initialIndex = 0}) : super(key: key);

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  late int _selectedIndex;

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.initialIndex;
  }

  late final List<Widget> _screens = [
    const HomeScreen(),
    const LibraryScreen(),
    // No Cart tab: items are bought one at a time ("Buy now").
    const SearchScreen(),
    // The Settings tab's back arrow returns to Home.
    SettingsScreen(onBack: () => _onTabTapped(0)),
  ];

  void _onTabTapped(int index) {
    if (_selectedIndex == index) return;
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    // Android back on another tab returns to Home before leaving the app.
    return PopScope(
      canPop: _selectedIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onTabTapped(0);
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        // The nav bar floats over the tab content instead of reserving an
        // opaque strip; tabs get its height as bottom MediaQuery padding.
        extendBody: true,
        body: IndexedStack(index: _selectedIndex, children: _screens),
        bottomNavigationBar: MainBottomNavBar(
          selectedIndex: _selectedIndex,
          onTap: _onTabTapped,
        ),
      ),
    );
  }
}
