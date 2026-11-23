import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../core/theme/app_colors.dart';

class SignVerseSearchField extends StatefulWidget {
  const SignVerseSearchField({
    super.key,
    required this.controller,
    required this.hint,
    this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;

  @override
  State<SignVerseSearchField> createState() => _SignVerseSearchFieldState();
}

class _SignVerseSearchFieldState extends State<SignVerseSearchField> {
  final _focusNode = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focusNode
        .addListener(() => setState(() => _focused = _focusNode.hasFocus));
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: (_focused
                    ? AppColors.primaryLavender
                    : AppColors.darkText)
                .withValues(alpha: _focused ? 0.16 : 0.05),
            blurRadius: _focused ? 20 : 10,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: TextField(
        controller: widget.controller,
        focusNode: _focusNode,
        decoration: InputDecoration(
          hintText: widget.hint,
          prefixIcon: Icon(
            Icons.search_rounded,
            color:
                _focused ? AppColors.primaryLavender : AppColors.secondaryText,
          ),
          suffixIcon: widget.controller.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  color: AppColors.secondaryText,
                  onPressed: () {
                    widget.controller.clear();
                    widget.onChanged?.call('');
                    setState(() {});
                  },
                )
              : Icon(
                  Icons.tune_rounded,
                  color: AppColors.secondaryText.withValues(alpha: 0.7),
                  size: 20,
                ),
          filled: true,
          fillColor: AppColors.white.withValues(alpha: 0.92),
          contentPadding: const EdgeInsets.symmetric(vertical: 16),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(24),
            borderSide: BorderSide(
              color: _focused
                  ? AppColors.primaryLavender.withValues(alpha: 0.45)
                  : AppColors.cardBorder,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(24),
            borderSide: const BorderSide(
              color: AppColors.primaryLavender,
              width: 1.6,
            ),
          ),
        ),
        onChanged: (v) {
          widget.onChanged?.call(v);
          setState(() {});
        },
      ),
    ).animate().fadeIn(delay: 120.ms).slideY(begin: 0.06, end: 0);
  }
}
