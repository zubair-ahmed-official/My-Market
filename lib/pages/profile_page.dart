import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../main.dart'; // for LoginPage (to return after logout)

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final Color _brand = const Color(0xFF8BC34A);

  bool _locEnabled = true;       // simple UI state; wire to real settings as needed
  bool _notifEnabled = false;    // simple UI state

  User? get _user => FirebaseAuth.instance.currentUser;

  Future<void> _toggleLocation(bool v) async {
    setState(() => _locEnabled = v);
    if (v) {
      // Ask for permission when toggled ON
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        await Geolocator.requestPermission();
      } else if (perm == LocationPermission.deniedForever) {
        // Guide user to settings if permanently denied
        // ignore: use_build_context_synchronously
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enable location in system settings.')),
        );
        await Geolocator.openAppSettings();
      }
    }
  }

  void _toggleNotifications(bool v) {
    setState(() => _notifEnabled = v);
    // TODO: integrate with Firebase Cloud Messaging (FCM) / local notifications
  }

  Future<void> _logout() async {
    try {
      await FirebaseAuth.instance.signOut();
      if (!mounted) return;
      // Clear the stack and go to Login
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginPage()),
            (_) => false,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Logout failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = _user?.displayName ?? 'John Doe';
    final email = _user?.email ?? 'john@example.com';

    return Scaffold(
      backgroundColor: Colors.white,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          // "Settings" title
          Text(
            'Settings',
            style: TextStyle(
              color: _brand,
              fontWeight: FontWeight.w800,
              fontSize: 22,
            ),
          ),
          const SizedBox(height: 16),

          // User card
          _card(
            child: Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: _brand.withOpacity(.15),
                  child: const Icon(Icons.person, size: 32, color: Colors.black87),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name,
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text(email,
                          style: const TextStyle(
                              fontSize: 14, color: Colors.black54)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Location permissions
          _card(
            child: Row(
              children: [
                const Expanded(
                  child: Text('Location Permissions',
                      style:
                      TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                ),
                Switch(
                  value: _locEnabled,
                  activeColor: _brand,
                  onChanged: _toggleLocation,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Notification preferences
          _card(
            child: Row(
              children: [
                const Expanded(
                  child: Text('Notification Preferences',
                      style:
                      TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                ),
                Switch(
                  value: _notifEnabled,
                  activeColor: _brand,
                  onChanged: _toggleNotifications,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Privacy settings (placeholder)
          _card(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Privacy Settings',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Privacy Settings tapped')),
                );
              },
            ),
          ),

          const SizedBox(height: 24),

          // Logout button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _logout,
              style: ElevatedButton.styleFrom(
                backgroundColor: _brand,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Log Out',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border.all(color: _brand.withOpacity(.4)),
        borderRadius: BorderRadius.circular(12),
        color: Colors.white,
        boxShadow: const [BoxShadow(color: Color(0x11000000), blurRadius: 6)],
      ),
      child: child,
    );
  }
}
