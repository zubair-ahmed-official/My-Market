// lib/pages/root_nav.dart
import 'dart:async';
import 'package:flutter/material.dart';

import 'home_page.dart';
import 'front_page.dart';
import 'profile_page.dart';
import 'market_listings_page.dart';
import 'notifications_page.dart';
import 'saved_markets_page.dart';
import 'add_market_page.dart';
import 'admin_panel_page.dart';
import 'my_market_page.dart'; // ✅ NEW

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../data/app_user.dart';

class RootNav extends StatefulWidget {
  const RootNav({super.key});

  @override
  State<RootNav> createState() => _RootNavState();
}

class _RootNavState extends State<RootNav> {
  int _currentIndex = 0;
  final Color _brand = const Color(0xFF8BC34A);

  AppUser? _user;             // holds the current user's profile (+ roles)
  bool _loadingUser = true;   // guard while fetching role(s)
  StreamSubscription<User?>? _authSub; // watch login/logout and refresh

  // Tab pages (body only)
  final List<Widget> _pages = const [
    HomePage(),
    FrontPage(),
    ProfilePage(),
  ];

  @override
  void initState() {
    super.initState();
    // Reload user profile any time auth state changes
    _authSub = FirebaseAuth.instance.authStateChanges().listen((_) => _loadUser());
    _loadUser();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  Future<void> _loadUser() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      if (!mounted) return;
      setState(() {
        _user = null;
        _loadingUser = false;
      });
      return;
    }

    try {
      final snap =
      await FirebaseFirestore.instance.collection('users').doc(uid).get();
      if (!mounted) return;
      setState(() {
        _user = snap.exists ? AppUser.fromDoc(snap) : null;
        _loadingUser = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _user = null;
        _loadingUser = false;
      });
    }
  }

  // ---- Role helpers (supports roles: List<String> or String) ----
  bool get _isAdmin {
    if (_loadingUser || _user == null) return false;
    final r = _user!.roles;
    if (r is List) return r.contains('admin');
    if (r is String) return r == 'admin';
    return false;
  }

  bool get _isOrganizer {
    if (_loadingUser || _user == null) return false;
    final r = _user!.roles;
    if (r is List) return r.contains('organizer');
    if (r is String) return r == 'organizer';
    return false;
  }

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
                Navigator.pop(context);
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const NotificationsPage()),
                );
              },
            ),

            // --- Organizers-only options ---
            if (!_loadingUser && _isOrganizer) ...[
              ListTile(
                leading: const Icon(Icons.store_mall_directory),
                title: const Text('My Market'),                 // ✅ NEW
                subtitle: const Text('View & manage your markets'),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => MyMarketPage()),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.add_business),
                title: const Text('Add Market'),
                subtitle: const Text('Submissions go to admin for approval'),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AddMarketPage()),
                  );
                },
              ),
            ],

            // --- Admin-only option ---
            if (!_loadingUser && _isAdmin)
              ListTile(
                leading: const Icon(Icons.verified_user),
                title: const Text('Admin Panel'),
                subtitle: const Text('Approve or reject market submissions'),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AdminPanelPage()),
                  );
                },
              ),

            if (_loadingUser)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Row(
                  children: [
                    SizedBox(
                      width: 16, height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 8),
                    Text('Loading…'),
                  ],
                ),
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
            Text(
              'My',
              style: TextStyle(
                color: _brand,
                fontWeight: FontWeight.w800,
                fontSize: 24,
              ),
            ),
            Text(
              'Market',
              style: TextStyle(
                color: _brand,
                fontWeight: FontWeight.w800,
                fontSize: 24,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.menu_rounded,
                size: 28, color: Color(0xFF6FB23A)),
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
