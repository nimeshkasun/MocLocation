import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_controller.dart';
import '../services/mock_platform.dart';
import '../theme.dart';

/// Bottom card: selected place, options and the main action.
class LocationPanel extends StatelessWidget {
  final AppController app;
  final VoidCallback onStart;
  final VoidCallback onStop;
  final VoidCallback onOpenSetup;
  final VoidCallback onExportGpx;
  final VoidCallback onIosHelp;

  const LocationPanel({
    super.key,
    required this.app,
    required this.onStart,
    required this.onStop,
    required this.onOpenSetup,
    required this.onExportGpx,
    required this.onIosHelp,
  });

  @override
  Widget build(BuildContext context) {
    final p = app.selected;
    return Glass(
      opacity: 0.82,
      borderRadius: BorderRadius.circular(28),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: app.selectionIsMocked
                      ? const LinearGradient(colors: [AppColors.live, AppColors.cyan])
                      : AppColors.accentGradient,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  app.selectionIsMocked ? Icons.satellite_alt_rounded : Icons.place_rounded,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: Text(
                        p == null
                            ? 'Tap the map to drop a pin'
                            : app.resolvingAddress && app.selectedAddress == null
                                ? 'Finding address…'
                                : app.selectedLabel,
                        key: ValueKey('${app.selectedLabel}${app.resolvingAddress}'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.25),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      p == null ? 'or search for a place above' : formatLatLng(p),
                      style: const TextStyle(
                        color: AppColors.textDim,
                        fontSize: 13,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              if (p != null) ...[
                _SmallIcon(
                  icon: Icons.copy_rounded,
                  tooltip: 'Copy coordinates',
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: formatLatLng(p)));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Coordinates copied'), duration: Duration(seconds: 1)),
                    );
                  },
                ),
                _SmallIcon(
                  icon: app.selectedIsFavorite ? Icons.star_rounded : Icons.star_outline_rounded,
                  color: app.selectedIsFavorite ? AppColors.amber : null,
                  tooltip: 'Save place',
                  onTap: app.toggleFavorite,
                ),
              ],
            ],
          ),
          if (MockPlatform.supportsSystemMock) ...[
            const SizedBox(height: 14),
            _Options(app: app),
          ],
          const SizedBox(height: 16),
          _actions(context),
        ],
      ),
    );
  }

  Widget _actions(BuildContext context) {
    final p = app.selected;

    if (!MockPlatform.supportsSystemMock) {
      return Row(
        children: [
          Expanded(
            child: GradientButton(
              label: 'Export GPX',
              icon: Icons.ios_share_rounded,
              onPressed: p == null ? null : onExportGpx,
            ),
          ),
          const SizedBox(width: 10),
          _SquareButton(icon: Icons.help_outline_rounded, onTap: onIosHelp, tooltip: 'How to simulate on iOS'),
        ],
      );
    }

    if (!app.setup.ready && !app.isMocking) {
      return GradientButton(
        label: 'Finish setup to start',
        icon: Icons.tune_rounded,
        gradient: const LinearGradient(colors: [AppColors.amber, Color(0xFFFF9F5C)]),
        onPressed: onOpenSetup,
      );
    }

    if (!app.isMocking) {
      return GradientButton(
        label: 'Start mocking here',
        icon: Icons.play_arrow_rounded,
        loading: app.busy,
        onPressed: p == null ? null : onStart,
      );
    }

    if (app.selectionIsMocked || p == null) {
      return GradientButton(
        label: 'Stop mocking',
        icon: Icons.stop_rounded,
        gradient: AppColors.dangerGradient,
        loading: app.busy,
        onPressed: onStop,
      );
    }

    return Row(
      children: [
        Expanded(
          child: GradientButton(
            label: 'Teleport here',
            icon: Icons.bolt_rounded,
            loading: app.busy,
            onPressed: onStart,
          ),
        ),
        const SizedBox(width: 10),
        _SquareButton(
          icon: Icons.stop_rounded,
          onTap: onStop,
          tooltip: 'Stop mocking',
          color: AppColors.danger,
        ),
      ],
    );
  }
}

class _Options extends StatelessWidget {
  final AppController app;
  const _Options({required this.app});

  static const _accuracies = [1.0, 3.0, 5.0, 10.0, 25.0, 50.0];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        PopupMenuButton<double>(
          color: AppColors.surfaceHigh,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          onSelected: app.setAccuracy,
          itemBuilder: (_) => [
            for (final a in _accuracies)
              PopupMenuItem(
                value: a,
                child: Row(
                  children: [
                    Icon(
                      a == app.accuracy ? Icons.radio_button_checked : Icons.radio_button_off,
                      size: 18,
                      color: a == app.accuracy ? AppColors.cyan : AppColors.textDim,
                    ),
                    const SizedBox(width: 10),
                    Text('± ${a.toStringAsFixed(0)} m'),
                  ],
                ),
              ),
          ],
          child: _Chip(
            icon: Icons.gps_fixed_rounded,
            label: 'Accuracy ± ${app.accuracy.toStringAsFixed(0)} m',
            active: true,
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () => app.setJitter(!app.jitter),
          child: _Chip(
            icon: Icons.blur_on_rounded,
            label: app.jitter ? 'Natural drift on' : 'Natural drift off',
            active: app.jitter,
          ),
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  const _Chip({required this.icon, required this.label, required this.active});

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: active ? AppColors.violet.withValues(alpha: 0.18) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: active ? AppColors.violet.withValues(alpha: 0.5) : AppColors.stroke),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: active ? AppColors.cyan : AppColors.textDim),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: active ? AppColors.text : AppColors.textDim,
              ),
            ),
          ],
        ),
      );
}

class _SmallIcon extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color? color;
  const _SmallIcon({required this.icon, required this.tooltip, required this.onTap, this.color});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        icon: Icon(icon, size: 21, color: color ?? AppColors.textDim),
        visualDensity: VisualDensity.compact,
      );
}

class _SquareButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  final Color? color;
  const _SquareButton({required this.icon, required this.onTap, required this.tooltip, this.color});

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Material(
          color: (color ?? AppColors.violet).withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: SizedBox(
              width: 56,
              height: 56,
              child: Icon(icon, color: color ?? AppColors.cyan),
            ),
          ),
        ),
      );
}
