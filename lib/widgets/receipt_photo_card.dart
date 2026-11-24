import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/receipt_service.dart';

const Color _primaryGreen = Color(0xFF547A65);
const Color _lightGreen = Color(0xFFE2EEE5);

/// The photo of the receipt an expense was scanned from. Shows a preview; a tap
/// opens it full screen, where it can be zoomed to read the small print.
///
/// [loader] exists so tests run without Firebase; the app reads the photo
/// through [ReceiptService].
class ReceiptPhotoCard extends StatefulWidget {
  const ReceiptPhotoCard({required this.receiptId, this.loader, super.key});

  final String receiptId;
  final Future<Uint8List?> Function(String receiptId)? loader;

  @override
  State<ReceiptPhotoCard> createState() => _ReceiptPhotoCardState();
}

class _ReceiptPhotoCardState extends State<ReceiptPhotoCard> {
  late Future<Uint8List?> _photo = _load();

  Future<Uint8List?> _load() {
    final loader = widget.loader ?? ReceiptService().fetchImage;
    return loader(widget.receiptId);
  }

  void _retry() {
    final next = _load();
    setState(() {
      _photo = next;
    });
  }

  void _open(Uint8List bytes) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (context) => ReceiptViewerPage(bytes: bytes),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE7EAE5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.receipt_long_outlined, size: 20, color: _primaryGreen),
              SizedBox(width: 10),
              Text(
                'Scanned receipt',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FutureBuilder<Uint8List?>(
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
                      TextButton(
                        onPressed: _retry,
                        child: const Text('Try again'),
                      ),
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
              return GestureDetector(
                onTap: () => _open(bytes),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      Container(
                        constraints: const BoxConstraints(maxHeight: 260),
                        width: double.infinity,
                        color: _lightGreen,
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
                        margin: const EdgeInsets.all(8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.zoom_in, size: 16, color: Colors.white),
                            SizedBox(width: 4),
                            Text(
                              'Tap to enlarge',
                              style: TextStyle(color: Colors.white, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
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
        color: _lightGreen,
        borderRadius: BorderRadius.circular(12),
      ),
      child: child,
    );
  }
}

/// The receipt photo full screen, pinch to zoom.
class ReceiptViewerPage extends StatelessWidget {
  const ReceiptViewerPage({required this.bytes, super.key});

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Receipt'),
      ),
      body: SafeArea(
        child: Center(
          child: InteractiveViewer(
            minScale: 1,
            maxScale: 6,
            child: Image.memory(bytes, fit: BoxFit.contain),
          ),
        ),
      ),
    );
  }
}
