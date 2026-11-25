import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../models/user_profile.dart';
import '../services/profile_service.dart';
import '../theme/app_theme.dart';

const String kPhotoUpdatedMessage = 'Profile photo updated.';
const String kPhotoRemovedMessage = 'Profile photo removed.';
const String kPhotoPermissionMessage =
    'Camera or gallery access is needed to choose a photo.';
const String kPhotoFailureMessage =
    'Connection error. Your photo could not be saved.';

enum _PhotoChoice { camera, gallery, remove }

/// Lets a student or an administrator take, choose or remove their profile
/// photo, and saves the result to their profile.
///
/// Cloud Storage is not enabled, so the picked photo is scaled down to at most
/// 512 pixels and saved inside the profile document (see
/// `ProfileService.updateProfileImage`). Nothing else on the profile changes.
///
/// Shows its own snack bars, because the caller's screen is still open.
Future<void> changeProfilePhoto(
  BuildContext context, {
  required UserProfile profile,
  ProfileService? profileService,
  ImagePicker? imagePicker,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final choice = await showModalBottomSheet<_PhotoChoice>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) =>
        _PhotoChoiceSheet(hasPhoto: profile.profileImageBytes != null),
  );
  if (choice == null) return;

  void say(String message, {bool isError = false}) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? Colors.red.shade700 : null,
        ),
      );
  }

  final service = profileService ?? ProfileService();

  if (choice == _PhotoChoice.remove) {
    try {
      await service.removeProfileImage(profile.uid);
      say(kPhotoRemovedMessage);
    } catch (_) {
      say(kPhotoFailureMessage, isError: true);
    }
    return;
  }

  final Uint8List bytes;
  try {
    final picked = await (imagePicker ?? ImagePicker()).pickImage(
      source: choice == _PhotoChoice.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      // A profile picture is shown small, so it is scaled down here. This is
      // what keeps the stored photo far below the Firestore document limit.
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 80,
      preferredCameraDevice: CameraDevice.front,
    );
    if (picked == null) return; // Cancelled.
    bytes = await picked.readAsBytes();
  } on PlatformException {
    say(kPhotoPermissionMessage, isError: true);
    return;
  } catch (_) {
    say(kPhotoPermissionMessage, isError: true);
    return;
  }

  try {
    await service.updateProfileImage(uid: profile.uid, bytes: bytes);
    say(kPhotoUpdatedMessage);
  } on ProfileImageTooLargeException catch (error) {
    say(error.toString(), isError: true);
  } catch (_) {
    say(kPhotoFailureMessage, isError: true);
  }
}

class _PhotoChoiceSheet extends StatelessWidget {
  const _PhotoChoiceSheet({required this.hasPhoto});

  final bool hasPhoto;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(8, 0, 8, 12),
              child: Text(
                'Profile photo',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
            ),
            _Option(
              icon: Icons.photo_camera_rounded,
              label: 'Take a photo',
              onTap: () => Navigator.pop(context, _PhotoChoice.camera),
            ),
            _Option(
              icon: Icons.photo_library_rounded,
              label: 'Choose from gallery',
              onTap: () => Navigator.pop(context, _PhotoChoice.gallery),
            ),
            if (hasPhoto)
              _Option(
                icon: Icons.delete_outline_rounded,
                label: 'Remove photo',
                color: const Color(0xFFE11D48),
                onTap: () => Navigator.pop(context, _PhotoChoice.remove),
              ),
          ],
        ),
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? AppColors.primaryDeep;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: tint),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: color,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: tint.withValues(alpha: 0.6),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
