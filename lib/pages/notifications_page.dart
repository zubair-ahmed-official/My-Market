import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../data/market.dart';
import 'market_details_page.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  final Color _brand = const Color(0xFF8BC34A);

  bool _noOrderFallback = false; // for index-missing fallback

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('Notifications',
            style: TextStyle(fontWeight: FontWeight.w800, color: _brand)),
      ),
      body: uid == null
          ? const _EmptyView(message: 'Please sign in to view notifications.')
          : FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        future: FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .get(),
        builder: (context, userSnap) {
          if (userSnap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!userSnap.hasData) {
            return const _EmptyView(message: 'Profile not found.');
          }

          final data = userSnap.data!.data() ?? {};
          final roles = data['roles'];
          final isAdmin = (roles is List && roles.contains('admin')) ||
              (roles is String && roles == 'admin');

          // Build query depending on role
          Query<Map<String, dynamic>> q;
          if (isAdmin) {
            q = FirebaseFirestore.instance
                .collection('notifications')
                .where('audience', isEqualTo: 'admin');
            if (!_noOrderFallback) {
              q = q.orderBy('createdAt', descending: true); // needs composite index
            }
          } else {
            q = FirebaseFirestore.instance
                .collection('users')
                .doc(uid)
                .collection('notifications');
            if (!_noOrderFallback) {
              q = q.orderBy('createdAt', descending: true);
            }
          }

          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: q.snapshots(),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError) {
                final err = snap.error.toString();
                final needsIndex =
                    err.contains('failed-precondition') ||
                        err.contains('requires an index');
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Could not load notifications.',
                          style: TextStyle(
                              color: _brand,
                              fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      Text(err,
                          maxLines: 10,
                          overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 12),
                      if (needsIndex)
                        ElevatedButton(
                          onPressed: () => setState(
                                  () => _noOrderFallback = true),
                          child: const Text(
                              'Try again without ordering (temporary)'),
                        ),
                    ],
                  ),
                );
              }

              final docs = snap.data?.docs ?? const [];
              if (docs.isEmpty) {
                return const _EmptyView(message: 'No notifications yet.');
              }

              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                itemCount: docs.length,
                separatorBuilder: (_, __) =>
                const SizedBox(height: 12),
                itemBuilder: (_, i) {
                  final ref = docs[i].reference;
                  final n = _NoticeDoc.from(docs[i].data(), ref.id);

                  return Dismissible(
                    key: ValueKey(ref.id),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding:
                      const EdgeInsets.symmetric(horizontal: 16),
                      color: Colors.redAccent,
                      child:
                      const Icon(Icons.delete, color: Colors.white),
                    ),
                    confirmDismiss: (_) async {
                      // mark read then delete
                      try {
                        await ref.update({'read': true});
                      } catch (_) {}
                      await ref.delete();
                      return true;
                    },
                    child: _NotificationCard(
                      notice: n,
                      accent: _brand,
                      onTap: () async {
                        // mark read
                        try {
                          await ref.update({'read': true});
                        } catch (_) {}
                        // open market details if present
                        if (n.marketId != null) {
                          try {
                            final mSnap = await FirebaseFirestore
                                .instance
                                .collection('markets')
                                .doc(n.marketId)
                                .get();
                            if (!mSnap.exists) {
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'Market no longer available.')),
                              );
                              return;
                            }
                            final m = Market.fromDoc(mSnap);
                            if (!mounted) return;
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => MarketDetailsPage(
                                  marketId: m.id,
                                  name: m.name,
                                  subtitle: m.subtitle,
                                  description: m.description,
                                  openNow: m.openNow,
                                  hoursText: m.hoursText,
                                  rating: m.rating,
                                  location: m.latLng,
                                  images: m.images,
                                ),
                              ),
                            );
                          } catch (e) {
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text('Open failed: $e')),
                            );
                          }
                        }
                      },
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  final String message;
  const _EmptyView({this.message = 'No notifications.'});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(message,
          style: const TextStyle(color: Colors.black54)),
    );
  }
}

class _NoticeDoc {
  final String id;
  final String title;
  final String body;
  final String? type;
  final String? marketId;
  final bool read;
  final DateTime? createdAt;

  _NoticeDoc({
    required this.id,
    required this.title,
    required this.body,
    this.type,
    this.marketId,
    required this.read,
    this.createdAt,
  });

  factory _NoticeDoc.from(Map<String, dynamic> d, String id) {
    final ts = d['createdAt'];
    DateTime? created;
    if (ts is Timestamp) created = ts.toDate();
    return _NoticeDoc(
      id: id,
      title: (d['title'] ?? '') as String,
      body: (d['body'] ?? '') as String,
      type: d['type'] as String?,
      marketId: d['marketId'] as String?,
      read: (d['read'] ?? false) as bool,
      createdAt: created,
    );
  }

  String get timeAgo {
    if (createdAt == null) return '';
    final diff = DateTime.now().difference(createdAt!);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    final weeks = (diff.inDays / 7).floor();
    return '${weeks}w ago';
  }
}

class _NotificationCard extends StatelessWidget {
  final _NoticeDoc notice;
  final Color accent;
  final VoidCallback? onTap;

  const _NotificationCard({
    required this.notice,
    required this.accent,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final unreadDot = !notice.read
        ? Container(
      width: 8,
      height: 8,
      margin: const EdgeInsets.only(right: 8, top: 8),
      decoration:
      BoxDecoration(color: accent, shape: BoxShape.circle),
    )
        : const SizedBox(width: 8, height: 8);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color:
            notice.read ? accent.withOpacity(.35) : accent.withOpacity(.8),
            width: 1,
          ),
          color: Colors.white,
          boxShadow: const [
            BoxShadow(color: Color(0x11000000), blurRadius: 6)
          ],
        ),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                unreadDot,
                Expanded(
                  child: Text(
                    notice.title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight:
                      notice.read ? FontWeight.w700 : FontWeight.w800,
                    ),
                  ),
                ),
                if (notice.type != null)
                  Container(
                    padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      color: accent.withOpacity(.10),
                      border: Border.all(color: accent.withOpacity(.5)),
                    ),
                    child: Text(
                      notice.type!,
                      style: TextStyle(
                          fontSize: 11,
                          color: accent,
                          fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(notice.body,
                style:
                const TextStyle(fontSize: 14, color: Colors.black87)),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(notice.timeAgo,
                    style: TextStyle(
                        fontSize: 12, color: Colors.grey.shade700)),
                const Spacer(),
                if (notice.marketId != null)
                  Icon(Icons.chevron_right,
                      color: Colors.grey.shade600),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
