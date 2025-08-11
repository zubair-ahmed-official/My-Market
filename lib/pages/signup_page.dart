// lib/pages/signup_page.dart
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class SignUpPage extends StatefulWidget {
  const SignUpPage({super.key});

  @override
  State<SignUpPage> createState() => _SignUpPageState();
}

class _SignUpPageState extends State<SignUpPage> {
  final _nameCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  bool _loading = false;
  bool _obscure = true;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _usernameCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _signUp() async {
    final name = _nameCtrl.text.trim();
    final username = _usernameCtrl.text.trim().toLowerCase();
    final email = _emailCtrl.text.trim().toLowerCase();
    final password = _passCtrl.text;

    if (name.isEmpty || username.isEmpty || email.isEmpty || password.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter name, username, valid email, and 6+ char password')),
      );
      return;
    }

    setState(() => _loading = true);
    final auth = FirebaseAuth.instance;
    final fs = FirebaseFirestore.instance;
    UserCredential? cred;

    try {
      // Preflight: quick username check (fast fail)
      final pre = await fs.collection('usernames').doc(username).get();
      if (pre.exists) {
        throw FirebaseAuthException(code: 'username-in-use', message: 'Username is already taken.');
      }

      // 1) Create Auth user
      cred = await auth.createUserWithEmailAndPassword(email: email, password: password);
      final user = cred.user!;
      await user.updateDisplayName(name);

      // 2) Atomically reserve username and write profile
      await fs.runTransaction((tx) async {
        final unameRef = fs.collection('usernames').doc(username);
        final unameSnap = await tx.get(unameRef);
        if (unameSnap.exists) {
          // Someone grabbed it between preflight and now
          throw FirebaseException(plugin: 'cloud_firestore', code: 'already-exists', message: 'Username already taken.');
        }

        tx.set(unameRef, {
          'uid': user.uid,
          'email': email,
        });

        tx.set(fs.collection('users').doc(user.uid), {
          'name': name,
          'username': username,
          'email': email,
          'roles': ['user'],
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Account created! Please log in.')),
      );
      Navigator.pop(context); // back to Login
    } on FirebaseAuthException catch (e) {
      // If we created an Auth user but Firestore failed (e.g., username race), roll back
      if (cred?.user != null) {
        try {
          await cred!.user!.delete();
        } catch (_) {}
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message ?? 'Sign up failed')),
      );
    } on FirebaseException catch (e) {
      // Rollback Auth user if Firestore transaction failed after account creation
      if (cred?.user != null) {
        try {
          await cred!.user!.delete();
        } catch (_) {}
      }
      final msg = (e.code == 'already-exists')
          ? 'Username is already taken.'
          : (e.message ?? 'Could not save profile. Try again.');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      // Generic fallback
      if (cred?.user != null) {
        try {
          await cred!.user!.delete();
        } catch (_) {}
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unexpected error. Please try again.')),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sign Up')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _nameCtrl,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Full name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _usernameCtrl,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Username',
                helperText: 'Lowercase, unique',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Email',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passCtrl,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: 'Password (6+ characters)',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
            ),
            const SizedBox(height: 20),
            _loading
                ? const Center(child: CircularProgressIndicator())
                : ElevatedButton(
              onPressed: _signUp,
              child: const Text('Create Account'),
            ),
          ],
        ),
      ),
    );
  }
}
