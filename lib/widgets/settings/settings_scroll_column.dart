import 'package:flutter/material.dart';

import '../../services/theme_service.dart';

/// One scrollable settings column with overflow affordances.
///
/// The settings modal deliberately hides scrollbars (glass aesthetic), but
/// clipped content then gives no hint that scrolling exists. This wrapper
/// restores the missing signal:
/// - a soft gradient fade + gently bobbing chevron at the bottom edge while
///   more content lies below,
/// - a matching top fade once the column has been scrolled down.
///
/// Both indicators animate away exactly when the content ends, so "there is
/// nothing more" is also communicated — no scrollbar chrome needed.
class SettingsScrollColumn extends StatefulWidget {
  final Widget child;

  const SettingsScrollColumn({super.key, required this.child});

  @override
  State<SettingsScrollColumn> createState() => _SettingsScrollColumnState();
}

class _SettingsScrollColumnState extends State<SettingsScrollColumn>
    with SingleTickerProviderStateMixin {
  final ScrollController _controller = ScrollController();
  bool _canScrollDown = false;
  bool _canScrollUp = false;

  late final AnimationController _bobController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  late final Animation<double> _bobOffset = Tween<double>(
    begin: 0,
    end: 3,
  ).animate(CurvedAnimation(parent: _bobController, curve: Curves.easeInOut));

  @override
  void initState() {
    super.initState();
    _controller.addListener(_updateFromController);
    // Measure after first layout — overflow only exists once the child is
    // laid out inside the viewport.
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateFromController());
  }

  @override
  void dispose() {
    _controller.dispose();
    _bobController.dispose();
    super.dispose();
  }

  void _updateFromController() {
    if (!_controller.hasClients) return;
    final position = _controller.position;
    final canDown =
        position.maxScrollExtent > 0 && position.pixels < position.maxScrollExtent - 1;
    final canUp = position.pixels > 1;
    if (canDown != _canScrollDown || canUp != _canScrollUp) {
      setState(() {
        _canScrollDown = canDown;
        _canScrollUp = canUp;
      });
    }
  }

  bool _onScrollNotification(ScrollNotification notification) {
    _updateFromController();
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Match the modal surface so the fade melts into the dialog background.
    final fadeColor = colors.surface;

    Widget fade({required bool up}) {
      return IgnorePointer(
        child: AnimatedOpacity(
          opacity: (up ? _canScrollUp : _canScrollDown) ? 1 : 0,
          duration: const Duration(milliseconds: 160),
          child: Container(
            height: up ? 30 : 44,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: up ? Alignment.topCenter : Alignment.bottomCenter,
                end: up ? Alignment.bottomCenter : Alignment.topCenter,
                colors: [
                  fadeColor.withAlpha(235),
                  fadeColor.withAlpha(0),
                ],
              ),
            ),
            child: up
                ? null
                : Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: AnimatedBuilder(
                        animation: _bobOffset,
                        builder: (ctx, _) => Transform.translate(
                          offset: Offset(0, _bobOffset.value),
                          child: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 16,
                            color: colors.textSecondary.withAlpha(170),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      );
    }

    return Stack(
      children: [
        Positioned.fill(
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScrollNotification,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(
                context,
              ).copyWith(scrollbars: false),
              child: SingleChildScrollView(
                controller: _controller,
                child: widget.child,
              ),
            ),
          ),
        ),
        Positioned(top: 0, left: 0, right: 0, child: fade(up: true)),
        Positioned(bottom: 0, left: 0, right: 0, child: fade(up: false)),
      ],
    );
  }
}
