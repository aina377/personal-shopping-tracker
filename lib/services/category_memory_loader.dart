import '../models/category_memory.dart';
import 'expense_service.dart';

/// Reads the student's expenses and learns their category choices from them.
/// A student whose expenses cannot be read simply gets no suggestions from
/// memory, so this never throws.
Future<CategoryMemory> loadCategoryMemory(
  String studentId, {
  ExpenseService? service,
}) async {
  try {
    final expenses = await (service ?? ExpenseService()).fetchStudentExpenses(
      studentId,
    );
    return CategoryMemory.fromExpenses(expenses);
  } catch (_) {
    return CategoryMemory.empty;
  }
}
