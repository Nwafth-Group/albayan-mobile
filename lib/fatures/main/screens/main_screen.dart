// ============================================
// FILE: lib/fatures/main/screens/main_screen.dart
// ============================================

import 'dart:async';

import 'package:albayan/fatures/cart/data/models/cart_model.dart';
import 'package:albayan/fatures/cart/screens/cart_screen.dart';
import 'package:albayan/fatures/cart/utils/cart_events.dart';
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

  int _cartItemCount = 0;
  StreamSubscription<CartModel>? _cartSub;

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.initialIndex;
    // The Cart tab (always alive in the IndexedStack) fetches the cart on
    // start and after every change; the badge just follows those results.
    _cartSub = CartEvents.carts.listen((cart) {
      if (mounted) setState(() => _cartItemCount = cart.itemsCount);
    });
  }

  @override
  void dispose() {
    _cartSub?.cancel();
    super.dispose();
  }

  late final List<Widget> _screens = [
    const HomeScreen(),
    const LibraryScreen(),
    const SearchScreen(),
    const CartScreen(),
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
          cartBadgeCount: _cartItemCount,
        ),
      ),
    );
  }
}
