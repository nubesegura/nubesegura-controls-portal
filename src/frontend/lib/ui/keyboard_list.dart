import 'package:material_ui/material_ui.dart';

/// A list that takes the keyboard focus, shows it, and scrolls with the arrow
/// and page keys.
class KeyboardList extends StatefulWidget {
  const KeyboardList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.autofocus = true,
    this.padding,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final bool autofocus;

  /// Room for what floats over the list.
  final EdgeInsets? padding;

  @override
  State<KeyboardList> createState() => _KeyboardListState();
}

class _KeyboardListState extends State<KeyboardList> {
  final ScrollController _controller = ScrollController();
  bool _focused = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The scroll keys look for this controller from the focused widget.
    return PrimaryScrollController(
      controller: _controller,
      child: Focus(
        autofocus: widget.autofocus,
        onFocusChange: (bool focused) => setState(() => _focused = focused),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            border: Border.all(
              width: 2,
              color: _focused
                  ? Theme.of(context).colorScheme.primary
                  : Colors.transparent,
            ),
          ),
          // Rows paint their focus and ink here, also while the page moves.
          child: Material(
            type: MaterialType.transparency,
            child: ListView.builder(
              controller: _controller,
              padding: widget.padding,
              itemCount: widget.itemCount,
              itemBuilder: widget.itemBuilder,
            ),
          ),
        ),
      ),
    );
  }
}
