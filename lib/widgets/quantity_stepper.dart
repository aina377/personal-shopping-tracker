import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// Quantity input drawn as "−  1  +". Tapping − or + changes the number by
/// one; the number itself can still be typed for a large quantity.
///
/// It is a form field: [validator] defaults to "at least 1", and the error
/// shows under the control like any other field. The value lives in
/// [controller] as text, the same as the plain text field it replaces.
class QuantityStepper extends StatefulWidget {
  const QuantityStepper({
    required this.controller,
    this.min = 1,
    this.max = 999,
    this.enabled = true,
    this.onChanged,
    this.validator,
    this.height = 56,
    super.key,
  });

  final TextEditingController controller;
  final int min;
  final int max;
  final bool enabled;

  /// Called with the new text after a tap or a keystroke.
  final ValueChanged<String>? onChanged;
  final FormFieldValidator<String>? validator;
  final double height;

  static const String defaultError = 'Enter a quantity of at least 1';

  @override
  State<QuantityStepper> createState() => _QuantityStepperState();
}

class _QuantityStepperState extends State<QuantityStepper> {
  final _fieldKey = GlobalKey<FormFieldState<String>>();

  int? get _value => int.tryParse(widget.controller.text.trim());

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_sync);
  }

  @override
  void didUpdateWidget(QuantityStepper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_sync);
      widget.controller.addListener(_sync);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_sync);
    super.dispose();
  }

  /// Keeps the form field value, and with it validation, in step with the
  /// controller whether the change came from a tap or from the keyboard.
  void _sync() {
    final field = _fieldKey.currentState;
    if (field != null && field.value != widget.controller.text) {
      field.didChange(widget.controller.text);
    }
    if (mounted) setState(() {});
  }

  void _step(int delta) {
    final current = _value ?? widget.min - delta;
    final next = (current + delta).clamp(widget.min, widget.max);
    final text = '$next';
    widget.controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    widget.onChanged?.call(text);
  }

  String? _validate(String? value) {
    final custom = widget.validator;
    if (custom != null) return custom(value);
    final quantity = int.tryParse((value ?? '').trim());
    return quantity == null || quantity < widget.min
        ? QuantityStepper.defaultError
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final value = _value;
    final canDecrease = widget.enabled && (value == null || value > widget.min);
    final canIncrease = widget.enabled && (value == null || value < widget.max);

    return FormField<String>(
      key: _fieldKey,
      initialValue: widget.controller.text,
      validator: _validate,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      builder: (field) {
        final hasError = field.hasError;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: widget.height,
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(
                  color: hasError ? AppColors.danger : AppColors.border,
                  width: 1.2,
                ),
              ),
              child: Row(
                children: [
                  _StepButton(
                    icon: Icons.remove_rounded,
                    tooltip: 'Decrease quantity',
                    onPressed: canDecrease ? () => _step(-1) : null,
                  ),
                  Expanded(
                    child: TextField(
                      controller: widget.controller,
                      enabled: widget.enabled,
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(
                          '${widget.max}'.length,
                        ),
                      ],
                      onChanged: widget.onChanged,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                      decoration: const InputDecoration(
                        isDense: true,
                        filled: false,
                        contentPadding: EdgeInsets.zero,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        focusedErrorBorder: InputBorder.none,
                      ),
                    ),
                  ),
                  _StepButton(
                    icon: Icons.add_rounded,
                    tooltip: 'Increase quantity',
                    onPressed: canIncrease ? () => _step(1) : null,
                  ),
                ],
              ),
            ),
            if (hasError)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 4, 0),
                child: Text(
                  field.errorText!,
                  style: const TextStyle(
                    color: AppColors.danger,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      height: double.infinity,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, size: 22),
        color: AppColors.primaryDeep,
        disabledColor: AppColors.hint,
        padding: EdgeInsets.zero,
      ),
    );
  }
}
