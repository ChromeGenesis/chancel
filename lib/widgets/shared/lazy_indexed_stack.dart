import 'package:flutter/material.dart';

/// An [IndexedStack] that builds each child only when it is first shown.
///
/// The operator console keeps five workspaces alive so switching tabs never
/// loses scroll position, selection or search text. A plain IndexedStack pays
/// for that by building and laying out every workspace — media grids, their
/// image decodes, the song list — before the operator has visited any of them.
///
/// This keeps the same keep-alive contract after activation (a built child
/// stays in the tree and keeps its state) while deferring the cost of a
/// workspace until the first time it is opened. Inactive children are cheap
/// placeholders, not live trees.
class LazyIndexedStack extends StatefulWidget {
  final int index;
  final List<Widget> children;
  final AlignmentGeometry alignment;

  const LazyIndexedStack({
    super.key,
    required this.index,
    required this.children,
    this.alignment = AlignmentDirectional.topStart,
  });

  @override
  State<LazyIndexedStack> createState() => _LazyIndexedStackState();
}

class _LazyIndexedStackState extends State<LazyIndexedStack> {
  final Set<int> _activated = {};

  @override
  void initState() {
    super.initState();
    _activated.add(widget.index);
  }

  @override
  void didUpdateWidget(LazyIndexedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    _activated.add(widget.index);
  }

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: widget.index,
      alignment: widget.alignment,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          if (_activated.contains(i))
            widget.children[i]
          else
            const SizedBox.shrink(),
      ],
    );
  }
}
