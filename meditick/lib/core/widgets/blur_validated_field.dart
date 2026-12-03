import 'package:flutter/material.dart';

/// Wraps a [TextFormField] so validation fires after the user leaves the field
/// (`onFocusChange` blur) and then clears live as the user corrects input.
class BlurValidatedField extends StatefulWidget {
  const BlurValidatedField({
    super.key,
    required this.controller,
    required this.decoration,
    this.validator,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.autofillHints,
    this.obscureText = false,
    this.onChanged,
    this.onFieldSubmitted,
  });

  final TextEditingController controller;
  final InputDecoration decoration;
  final FormFieldValidator<String>? validator;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final Iterable<String>? autofillHints;
  final bool obscureText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onFieldSubmitted;

  @override
  State<BlurValidatedField> createState() => _BlurValidatedFieldState();
}

class _BlurValidatedFieldState extends State<BlurValidatedField> {
  final _fieldKey = GlobalKey<FormFieldState<String>>();
  bool _hasBlurred = false;

  @override
  Widget build(BuildContext context) {
    return Focus(
      onFocusChange: (hasFocus) {
        if (!hasFocus && !_hasBlurred) {
          setState(() => _hasBlurred = true);
        }
        if (!hasFocus) {
          _fieldKey.currentState?.validate();
        }
      },
      child: TextFormField(
        key: _fieldKey,
        controller: widget.controller,
        decoration: widget.decoration,
        validator: widget.validator,
        autovalidateMode: _hasBlurred
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled,
        keyboardType: widget.keyboardType,
        textInputAction: widget.textInputAction,
        textCapitalization: widget.textCapitalization,
        autofillHints: widget.autofillHints,
        obscureText: widget.obscureText,
        onChanged: widget.onChanged,
        onFieldSubmitted: widget.onFieldSubmitted,
      ),
    );
  }
}
