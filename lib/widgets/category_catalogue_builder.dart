import 'package:flutter/widgets.dart';

import '../models/app_category.dart';
import '../models/category_catalogue.dart';
import '../services/category_service.dart';

/// Rebuilds [builder] whenever the administrator changes the catalogue.
///
/// Until the first snapshot arrives, and if the stream fails, the seeded
/// defaults are passed so icons and names always resolve.
class CategoryCatalogueBuilder extends StatefulWidget {
  const CategoryCatalogueBuilder({
    required this.builder,
    this.stream,
    super.key,
  });

  final Widget Function(BuildContext context, CategoryCatalogue catalogue)
  builder;

  /// Injected by tests; the app reads the `categories` collection.
  final Stream<List<Category>>? stream;

  @override
  State<CategoryCatalogueBuilder> createState() =>
      _CategoryCatalogueBuilderState();
}

class _CategoryCatalogueBuilderState extends State<CategoryCatalogueBuilder> {
  Stream<List<Category>>? _stream;

  @override
  void initState() {
    super.initState();
    try {
      _stream = widget.stream ?? CategoryService().watchCategories();
    } catch (_) {
      // Firebase is not available (for example in a widget test).
      _stream = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final stream = _stream;
    if (stream == null) {
      return widget.builder(context, CategoryCatalogue.defaults);
    }

    return StreamBuilder<List<Category>>(
      stream: stream,
      builder: (context, snapshot) {
        final catalogue = snapshot.hasData
            ? CategoryCatalogue.fromStored(snapshot.data!)
            : CategoryCatalogue.defaults;
        return widget.builder(context, catalogue);
      },
    );
  }
}
