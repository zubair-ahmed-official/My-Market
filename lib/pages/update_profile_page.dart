import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class UpdateProfilePage extends StatefulWidget {
  const UpdateProfilePage({super.key});

  @override
  State<UpdateProfilePage> createState() => _UpdateProfilePageState();
}

class _UpdateProfilePageState extends State<UpdateProfilePage> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _dobCtrl = TextEditingController(); // read-only display
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  DateTime? _dob;
  XFile? _pickedImage;
  bool _saving = false;

  final Color _brand = const Color(0xFF8BC34A);

  User get _user => FirebaseAuth.instance.currentUser!;
  DocumentReference<Map<String, dynamic>> get _userDoc =>
      FirebaseFirestore.instance.collection('users').doc(_user.uid);

  @override
  void initState() {
    super.initState();
    _loadExisting();
  }

  Future<void> _loadExisting() async {
    // Fill from Auth first (instant)
    _nameCtrl.text = _user.displayName ?? '';

    // Then Firestore (dob / phone / photoUrl)
    final snap = await _userDoc.get();
    final data = snap.data();
    if (data != null) {
      final ts = data['dob'];
      if (ts is Timestamp) {
        _dob = ts.toDate();
        _dobCtrl.text = _fmtDate(_dob!);
      }
      _phoneCtrl.text = (data['phone'] as String?) ?? '';
    }
    setState(() {}); // in case we want to refresh any UI
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _dobCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  String _fmtDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final initial = _dob ?? DateTime(now.year - 18, now.month, now.day);
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900, 1, 1),
      lastDate: DateTime(now.year, now.month, now.day),
    );
    if (d != null) {
      setState(() {
        _dob = d;
        _dobCtrl.text = _fmtDate(d);
      });
    }
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final img = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (img != null) setState(() => _pickedImage = img);
  }

  Future<String?> _uploadProfilePhoto(XFile file) async {
    try {
      final ref = FirebaseStorage.instance
          .ref()
          .child('users/${_user.uid}/profile.jpg');

      final bytes = await file.readAsBytes();
      final meta = SettableMetadata(contentType: 'image/jpeg');
      final snap = await ref.putData(bytes, meta);
      return await snap.ref.getDownloadURL();
    } catch (e) {
      debugPrint('Photo upload failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Photo upload failed: $e')));
      }
      return null;
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);
    String? photoUrl = _user.photoURL;

    try {
      // 1) Upload image if chosen
      if (_pickedImage != null) {
        final url = await _uploadProfilePhoto(_pickedImage!);
        if (url != null) photoUrl = url;
      }

      // 2) Update FirebaseAuth profile (display name & photo)
      final displayName = _nameCtrl.text.trim();
      if (displayName != _user.displayName || photoUrl != _user.photoURL) {
        await _user.updateDisplayName(displayName);
        if (photoUrl != null) {
          await _user.updatePhotoURL(photoUrl);
        }
        await _user.reload();
      }

      // 3) Update password if provided
      final newPass = _passwordCtrl.text;
      final confirm = _confirmCtrl.text;
      if (newPass.isNotEmpty || confirm.isNotEmpty) {
        if (newPass.length < 6) {
          throw FirebaseAuthException(
              code: 'weak-password',
              message: 'Password must be at least 6 characters.');
        }
        if (newPass != confirm) {
          throw FirebaseAuthException(
              code: 'password-mismatch',
              message: 'Passwords do not match.');
        }
        await _user.updatePassword(newPass);
      }

      // 4) Upsert Firestore user profile
      final payload = <String, dynamic>{
        'uid': _user.uid,
        'name': displayName,
        'phone': _phoneCtrl.text.trim(),
        'dob': _dob != null ? Timestamp.fromDate(_dob!) : null,
        'photoUrl': photoUrl,
        'updatedAt': FieldValue.serverTimestamp(),
        'email': _user.email,
      }..removeWhere((k, v) => v == null);

      await _userDoc.set(payload, SetOptions(merge: true));

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile updated')),
      );
      Navigator.pop(context); // back to Profile page
    } on FirebaseAuthException catch (e) {
      // Common: requires-recent-login when changing password
      final msg = e.message ?? e.code;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Auth error: $msg')),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Update failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final photo = _pickedImage != null
        ? Image.file(File(_pickedImage!.path), fit: BoxFit.cover)
        : (_user.photoURL != null
        ? Image.network(_user.photoURL!, fit: BoxFit.cover)
        : const Icon(Icons.person, size: 56, color: Colors.black45));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Update Profile'),
        backgroundColor: _brand,
        foregroundColor: Colors.white,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(60),
                    child: Container(
                      width: 120,
                      height: 120,
                      color: Colors.grey.shade200,
                      child: photo,
                    ),
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Material(
                      color: _brand,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _pickImage,
                        child: const Padding(
                          padding: EdgeInsets.all(8),
                          child: Icon(Icons.camera_alt, color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            TextFormField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Full name',
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
              (v == null || v.trim().isEmpty) ? 'Enter your name' : null,
            ),
            const SizedBox(height: 12),

            TextFormField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Phone number',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),

            GestureDetector(
              onTap: _pickDob,
              child: AbsorbPointer(
                child: TextFormField(
                  controller: _dobCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Date of birth',
                    hintText: 'YYYY-MM-DD',
                    border: OutlineInputBorder(),
                    suffixIcon: Icon(Icons.calendar_month),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // TextFormField(
            //   controller: _passwordCtrl,
            //   obscureText: true,
            //   decoration: const InputDecoration(
            //     labelText: 'New password (optional)',
            //     border: OutlineInputBorder(),
            //   ),
            // ),
            // const SizedBox(height: 12),
            //
            // TextFormField(
            //   controller: _confirmCtrl,
            //   obscureText: true,
            //   decoration: const InputDecoration(
            //     labelText: 'Confirm new password',
            //     border: OutlineInputBorder(),
            //   ),
            // ),

            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                  width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.save),
              label: Text(_saving ? 'Saving...' : 'Save Changes'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _brand,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
