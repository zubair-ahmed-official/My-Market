// lib/widgets/saved_button.dart
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../data/saved_repository.dart';

class SavedButton extends StatelessWidget {
  final String marketId;
  final Color color;
  final double size;

  const SavedButton({
    super.key,
    required this.marketId,
    this.color = const Color(0xFF8BC34A),
    this.size = 28,
  });

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      // Not logged in → show disabled bookmark
      return IconButton(
        onPressed: () {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Please log in to save markets.')),
          );
        },
        icon: Icon(Icons.bookmark_border, color: color, size: size),
      );
    }

    final repo = SavedRepository();

    return StreamBuilder<bool>(
      stream: repo.isSaved(uid, marketId),
      builder: (context, snap) {
        final saved = snap.data ?? false;
        return IconButton(
          tooltip: saved ? 'Unsave' : 'Save',
          onPressed: () async {
            try {
              await repo.setSaved(uid, marketId, !saved);
            } catch (e) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Could not update saved state: $e')),
              );
            }
          },
          icon: Icon(
            saved ? Icons.bookmark : Icons.bookmark_border,
            color: color,
            size: size,
          ),
        );
      },
    );
  }
}
