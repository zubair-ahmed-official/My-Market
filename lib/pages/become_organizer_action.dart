import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'add_market_page.dart';

/// AppBar action that:
/// 1) Shows a confirmation dialog
/// 2) On "Request", writes an organizer request
/// 3) Redirects to AddMarketPage so the user can submit a market (a separate pending)
class BecomeOrganizerAction extends StatelessWidget {
  const BecomeOrganizerAction({super.key, this.color = const Color(0xFF8BC34A)});
  final Color color;

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return const SizedBox.shrink();

    final userRef = FirebaseFirestore.instance.collection('users').doc(uid);

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: userRef.snapshots(),
      builder: (context, snap) {
        final data = snap.data?.data() ?? {};
        final roles = data['roles'];
        final isOrganizer = (roles is String && roles == 'organizer') ||
            (roles is List && roles.contains('organizer'));
        final isAdmin = (roles is String && roles == 'admin') ||
            (roles is List && roles.contains('admin'));

        // Hide if already organizer/admin
        if (isOrganizer || isAdmin) return const SizedBox.shrink();

        // If there's already a pending request, hide the action (keeps UI clean).
        final requested = (data['organizerRequested'] as bool?) ?? false;
        if (requested) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.only(right: 4),
          child: TextButton(
            style: TextButton.styleFrom(foregroundColor: color),
            child: const Text('Become Organizer'),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Request organizer access?'),
                  content: const Text(
                    'We will send an organizer request to the admin for review.\n'
                        'After requesting, you’ll add your first market (a separate pending).',
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Request')),
                  ],
                ),
              );
              if (ok != true) return;

              try {
                await userRef.set({
                  'organizerRequested': true,
                  'organizerRequestedAt': FieldValue.serverTimestamp(),
                }, SetOptions(merge: true));

                if (!context.mounted) return;
                // Redirect to Add Market so the user files a separate pending submission.
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AddMarketPage()),
                );
              } on FirebaseException catch (e) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Could not submit request: ${e.message ?? e.code}')),
                );
              }
            },
          ),
        );
      },
    );
  }
}
