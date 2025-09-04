import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'front_page.dart'; // your map page
// (Create simple placeholders if you don't have these yet.)
// import 'home_page.dart';
// import 'profile_page.dart';

class RootNav extends StatefulWidget {
  const RootNav({super.key});

  @override
  State<RootNav> createState() => _RootNavState();
}

class _RootNavState extends State<RootNav> {
  // Order matches your design: Home (left), Map (center), Profile (right)
  int _index = 1; // start on Map
  final _pages = const [
    //HomePage(),
    FrontPage(),
    FrontPage(),
    // your existing map page
    //ProfilePage(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Body keeps state per tab
      body: IndexedStack(index: _index, children: _pages),

      // Always-visible bottom nav
      bottomNavigationBar: SafeArea(
        top: false,
        child: BottomNavigationBar(
          currentIndex: _index,
          onTap: (i) => setState(() => _index = i),
          backgroundColor: const Color(0xFF8BC34A), // green like the mock
          selectedItemColor: Colors.white,
          unselectedItemColor: Colors.white70,
          showSelectedLabels: false,
          showUnselectedLabels: false,
          type: BottomNavigationBarType.fixed,
          items: const [
            BottomNavigationBarItem(icon: Icon(Icons.home_rounded), label: 'Home'),
            BottomNavigationBarItem(icon: Icon(Icons.place_rounded), label: 'Map'),
            BottomNavigationBarItem(icon: Icon(Icons.person_rounded), label: 'Profile'),
          ],
        ),
      ),
    );
  }
}
