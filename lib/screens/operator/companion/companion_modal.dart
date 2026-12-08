import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../services/companion_service.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

/// Operator-facing control panel for the local-network companion.
///
/// Two deliberate states: an invitation when it is off, and a pairing console
/// when it is live. The QR is the hero, the PIN is the fallback, and the two
/// modes are visible before the operator turns anything on.
class CompanionModal extends StatefulWidget {
  const CompanionModal({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      barrierColor: ChancelColors.modalBarrier,
      builder: (_) => const CompanionModal(),
    );
  }

  @override
  State<CompanionModal> createState() => _CompanionModalState();
}

class _CompanionModalState extends State<CompanionModal> {
  @override
  void initState() {
    super.initState();
    unawaited(CompanionService.instance.init());
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return ListenableBuilder(
      listenable: CompanionService.instance,
      builder: (context, _) {
        final service = CompanionService.instance;
        return GlassModalShell(
          icon: Icon(
            Icons.phone_iphone_rounded,
            size: 18,
            color: colors.goldPrimary,
          ),
          title: 'Stage & Remote',
          subtitle: 'Your phone becomes the stage display and handheld remote.',
          width: 700,
          maxHeight: 780,
          scrollable: true,
          body: _buildBody(service),
          actions: _buildActions(context, service),
        );
      },
    );
  }

  List<Widget> _buildActions(BuildContext context, CompanionService service) {
    if (!service.isLoaded || service.isBusy) {
      return [
        GlassButton(
          label: 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ];
    }
    if (service.isRunning) {
      return [
        GlassButton(
          label: 'Done',
          isPrimary: true,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ];
    }
    if (service.isEnabled) {
      return [
        GlassButton(
          label: 'Turn off',
          onPressed: () => service.setEnabled(false),
        ),
        const SizedBox(width: 8),
        GlassButton(
          label: 'Try again',
          isPrimary: true,
          onPressed: () => service.retry(),
        ),
      ];
    }
    return [
      GlassButton(label: 'Close', onPressed: () => Navigator.of(context).pop()),
      const SizedBox(width: 8),
      GlassButton(
        label: 'Turn on companion',
        icon: const Icon(Icons.wifi_tethering_rounded, size: 14),
        isPrimary: true,
        onPressed: () => service.setEnabled(true),
      ),
    ];
  }

  Widget _buildBody(CompanionService service) {
    if (!service.isLoaded) {
      return const _LoadingState(label: 'Loading companion settings…');
    }
    if (service.isBusy) {
      return _LoadingState(
        label: service.isEnabled
            ? 'Starting companion…'
            : 'Stopping companion…',
      );
    }
    if (service.isRunning) {
      return _LiveBody(service: service);
    }
    return _OffBody(service: service);
  }
}

// ── Off state ──────────────────────────────────────────────────────────────

class _OffBody extends StatelessWidget {
  final CompanionService service;

  const _OffBody({required this.service});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (service.error != null) ...[
          _ErrorBanner(service: service),
          const SizedBox(height: 16),
        ],
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 540;
            const preview = _PhonePreview();
            const copy = _OffCopy();

            if (!wide) {
              return const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [preview, SizedBox(height: 24), copy],
              );
            }
            return const Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                preview,
                SizedBox(width: 28),
                Expanded(child: copy),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        const _LockNote(),
      ],
    );
  }
}

class _OffCopy extends StatelessWidget {
  const _OffCopy();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Stage in their pocket.',
          style: OutfitStyle.get(
            fontSize: 25,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
            height: 1.05,
            color: colors.textPrimary,
          ),
        ),
        const SizedBox(height: 9),
        Text(
          'Turn any phone or tablet into a wireless stage display or handheld '
          'remote. No app to install, no cloud account.',
          style: OutfitStyle.get(
            fontSize: 12.5,
            height: 1.5,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (context, constraints) {
            final cards = [
              const _ModeCard(
                icon: Icons.visibility_outlined,
                title: 'Stage',
                body: 'Current lyric, next line, key and clock.',
              ),
              const _ModeCard(
                icon: Icons.touch_app_outlined,
                title: 'Remote',
                body: 'Next, previous, black, clear and on-air.',
              ),
            ];
            if (constraints.maxWidth < 380) {
              return Column(
                children: [cards[0], const SizedBox(height: 8), cards[1]],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: cards[0]),
                const SizedBox(width: 8),
                Expanded(child: cards[1]),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        Text(
          'Takes about ten seconds. Turn it off whenever you like.',
          style: OutfitStyle.get(fontSize: 10.5, color: colors.textMuted),
        ),
      ],
    );
  }
}

