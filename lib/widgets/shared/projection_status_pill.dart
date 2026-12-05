import 'package:flutter/material.dart';

import '../../services/display_service.dart';
import '../../services/theme_service.dart';
import 'live_badge.dart';
import 'text_style_cache.dart';

/// Compact, animated projection status for the operator header.
///
/// Shows whether the projector window is on air, which display it targets,
/// and doubles as the F5 toggle. Reads [DisplayService] directly so the pill
/// follows hot-plug events and window state without another state copy.
class ProjectionStatusPill extends StatefulWidget {
  final VoidCallback onToggle;

  const ProjectionStatusPill({super.key, required this.onToggle});

  @override
  State<ProjectionStatusPill> createState() => _ProjectionStatusPillState();
}

class _ProjectionStatusPillState extends State<ProjectionStatusPill>
    with SingleTickerProviderStateMixin {
  final DisplayService _display = DisplayService.instance;

  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  /// DisplayService also notifies for unrelated refreshes (~4 Hz); rebuild
  /// only when the values this pill paints actually change.
  String? _signature;

  @override
  void initState() {
    super.initState();
    _signature = _currentSignature();
    if (_display.isProjectorActive) _pulse.repeat();
    _display.addListener(_onDisplayChanged);
  }

  @override
  void dispose() {
    _display.removeListener(_onDisplayChanged);
    _pulse.dispose();
    super.dispose();
  }

  String _currentSignature() {
    final target = _display.selectedDisplay;
    return '${_display.isProjectorActive}|${_display.isMultiScreen}|'
        '${target == null ? '' : displayIdentity(target)}';
  }

  void _onDisplayChanged() {
    if (!mounted) return;
    final signature = _currentSignature();
    if (signature == _signature) return;
    final wasActive = _signature?.startsWith('true') ?? false;
    _signature = signature;
    final active = _display.isProjectorActive;
    if (active && !wasActive) {
      _pulse.repeat();
    } else if (!active && wasActive) {
      _pulse.stop();
      _pulse.value = 0;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final active = _display.isProjectorActive;
    final target = _display.selectedDisplay;
    final hasTarget = target != null;

    final detail = active
        ? '${target?.name ?? 'External display'} · '
            '${target?.size.width.toInt() ?? 0}×${target?.size.height.toInt() ?? 0}'
        : hasTarget
            ? '${target.name} · F5 to project'
            : 'Connect a second display';

    return Tooltip(
      message: active
          ? 'Projecting to ${target?.name ?? 'external display'} — press F5 to stop'
          : 'Projector is off — press F5 to start',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: widget.onToggle,
          child: AnimatedBuilder(
            animation: _pulse,
            builder: (context, _) {
              final t = _pulse.value;
              final wave = t < 0.5 ? t * 2 : (1 - t) * 2;
              final glow = (30 + 90 * wave).toInt();
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceGlass.withAlpha(active ? 130 : 80),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: active
                        ? colors.emeraldLive.withAlpha(90 + glow)
                        : colors.border.withAlpha(60),
                  ),
                  boxShadow: active
                      ? [
                          BoxShadow(
                            color: colors.emeraldLive.withAlpha(glow),
                            blurRadius: 8 + 8 * wave,
                          ),
                        ]
                      : null,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LiveBadge(
                      label: active
                          ? 'PROJECTING'
                          : (hasTarget ? 'READY' : 'NO OUTPUT'),
                      margin: EdgeInsets.zero,
                      fontSize: 8,
                      showDot: true,
                      color: active
                          ? colors.live
                          : colors.surfaceVariant.withAlpha(140),
                      textColor: active
                          ? colors.liveBadgeText
                          : (hasTarget ? colors.textGold : colors.textMuted),
                      dotColor: active
                          ? colors.liveBadgeText
                          : (hasTarget ? colors.goldPrimary : colors.textMuted),
                    ),
                    const SizedBox(height: 3),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 170),
                      child: Text(
                        detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: OutfitStyle.get(
                          fontSize: 9,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
