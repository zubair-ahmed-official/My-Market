// lib/pages/signup_page.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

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

  final _formKey = GlobalKey<FormState>();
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

  String? _validateName(String? v) {
    if (v == null || v.trim().isEmpty) return 'Enter your name';
    if (v.trim().length < 2) return 'Name is too short';
    return null;
  }

  String? _validateUsername(String? v) {
    if (v == null || v.trim().isEmpty) return 'Choose a username';
    final u = v.trim().toLowerCase();
    final ok = RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(u);
    if (!ok) return '3–20 chars: a–z, 0–9, _ only';
    return null;
  }

  String? _validateEmail(String? v) {
    if (v == null || v.trim().isEmpty) return 'Enter email';
    final ok = RegExp(r'^[^@]+@[^@]+\.[^@]+$').hasMatch(v.trim());
    if (!ok) return 'Enter a valid email';
    return null;
  }

  String? _validatePassword(String? v) {
    if (v == null || v.length < 6) return 'Min 6 characters';
    return null;
  }

  Future<void> _signUp() async {
    if (!_formKey.currentState!.validate()) return;

    final name = _nameCtrl.text.trim();
    final username = _usernameCtrl.text.trim().toLowerCase();
    final email = _emailCtrl.text.trim().toLowerCase();
    final password = _passCtrl.text;

    setState(() => _loading = true);

    final auth = FirebaseAuth.instance;
    final fs = FirebaseFirestore.instance;
    UserCredential? cred;

    try {
      // Pre-check username (fast fail, still enforce in TX below)
      final pre = await fs.collection('usernames').doc(username).get();
      if (pre.exists) {
        throw FirebaseAuthException(
          code: 'username-in-use',
          message: 'Username is already taken.',
        );
      }

      // 1) Create auth user
      cred = await auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = cred.user!;
      await user.updateDisplayName(name);

      // Important: ensure the fresh auth token is available to rules.
      await user.getIdToken(true);

      // 2) Single transaction: reserve username + create /users/{uid}
      await fs.runTransaction((tx) async {
        final unameRef = fs.collection('usernames').doc(username);
        final userRef = fs.collection('users').doc(user.uid);

        final unameSnap = await tx.get(unameRef);
        if (unameSnap.exists) {
          // Race: someone reserved between preflight and now
          throw FirebaseException(
            plugin: 'cloud_firestore',
            code: 'already-exists',
            message: 'Username already taken.',
          );
        }

        // Rules (dev) expect: request.resource.data.uid == request.auth.uid
        tx.set(unameRef, {
          'uid': user.uid,
          'email': email,
          'createdAt': FieldValue.serverTimestamp(),
        });

        // Must write /users/{uid} (doc id = auth.uid) to satisfy rules
        tx.set(userRef, {
          'name': name,
          'username': username,
          'email': email,
          'roles': ['user'], // change to ['organizer'] if needed
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Account created!')),
      );
      Navigator.pop(context); // back to login

    } on FirebaseAuthException catch (e) {
      // If Firestore fails after auth creation, try to roll back the auth user
      if (cred?.user != null) {
        try { await cred!.user!.delete(); } catch (_) {}
      }
      final msg = switch (e.code) {
        'username-in-use' => 'Username is already taken.',
        'email-already-in-use' => 'Email already in use.',
        'weak-password' => 'Weak password.',
        _ => e.message ?? 'Sign up failed.',
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } on FirebaseException catch (e) {
      // Most common here: "permission-denied" from rules
      if (cred?.user != null) {
        try { await cred!.user!.delete(); } catch (_) {}
      }
      // Give a more targeted hint
      final msg = (e.code == 'permission-denied')
          ? 'Permission denied by Firestore rules.\n'
          'Check that: 1) you write to /users/{uid} (uid = auth.uid), and\n'
          '2) /usernames/{username} payload contains uid == auth.uid.'
          : (e.message ?? 'Could not save profile. Try again.');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (_) {
      if (cred?.user != null) {
        try { await cred!.user!.delete(); } catch (_) {}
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
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _nameCtrl,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Full name',
                    border: OutlineInputBorder(),
                  ),
                  validator: _validateName,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _usernameCtrl,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Username',
                    helperText: 'Lowercase, unique (a–z, 0–9, _)',
                    border: OutlineInputBorder(),
                  ),
                  validator: _validateUsername,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    border: OutlineInputBorder(),
                  ),
                  validator: _validateEmail,
                ),
                const SizedBox(height: 12),
                TextFormField(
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
                  validator: _validatePassword,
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
        ),
      ),
    );
  }
}