class _ModeCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;

  const _ModeCard({
    required this.icon,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceGlass.withAlpha(28),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: colors.goldPrimary),
              const SizedBox(width: 6),
              Text(
                title,
                style: OutfitStyle.get(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            body,
            style: OutfitStyle.get(
              fontSize: 10.5,
              height: 1.4,
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// A miniature, truthful stage view. It shows the operator what the phone will
/// actually look like instead of describing it with another paragraph.
class _PhonePreview extends StatelessWidget {
  const _PhonePreview();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      width: 158,
      height: 300,
      decoration: BoxDecoration(
        color: const Color(0xFF060606),
        borderRadius: BorderRadius.circular(27),
        border: Border.all(color: colors.goldPrimary.withAlpha(55), width: 1.3),
        boxShadow: [
          BoxShadow(
            color: colors.goldPrimary.withAlpha(24),
            blurRadius: 36,
            spreadRadius: 2,
          ),
          BoxShadow(
            color: Colors.black.withAlpha(120),
            blurRadius: 24,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: Column(
          children: [
            const SizedBox(height: 9),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFF272727),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 13),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'VERSE 1',
                          style: OutfitStyle.get(
                            fontSize: 7.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.1,
                            color: colors.goldPrimary,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colors.goldPrimary.withAlpha(16),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'ON AIR',
                            style: OutfitStyle.get(
                              fontSize: 5.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              color: colors.goldPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Amazing grace,\nhow sweet the sound',
                      style: OutfitStyle.get(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        height: 1.18,
                        letterSpacing: -0.2,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      'That saved a wretch\nlike me',
                      style: OutfitStyle.get(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        height: 1.18,
                        letterSpacing: -0.2,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(height: 1, color: colors.border.withAlpha(50)),
                    const SizedBox(height: 9),
                    Text(
                      'NEXT',
                      style: OutfitStyle.get(
                        fontSize: 6.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                        color: colors.goldPrimary,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'Amazing grace, amazing grace',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: OutfitStyle.get(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                        color: colors.textMuted,
                      ),
                    ),
                    Text(
                      'How sweet the sound',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: OutfitStyle.get(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                        color: colors.textMuted,
                      ),
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Amazing Grace',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: OutfitStyle.get(
                              fontSize: 8,
                              fontWeight: FontWeight.w700,
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colors.goldPrimary.withAlpha(12),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: colors.goldPrimary.withAlpha(45),
                            ),
                          ),
                          child: Text(
                            'KEY G',
                            style: OutfitStyle.get(
                              fontSize: 6,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                              color: colors.goldPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 9),
                    Center(
                      child: Container(
                        width: 38,
                        height: 3,
                        decoration: BoxDecoration(
                          color: const Color(0xFF2A2A2A),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                    const SizedBox(height: 9),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Live state ─────────────────────────────────────────────────────────────

class _LiveBody extends StatelessWidget {
  final CompanionService service;

  const _LiveBody({required this.service});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (service.error != null) ...[
          _ErrorBanner(service: service),
          const SizedBox(height: 14),
        ],
        _LiveStatusBar(service: service),
        const SizedBox(height: 18),
        if (service.baseUrl.isEmpty)
          _NoNetworkCard(service: service)
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 560;
              final qr = _QrHero(service: service);
              final details = _LiveDetails(service: service);

              if (!wide) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [qr, const SizedBox(height: 20), details],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  qr,
                  const SizedBox(width: 24),
                  Expanded(child: details),
                ],
              );
            },
          ),
        const SizedBox(height: 16),
        const _FlowHint(),
        const SizedBox(height: 12),
        const _LockNote(),
      ],
    );
  }
}

class _LiveStatusBar extends StatelessWidget {
  final CompanionService service;

  const _LiveStatusBar({required this.service});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.only(left: 12, right: 4),
      decoration: BoxDecoration(
        color: colors.goldPrimary.withAlpha(9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.goldPrimary.withAlpha(35)),
      ),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colors.emeraldLive,
              boxShadow: [
                BoxShadow(
                  color: colors.emeraldLive.withAlpha(130),
                  blurRadius: 7,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'LIVE',
            style: OutfitStyle.get(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              color: colors.goldPrimary,
            ),
          ),
          const SizedBox(width: 9),
          Text(
            service.connectedCount == 1
                ? '1 device connected'
                : '${service.connectedCount} devices connected',
            style: OutfitStyle.get(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: colors.textSecondary,
            ),
          ),
          const Spacer(),
          if (service.isBusy)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            Switch(
              value: service.isEnabled,
              activeThumbColor: colors.goldPrimary,
              onChanged: service.setEnabled,
            ),
        ],
      ),
    );
  }
}

class _QrHero extends StatelessWidget {
  final CompanionService service;

  const _QrHero({required this.service});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'SCAN TO PAIR',
          style: OutfitStyle.get(
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
            color: colors.goldPrimary,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: colors.goldPrimary.withAlpha(70),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: colors.goldPrimary.withAlpha(26),
                blurRadius: 32,
                spreadRadius: 3,
              ),
              BoxShadow(
                color: Colors.black.withAlpha(80),
                blurRadius: 18,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: QrImageView(
            data: service.baseUrl,
            size: 156,
            version: QrVersions.auto,
            gapless: true,
            backgroundColor: Colors.white,
            eyeStyle: const QrEyeStyle(
              eyeShape: QrEyeShape.square,
              color: Color(0xFF0F172A),
            ),
            dataModuleStyle: const QrDataModuleStyle(
              dataModuleShape: QrDataModuleShape.square,
              color: Color(0xFF0F172A),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.check_circle_outline_rounded,
              size: 12,
              color: colors.emeraldLive,
            ),
            const SizedBox(width: 5),
            Text(
              'No app to install',
              style: OutfitStyle.get(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: colors.textMuted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          'Works in your browser',
          style: OutfitStyle.get(fontSize: 9.5, color: colors.textMuted),
        ),
      ],
    );
  }
}

class _LiveDetails extends StatelessWidget {
  final CompanionService service;

  const _LiveDetails({required this.service});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Eyebrow('OPEN ON YOUR PHONE'),
        const SizedBox(height: 6),
        _UrlPill(service: service),
        const SizedBox(height: 14),
        const _Eyebrow('PAIRING CODE'),
        const SizedBox(height: 6),
        Row(
          children: [
            ...service.pin
                .split('')
                .map(
                  (digit) => Container(
                    width: 36,
                    height: 44,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(
                      color: colors.goldPrimary.withAlpha(10),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: colors.goldPrimary.withAlpha(55),
                      ),
                    ),
                    child: Center(
                      child: Text(
                        digit,
                        style: FiraCodeStyle.get(
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                          color: colors.goldPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
            const Spacer(),
            GlassIconButton(
              icon: Icons.refresh_rounded,
              size: 30,
              iconSize: 16,
              tooltip: 'New code (disconnects paired devices)',
              onPressed: service.regeneratePin,
            ),
          ],
        ),
        const SizedBox(height: 14),
        const _Eyebrow('CONNECTED'),
        const SizedBox(height: 6),
        Row(
          children: [
            _ModeCountChip(
              icon: Icons.visibility_outlined,
              label: 'Stage',
              count: service.stageCount,
            ),
            const SizedBox(width: 8),
            _ModeCountChip(
              icon: Icons.touch_app_outlined,
              label: 'Remote',
              count: service.remoteCount,
            ),
          ],
        ),
        if (service.addresses.length > 1) ...[
          const SizedBox(height: 14),
          GlassSelect<String>(
            label: 'Network address',
            value: service.selectedAddress,
            items: service.addresses
                .map(
                  (address) => GlassSelectItem(value: address, label: address),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) service.setAddress(value);
            },
          ),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(Icons.wifi_rounded, size: 12, color: colors.textMuted),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                'Same Wi-Fi as this computer',
                style: OutfitStyle.get(fontSize: 10.5, color: colors.textMuted),
              ),
            ),
            TextButton(
              onPressed: service.refreshAddresses,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 28),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                'Refresh',
                style: OutfitStyle.get(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _UrlPill extends StatelessWidget {
  final CompanionService service;

  const _UrlPill({required this.service});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      height: 38,
      padding: const EdgeInsets.only(left: 10, right: 2),
      decoration: BoxDecoration(
        color: colors.surfaceGlass.withAlpha(28),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Row(
        children: [
          Icon(Icons.link_rounded, size: 14, color: colors.textMuted),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              service.baseUrl,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: FiraCodeStyle.get(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: colors.textPrimary,
              ),
            ),
          ),
          GlassIconButton(
            icon: Icons.copy_rounded,
            size: 28,
            iconSize: 13,
            tooltip: 'Copy address',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: service.baseUrl));
              GlassSnackbar.show(
                context,
                type: SnackType.success,
                title: 'Address copied',
                message: service.baseUrl,
              );
            },
          ),
          GlassIconButton(
            icon: Icons.open_in_new_rounded,
            size: 28,
            iconSize: 13,
            tooltip: 'Open on this computer',
            onPressed: () {
              unawaited(
                launchUrl(
                  Uri.parse(service.baseUrl),
                  mode: LaunchMode.externalApplication,
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ModeCountChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final int count;

  const _ModeCountChip({
    required this.icon,
    required this.label,
    required this.count,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final active = count > 0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: active
            ? colors.goldPrimary.withAlpha(10)
            : colors.surfaceGlass.withAlpha(20),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: active
              ? colors.goldPrimary.withAlpha(45)
              : colors.borderSubtle,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 12,
            color: active ? colors.goldPrimary : colors.textMuted,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: OutfitStyle.get(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: active ? colors.goldPrimary : colors.textMuted,
            ),
          ),
          if (active) ...[
            const SizedBox(width: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: colors.goldPrimary.withAlpha(20),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '$count',
                style: OutfitStyle.get(
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  color: colors.goldPrimary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FlowHint extends StatelessWidget {
  const _FlowHint();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Divider(height: 1, color: colors.border.withAlpha(25)),
        const SizedBox(height: 10),
        Row(
          children: [
            const _FlowStep(number: '1', label: 'Scan'),
            _FlowArrow(),
            const _FlowStep(number: '2', label: 'Enter code'),
            _FlowArrow(),
            const _FlowStep(number: '3', label: 'Choose mode'),
          ],
        ),
      ],
    );
  }
}

class _FlowStep extends StatelessWidget {
  final String number;
  final String label;

  const _FlowStep({required this.number, required this.label});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 16,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors.goldPrimary.withAlpha(14),
            shape: BoxShape.circle,
            border: Border.all(color: colors.goldPrimary.withAlpha(45)),
          ),
          child: Text(
            number,
            style: OutfitStyle.get(
              fontSize: 8.5,
              fontWeight: FontWeight.w800,
              color: colors.goldPrimary,
            ),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: OutfitStyle.get(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: colors.textMuted,
          ),
        ),
      ],
    );
  }
}

class _FlowArrow extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 7),
      child: Icon(
        Icons.arrow_forward_rounded,
        size: 11,
        color: context.colors.textMuted,
      ),
    );
  }
}

class _NoNetworkCard extends StatelessWidget {
  final CompanionService service;

  const _NoNetworkCard({required this.service});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceGlass.withAlpha(24),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Row(
        children: [
          Icon(Icons.wifi_off_rounded, size: 18, color: colors.goldPrimary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'No Wi-Fi or Ethernet address found. Connect this computer to '
              'the church network, then refresh.',
              style: OutfitStyle.get(
                fontSize: 12,
                height: 1.4,
                color: colors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          GlassButton(label: 'Refresh', onPressed: service.refreshAddresses),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final CompanionService service;

  const _ErrorBanner({required this.service});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.roseDanger.withAlpha(10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.roseDanger.withAlpha(35)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, size: 16, color: colors.roseDanger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              service.error ?? 'The companion could not start.',
              style: OutfitStyle.get(
                fontSize: 11.5,
                height: 1.4,
                color: colors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LockNote extends StatelessWidget {
  const _LockNote();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Row(
      children: [
        Icon(Icons.lock_outline_rounded, size: 12, color: colors.textMuted),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            'Local network only. No cloud account, no library access.',
            style: OutfitStyle.get(fontSize: 10.5, color: colors.textMuted),
          ),
        ),
      ],
    );
  }
}

class _Eyebrow extends StatelessWidget {
  final String text;

  const _Eyebrow(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: OutfitStyle.get(
        fontSize: 9.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.1,
        color: context.colors.textSecondary,
      ),
    );
  }
}

class _LoadingState extends StatelessWidget {
  final String label;

  const _LoadingState({required this.label});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation(colors.goldPrimary),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            label,
            style: OutfitStyle.get(fontSize: 11.5, color: colors.textSecondary),
          ),
        ],
      ),
    );
  }
}
