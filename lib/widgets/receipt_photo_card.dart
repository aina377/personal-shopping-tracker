import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/receipt_service.dart';
import 'ui/ui.dart';

/// The receipt photo of an expense, in a card with a heading. Shows a
/// preview; a tap opens it full screen, where it can be zoomed to read the
/// small print.
///
/// [loader] exists so tests run without Firebase; the app reads the photo
/// through [ReceiptService].
class ReceiptPhotoCard extends StatelessWidget {
  const ReceiptPhotoCard({
    required this.receiptId,
    this.loader,
    this.title = 'Scanned receipt',
    super.key,
  });

  final String receiptId;
  final Future<Uint8List?> Function(String receiptId)? loader;

  /// "Scanned receipt" for a scanned expense, "Receipt photo" for a photo the
  /// student attached to an expense typed in by hand.
  final String title;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const GradientIconTile(
                icon: Icons.receipt_long_rounded,
                colors: AppColors.cyanPair,
                size: 38,
                glow: false,
              ),
              const SizedBox(width: 12),
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15.5,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          StoredReceiptPhoto(receiptId: receiptId, loader: loader),
        ],
      ),
    );
  }
}

/// Loads a stored receipt photo and shows it with [ReceiptPhotoPreview].
class StoredReceiptPhoto extends StatefulWidget {
  const StoredReceiptPhoto({required this.receiptId, this.loader, super.key});

  final String receiptId;
  final Future<Uint8List?> Function(String receiptId)? loader;

  @override
  State<StoredReceiptPhoto> createState() => _StoredReceiptPhotoState();
}

class _StoredReceiptPhotoState extends State<StoredReceiptPhoto> {
  late Future<Uint8List?> _photo = _load();

  Future<Uint8List?> _load() {
    final loader = widget.loader ?? ReceiptService().fetchImage;
    return loader(widget.receiptId);
  }

  @override
  void didUpdateWidget(StoredReceiptPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.receiptId != widget.receiptId) _photo = _load();
  }

  void _retry() {
    final next = _load();
    setState(() {
      _photo = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: _photo,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _Placeholder(
            child: CircularProgressIndicator(strokeWidth: 2),
          );
        }
        if (snapshot.hasError) {
          return _Placeholder(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Unable to load the receipt photo.'),
                TextButton(onPressed: _retry, child: const Text('Try again')),
              ],
            ),
          );
        }
        final bytes = snapshot.data;
        if (bytes == null) {
          return const _Placeholder(
            child: Text(
              'The photo of this receipt is no longer available.',
              textAlign: TextAlign.center,
            ),
          );
        }
        return ReceiptPhotoPreview(bytes: bytes);
      },
    );
  }
}

/// A receipt photo preview. A tap opens [ReceiptViewerPage].
class ReceiptPhotoPreview extends StatelessWidget {
  const ReceiptPhotoPreview({required this.bytes, super.key});

  final Uint8List bytes;

  void _open(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (context) => ReceiptViewerPage(bytes: bytes),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => _open(context),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.md),
        child: Stack(
          alignment: Alignment.bottomRight,
          children: [
            Container(
              constraints: const BoxConstraints(maxHeight: 260),
              width: double.infinity,
              color: AppColors.primaryTint,
              child: Image.memory(
                bytes,
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                gaplessPlayback: true,
                errorBuilder: (context, error, stackTrace) =>
                    const _Placeholder(
                      child: Text('This photo cannot be shown.'),
                    ),
              ),
            ),
            Container(
              margin: const EdgeInsets.all(10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFF0F1131).withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.zoom_in_rounded, size: 16, color: AppColors.spark),
                  SizedBox(width: 5),
                  Text(
                    'Tap to enlarge',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: 120,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primaryTint,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }
}

/// The receipt photo full screen, pinch to zoom, with a glass back button
/// floating over it.
class ReceiptViewerPage extends StatelessWidget {
  const ReceiptViewerPage({required this.bytes, super.key});

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: AppColors.nightDeep,
        body: Stack(
          children: [
            Positioned.fill(
              child: SafeArea(
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 6,
                  child: Center(
                    child: Image.memory(bytes, fit: BoxFit.contain),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Row(
                    children: [
                      GlassIconButton(
                        icon: Icons.close_rounded,
                        tooltip: 'Close',
                        size: 42,
                        onPressed: () => Navigator.maybePop(context),
                      ),
                      const Expanded(
                        child: Text(
                          'Receipt',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 42),
                    ],
                  ),
                ),
              ),
            ),
            const Positioned(
              left: 0,
              right: 0,
              bottom: 18,
              child: SafeArea(
                top: false,
                child: IgnorePointer(child: Center(child: _ZoomHint())),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ZoomHint extends StatelessWidget {
  const _ZoomHint();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.night.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.pinch_rounded, size: 17, color: AppColors.spark),
          SizedBox(width: 8),
          Text(
            'Pinch to zoom',
            style: TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
