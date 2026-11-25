import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/user_profile.dart';
import '../theme/app_theme.dart';

/// Round profile picture: the user's photo when they have one, otherwise the
/// first letter of their name, otherwise a person icon.
///
/// Used on the student and admin dashboards and on the account page, so a photo
/// looks the same everywhere.
class ProfileAvatar extends StatefulWidget {
  const ProfileAvatar({
    required this.profile,
    this.radius = 20,
    this.backgroundColor,
    this.foregroundColor,
    super.key,
  });

  final UserProfile profile;
  final double radius;

  /// The soft indigo of the active appearance unless given.
  final Color? backgroundColor;
  final Color? foregroundColor;

  @override
  State<ProfileAvatar> createState() => _ProfileAvatarState();
}

class _ProfileAvatarState extends State<ProfileAvatar> {
  /// Decoded once per photo, not on every rebuild, so the picture does not
  /// flicker when the dashboard redraws.
  Uint8List? _bytes;
  String? _decodedFrom;

  Uint8List? _photo() {
    final encoded = widget.profile.profileImageBase64;
    if (encoded != _decodedFrom) {
      _decodedFrom = encoded;
      _bytes = widget.profile.profileImageBytes;
    }
    return _bytes;
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photo();
    final name = widget.profile.displayName.trim().isEmpty
        ? widget.profile.email.trim()
        : widget.profile.displayName.trim();

    if (photo != null) {
      return CircleAvatar(
        radius: widget.radius,
        backgroundColor: widget.backgroundColor ?? AppColors.primarySoft,
        child: ClipOval(
          child: Image.memory(
            photo,
            width: widget.radius * 2,
            height: widget.radius * 2,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            // A photo that cannot be decoded falls back to the initial.
            errorBuilder: (context, error, stackTrace) =>
                _fallback(context, name),
          ),
        ),
      );
    }

    return CircleAvatar(
      radius: widget.radius,
      backgroundColor: widget.backgroundColor ?? AppColors.primarySoft,
      child: _fallback(context, name),
    );
  }

  Widget _fallback(BuildContext context, String name) {
    if (name.isEmpty) {
      return Icon(
        Icons.person_outline,
        size: widget.radius * 1.05,
        color: widget.foregroundColor ?? AppColors.primaryDeep,
      );
    }
    return Text(
      name.characters.first.toUpperCase(),
      style: TextStyle(
        fontSize: widget.radius * 0.95,
        fontWeight: FontWeight.bold,
        color: widget.foregroundColor ?? AppColors.primaryDeep,
      ),
    );
  }
}
