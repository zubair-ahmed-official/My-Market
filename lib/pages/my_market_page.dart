// lib/pages/my_market_page.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../data/market.dart';
import '../data/market_repository.dart';
import 'market_details_page.dart';

class MyMarketPage extends StatefulWidget {
  const MyMarketPage({super.key});

  @override
  State<MyMarketPage> createState() => _MyMarketPageState();
}

class _MyMarketPageState extends State<MyMarketPage> {
  final _repo = MarketRepository();
  final _auth = FirebaseAuth.instance;

  Future<void> _deleteMarket(Market m) async {
    try {
      await _repo.deleteBoth(m.id); // deletes markets/{id} + market_details/{id}
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Deleted "${m.name}".')),
      );
    } on FirebaseException catch (e) {
      if (!mounted) return;
      final msg = e.code == 'permission-denied'
          ? 'Not allowed to delete this market.'
          : (e.message ?? 'Delete failed.');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Delete failed. Please try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      return const Scaffold(
        body: Center(child: Text('Please login to view your markets.')),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('My Market')),
      body: StreamBuilder<List<Market>>(
        stream: _repo.streamMyMarkets(uid), // your existing repo stream
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('Error: ${snap.error}'));
          }
          final markets = snap.data ?? const <Market>[];
          if (markets.isEmpty) {
            return const Center(child: Text("You haven't added any markets yet."));
          }

          return ListView.builder(
            itemCount: markets.length,
            itemBuilder: (context, i) {
              final m = markets[i];

              return Card(
                margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: ListTile(
                  leading: m.images.isNotEmpty
                      ? ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.network(
                      m.images.first,
                      width: 56,
                      height: 56,
                      fit: BoxFit.cover,
                    ),
                  )
                      : const Icon(Icons.storefront, size: 32),
                  title: Text(
                    m.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Chip(
                        label: Text(m.status),
                        visualDensity: VisualDensity.compact,
                        labelStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (m.subtitle.isNotEmpty) Text(m.subtitle),
                    ],
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) async {
                      if (value == 'edit') {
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
                      } else if (value == 'delete') {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Delete market?'),
                            content: Text(
                              'This will permanently delete "${m.name}".',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('Cancel'),
                              ),
                              ElevatedButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('Delete'),
                              ),
                            ],
                          ),
                        );
                        if (ok == true) await _deleteMarket(m);
                      }
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
