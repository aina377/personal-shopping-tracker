import 'package:flutter/material.dart';

import '../ocr/document_parser.dart';
import 'ui/ui.dart';

/// The text shown for each thing the student should look at again.
String documentNoteText(DocumentNote note) => switch (note) {
  DocumentNote.amountMissing => 'The amount could not be read. Please type it.',
  DocumentNote.dateMissing => 'The date could not be read. Please choose it.',
  DocumentNote.yearAssumed =>
    'The document does not show the year. Please check the date.',
  DocumentNote.endEstimated =>
    'The last payment date was worked out from the number of payments. '
        'Please check it.',
  DocumentNote.roundingIgnored =>
    'The last payment differs by a few sen. The usual amount is used.',
  DocumentNote.startFromUnpaid =>
    'Payments already made were left out. It starts at the first unpaid one.',
  DocumentNote.earlierPaidSkipped =>
    'Several payments were already made and only the last one shows its '
        'paid date, so the earlier ones are not recorded. Add them yourself '
        'if you need them.',
};

String _kindLabel(DocumentKind kind) => switch (kind) {
  DocumentKind.payment => 'a payment',
  DocumentKind.instalment => 'an instalment plan',
  DocumentKind.bill => 'a bill',
  DocumentKind.subscription => 'a subscription',
};

/// The single scan entry on the dark header of both Add Expense forms (UCD007).
/// It reads a receipt with items, and also a payment screenshot, a bill, an
/// instalment plan or a subscription invoice.
class ScanReceiptCard extends StatelessWidget {
  const ScanReceiptCard({required this.onTap, super.key});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.xl);

    return Semantics(
      button: true,
      label: 'Scan Receipt',
      excludeSemantics: true,
      child: Pressable(
        scale: 0.98,
        enabled: onTap != null,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            splashColor: Colors.white.withValues(alpha: 0.1),
            child: GlassCard(
              padding: const EdgeInsets.all(14),
              opacity: 0.08,
              child: Row(
                children: [
                  const GradientIconTile(
                    icon: Icons.document_scanner_rounded,
                    colors: [AppColors.spark, Color(0xFF6366F1)],
                    size: 46,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Flexible(
                              child: Text(
                                'Scan Receipt',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15.5,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.spark,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'SMART',
                                style: TextStyle(
                                  color: AppColors.night,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Receipt, payment screenshot, bill or instalment. '
                          'Photos and screenshots only.',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.7),
                            fontSize: 12.5,
                            height: 1.35,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 34,
                    height: 34,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white,
                    ),
                    child: const Icon(
                      Icons.arrow_forward_rounded,
                      color: AppColors.primaryDark,
                      size: 19,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown above a form after a document was read: what it looks like, what to
/// check, and a button to move to the other form when it fits better.
class DocumentResultCard extends StatelessWidget {
  const DocumentResultCard({
    required this.document,
    required this.formIsFixed,
    required this.onSwitch,
    super.key,
  });

  final ScannedDocument document;

  /// True on the Fixed form, false on the Additional form.
  final bool formIsFixed;

  /// Moves the document to the other form.
  final VoidCallback onSwitch;

  @override
  Widget build(BuildContext context) {
    final mismatch = document.isFixed != formIsFixed;
    final notes = [for (final note in document.notes) documentNoteText(note)];
    if (formIsFixed && document.kind == DocumentKind.instalment && !mismatch) {
      notes.add(
        'If you already added this purchase as an expense, do not add it '
        'again here.',
      );
    }

    return SoftCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.auto_awesome_rounded,
                size: 18,
                color: AppColors.primaryDeep,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  mismatch
                      ? 'This looks like ${_kindLabel(document.kind)}, not '
                            'a ${formIsFixed ? 'fixed commitment' : 'one-off payment'}.'
                      : 'Read from ${_kindLabel(document.kind)}. Please check '
                            'every field before you save.',
                  style: TextStyle(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          if (!mismatch)
            for (final note in notes) ...[
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.info_outline_rounded,
                      size: 15,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      note,
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 12.5,
                        height: 1.4,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          if (mismatch) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onSwitch,
                icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                label: Text(
                  formIsFixed
                      ? 'Use the Additional form'
                      : 'Use the Fixed form',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
