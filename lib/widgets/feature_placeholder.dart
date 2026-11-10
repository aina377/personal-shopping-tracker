import 'package:flutter/material.dart';

/// Shown by a screen whose behaviour is still being built.
///
/// It exists so routing, navigation and Firestore rules can be tested now,
/// and so each phase 2 feature has one file to replace instead of touching
/// `main.dart`.
class FeaturePlaceholder extends StatelessWidget {
  const FeaturePlaceholder({
    required this.title,
    required this.useCase,
    required this.description,
    super.key,
  });

  final String title;

  /// Use case identifier from the SRS, for example "UCD003".
  final String useCase;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.construction_outlined, size: 56),
              const SizedBox(height: 16),
              Text(
                useCase,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                description,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
