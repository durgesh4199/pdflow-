import 'package:flutter/material.dart';

import '../theme/nocturne.dart';
import '../theme/pdflow_theme.dart';

/// The search bar: raised fill, divider hairline, radius `md`, leading glyph.
///
/// Height is a parameter because the spec draws it at 40 on the component sheet
/// and 38 inside the phone frame.
class PfSearchField extends StatefulWidget {
  const PfSearchField({
    super.key,
    this.hintText = 'Search your files',
    this.value = '',
    this.onChanged,
    this.height = 38,
    this.autofocus = false,
  });

  final String hintText;

  /// Current query. Kept external so the controller owns the search state.
  final String value;

  final ValueChanged<String>? onChanged;
  final double height;
  final bool autofocus;

  @override
  State<PfSearchField> createState() => _PfSearchFieldState();
}

class _PfSearchFieldState extends State<PfSearchField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.value,
  );

  @override
  void didUpdateWidget(PfSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Only push external changes down; typing already updated the field, and
    // reassigning would move the caret to the end mid-word.
    if (widget.value != _controller.text) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    height: widget.height,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: BoxDecoration(
      color: Nocturne.surfaceRaised,
      borderRadius: Nocturne.borderMd,
      border: Border.all(color: Nocturne.divider),
    ),
    child: Row(
      children: [
        const Icon(Icons.search, size: 15, color: Nocturne.textDisabled),
        const SizedBox(width: Nocturne.space3),
        Expanded(
          child: TextField(
            controller: _controller,
            onChanged: widget.onChanged,
            autofocus: widget.autofocus,
            textInputAction: TextInputAction.search,
            cursorColor: Nocturne.accent,
            cursorWidth: 1.5,
            style: PdflowType.body.copyWith(fontSize: 13),
            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: EdgeInsets.zero,
              hintText: widget.hintText,
              hintStyle: PdflowType.body.copyWith(
                fontSize: 13,
                color: Nocturne.textDisabled,
              ),
            ),
          ),
        ),
        if (widget.value.isNotEmpty)
          GestureDetector(
            onTap: () {
              _controller.clear();
              widget.onChanged?.call('');
            },
            behavior: HitTestBehavior.opaque,
            child: const Padding(
              padding: EdgeInsets.only(left: Nocturne.space2),
              child: Icon(
                Icons.close,
                size: 15,
                color: Nocturne.textSecondary,
              ),
            ),
          ),
      ],
    ),
  );
}
