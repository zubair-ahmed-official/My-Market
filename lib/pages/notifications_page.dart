import 'package:flutter/material.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  final Color _brand = const Color(0xFF8BC34A);

  // TODO: Replace with Firestore/FCM-driven data
  List<_Notice> _items = <_Notice>[
    _Notice(
      title: 'Weekend Farmers Market',
      body: 'Don’t miss out the Saturday Farmer’s market at Hobart CBD.',
      timeAgo: '2h ago',
    ),
    _Notice(
      title: 'New Market Nearby',
      body: 'Springfield Country Market is now live in your area.',
      timeAgo: 'yesterday',
    ),
    _Notice(
      title: 'App Update',
      body: 'We’ve improved offline support for your saved markets.',
      timeAgo: '2d ago',
    ),
    _Notice(
      title: 'Craft Fair Event',
      body: 'Local artisans will showcase at Salamanca Fairs.',
      timeAgo: '3d ago',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,

      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Notifications',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: _brand,
          ),
        ),
      ),

      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        itemCount: _items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, i) {
          final n = _items[i];
          return Dismissible(
            key: ValueKey(n.title + n.timeAgo),
            direction: DismissDirection.endToStart,
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              color: Colors.redAccent,
              child: const Icon(Icons.delete, color: Colors.white),
            ),
            onDismissed: (_) => setState(() => _items.removeAt(i)),
            child: _NotificationCard(notice: n, accent: _brand),
          );
        },
      ),
    );
  }
}

class _Notice {
  final String title;
  final String body;
  final String timeAgo;
  const _Notice({required this.title, required this.body, required this.timeAgo});
}

class _NotificationCard extends StatelessWidget {
  final _Notice notice;
  final Color accent;
  const _NotificationCard({required this.notice, required this.accent});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withOpacity(.6), width: 1),
        color: Colors.white,
        boxShadow: const [BoxShadow(color: Color(0x11000000), blurRadius: 6)],
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title
          Text(
            notice.title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          // Body
          Text(
            notice.body,
            style: const TextStyle(fontSize: 14, color: Colors.black87),
          ),
          const SizedBox(height: 8),
          // Time ago
          Row(
            children: [
              const Spacer(),
              Text(
                notice.timeAgo,
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
