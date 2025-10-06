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
import 'become_organizer_action.dart';
import 'admin_users_roles_page.dart'; // ✅ NEW: admin users/roles page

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
  bool _organizerRequested = false; // track pending request for menu item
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
        _organizerRequested = false;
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
        _organizerRequested =
            (snap.data()?['organizerRequested'] as bool?) ?? false;
        _loadingUser = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _user = null;
        _organizerRequested = false;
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

  // Submit organizer request: show popup -> write request -> go to AddMarketPage
  Future<void> _requestOrganizer() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Become an organizer?'),
        content: const Text(
          'Organizers can create and manage markets.\n'
              'We will send your request to an admin for review.\n'
              'After this, you will add your first market (a separate pending).',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Request')),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'organizerRequested': true,
        'organizerRequestedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!mounted) return;
      setState(() => _organizerRequested = true);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Organizer request sent. Now add your market.')),
      );

      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const AddMarketPage()),
      );
    } on FirebaseException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not submit request: ${e.message ?? e.code}')),
      );
    }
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

            // Become Organizer option for regular users (not admin/organizer) — only when no pending request
            if (!_loadingUser && !_isOrganizer && !_isAdmin && !_organizerRequested) ...[
              ListTile(
                leading: Icon(Icons.workspace_premium_outlined, color: _brand),
                title: const Text('Become Organizer'),
                onTap: () async {
                  Navigator.pop(context);
                  await _requestOrganizer();
                },
              ),
            ],

            // --- Organizers-only options ---
            if (!_loadingUser && _isOrganizer) ...[
              ListTile(
                leading: const Icon(Icons.store_mall_directory),
                title: const Text('My Market'),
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

            // --- Admin-only options ---
            if (!_loadingUser && _isAdmin) ...[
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
              // ✅ NEW: Users & Roles management (admin only)
              ListTile(
                leading: const Icon(Icons.group),
                title: const Text('Manage Users & Roles'),
                subtitle: const Text('Promote/revoke organizer, remove users'),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AdminUsersRolesPage()),
                  );
                },
              ),
            ],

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
          const BecomeOrganizerAction(),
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
