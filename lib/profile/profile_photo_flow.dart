import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../models/user_profile.dart';
import '../services/profile_service.dart';
import '../widgets/ui/ui.dart';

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
    isScrollControlled: true,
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
          backgroundColor: isError ? const Color(0xFFB42318) : null,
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
    return SheetBody(
      children: [
        const SheetHeader(
          icon: Icons.face_rounded,
          title: 'Profile photo',
          subtitle: 'Your picture appears on your dashboard and account page.',
        ),
        const SizedBox(height: 16),
        SheetOption(
          icon: Icons.photo_camera_rounded,
          colors: AppColors.sky,
          title: 'Take a photo',
          onTap: () => Navigator.pop(context, _PhotoChoice.camera),
        ),
        SheetOption(
          icon: Icons.photo_library_rounded,
          colors: AppColors.violet,
          title: 'Choose from gallery',
          onTap: () => Navigator.pop(context, _PhotoChoice.gallery),
        ),
        if (hasPhoto)
          SheetOption(
            icon: Icons.delete_outline_rounded,
            title: 'Remove photo',
            danger: true,
            onTap: () => Navigator.pop(context, _PhotoChoice.remove),
          ),
      ],
    );
  }
}
