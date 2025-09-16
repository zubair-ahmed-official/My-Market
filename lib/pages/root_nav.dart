import 'package:flutter/material.dart';
import 'package:my_market/pages/profile_page.dart';
import 'package:my_market/pages/saved_markets_page.dart';
import 'add_market_page.dart';
import 'home_page.dart';
import 'front_page.dart';
import 'market_listings_page.dart';
import 'notifications_page.dart';

class RootNav extends StatefulWidget {
  const RootNav({super.key});

  @override
  State<RootNav> createState() => _RootNavState();
}

class _RootNavState extends State<RootNav> {
  int _currentIndex = 0;
  final Color _brand = const Color(0xFF8BC34A);

  // Pages (no Scaffold inside, only the body part)
  final List<Widget> _pages = const [
    HomePage(),
    FrontPage(),
    ProfilePage(),
  ];

  void _openMenu() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.store),
              title: const Text('Market Listings'),
              onTap: () {
                Navigator.pop(context);
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const MarketListingsPage()),
                );
                // setState(() => _currentIndex = 2); // go to listings tab
              },
            ),
            ListTile(
              leading: const Icon(Icons.bookmark),
              title: const Text('Saved Places'),
              onTap: () {
                Navigator.pop(context);
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SavedMarketsPage()),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.notifications),
              title: const Text('Notifications'),
              onTap: () {
                Navigator.pop(context); // close the menu
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const NotificationsPage()),
                );
              },
            ),

            ListTile(
              leading: const Icon(Icons.settings),
              title: const Text('Add Market'),
              onTap: () {
                Navigator.pop(context); // close the menu
                Navigator.push(context, MaterialPageRoute(builder: (_) => const AddMarketPage()));
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Row(
          children: [
            Text('My', style: TextStyle(color: _brand, fontWeight: FontWeight.w800, fontSize: 24)),
            Text('Market', style: TextStyle(color: _brand, fontWeight: FontWeight.w800, fontSize: 24)),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.menu_rounded, size: 28, color: Color(0xFF6FB23A)),
            onPressed: _openMenu,
          ),
        ],
      ),
      body: _pages[_currentIndex],
      bottomNavigationBar: BottomNavigationBar(
        backgroundColor: Colors.lightGreen,
        currentIndex: _currentIndex,
        selectedItemColor: Colors.white,
        onTap: (index) => setState(() => _currentIndex = index),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: "Home"),
          BottomNavigationBarItem(icon: Icon(Icons.location_on), label: "Map"),
          BottomNavigationBarItem(icon: Icon(Icons.person), label: "Profile"),
        ],
      ),
    );
  }
}
