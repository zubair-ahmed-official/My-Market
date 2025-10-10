import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';        // Clipboard
import 'package:url_launcher/url_launcher.dart';

import 'update_profile_page.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final Color _brand = const Color(0xFF8BC34A);

  Future<void> _logout() async {
    try {
      await FirebaseAuth.instance.signOut();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Signed out')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Logout failed: $e')));
    }
  }

  void _openUpdateProfile() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const UpdateProfilePage()),
    );
  }

  void _showAboutUs() {
    showAboutDialog(
      context: context,
      applicationName: 'MyMarket',
      applicationVersion: '1.0.0',
      applicationIcon: const Icon(Icons.store, size: 32),
      children: const [
        SizedBox(height: 8),
        Text(
          'MyMarket helps you discover local markets, fairs, and groceries. '
              'Browse featured places, see what is open now, and save your favorites.',
        ),
      ],
    );
  }

  /// CONTACT US POPUP
  Future<void> _contactUs() async {
    const phone = '+61405648845';
    const email = 'info@mymarket.com';
    const address = '56 Alexander Street, Sandy Bay, Tasmania';

    Future<void> copy(String text) async {
      await Clipboard.setData(ClipboardData(text: text));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Copied to clipboard')));
    }

    Future<void> call() async {
      final uri = Uri(scheme: 'tel', path: phone);
      if (await canLaunchUrl(uri)) await launchUrl(uri);
    }

    Future<void> sendMail() async {
      final uri = Uri(
        scheme: 'mailto',
        path: email,
        queryParameters: {'subject': 'MyMarket – Inquiry'},
      );
      if (await canLaunchUrl(uri)) await launchUrl(uri);
    }

    Future<void> openMaps() async {
      // Google Maps web fallback works on every platform
      final uri = Uri.https('www.google.com', '/maps/search/', {
        'api': '1',
        'query': address,
      });
      if (await canLaunchUrl(uri)) await launchUrl(uri, mode: LaunchMode.externalApplication);
    }

    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Contact Us'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              dense: true,
              leading: const Icon(Icons.phone),
              title: const Text(phone),
              onTap: call,
              trailing: IconButton(
                icon: const Icon(Icons.copy),
                tooltip: 'Copy',
                onPressed: () => copy(phone),
              ),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.email),
              title: const Text(email),
              onTap: sendMail,
              trailing: IconButton(
                icon: const Icon(Icons.copy),
                tooltip: 'Copy',
                onPressed: () => copy(email),
              ),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.place),
              title: const Text(address),
              onTap: openMaps,
              trailing: IconButton(
                icon: const Icon(Icons.map),
                tooltip: 'Open in Maps',
                onPressed: openMaps,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _userAvatar(User? u) {
    final url = u?.photoURL;
    if (url == null || url.trim().isEmpty) {
      return CircleAvatar(
        radius: 28,
        backgroundColor: _brand.withOpacity(.15),
        child: const Icon(Icons.person, size: 32, color: Colors.black87),
      );
    }
    return CircleAvatar(
      radius: 28,
      backgroundImage: NetworkImage(url),
      backgroundColor: _brand.withOpacity(.15),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          Text(
            'Settings',
            style: TextStyle(
              color: _brand,
              fontWeight: FontWeight.w800,
              fontSize: 22,
            ),
          ),
          const SizedBox(height: 16),

          // User header card (updates live with userChanges)
          StreamBuilder<User?>(
            stream: FirebaseAuth.instance.userChanges(),
            builder: (context, snap) {
              final user = snap.data ?? FirebaseAuth.instance.currentUser;
              final name = user?.displayName?.trim();
              final email = user?.email ?? 'unknown';

              return _card(
                child: Row(
                  children: [
                    _userAvatar(user),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (name == null || name.isEmpty) ? 'User' : name,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            email,
                            style: const TextStyle(
                              fontSize: 14,
                              color: Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: 12),

          // Update Profile
          _card(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.edit, color: _brand),
              title: const Text(
                'Update Profile',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: _openUpdateProfile,
            ),
          ),
          const SizedBox(height: 12),

          // About Us
          _card(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.info, color: _brand),
              title: const Text(
                'About Us',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: _showAboutUs,
            ),
          ),
          const SizedBox(height: 12),

          // Contact Us (POPUP)
          _card(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.mail, color: _brand),
              title: const Text(
                'Contact Us',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: _contactUs,
            ),
          ),

          const SizedBox(height: 24),

          // Logout
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _logout,
              style: ElevatedButton.styleFrom(
                backgroundColor: _brand,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Log Out',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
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
