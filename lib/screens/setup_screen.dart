import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../services/mock_platform.dart';
import '../theme.dart';

/// One-time Android checklist: permissions → developer options → select mock app.
class SetupScreen extends StatefulWidget {
  final AppController app;
  const SetupScreen({super.key, required this.app});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.app.refreshSetup();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // User comes back from Settings → re-check everything.
    if (state == AppLifecycleState.resumed) widget.app.refreshSetup();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.app,
      builder: (context, _) {
        final s = widget.app.setup;
        final devOn = s.developerOptions || s.mockApp;
        final done = [s.locationPermission, devOn, s.mockApp].where((e) => e).length;
        return Scaffold(
          body: Container(
            decoration: const BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(-0.8, -1),
                radius: 1.4,
                colors: [Color(0xFF241B57), AppColors.bg],
              ),
            ),
            child: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                  ),
                  const SizedBox(height: 8),
                  ShaderMask(
                    shaderCallback: (r) => AppColors.accentGradient.createShader(r),
                    child: const Text(
                      'Let\'s get you\nset up',
                      style: TextStyle(
                        fontSize: 34,
                        height: 1.1,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Android only lets one app feed fake locations to the whole system. '
                    'Three quick steps and every app on this device — maps and navigation included — will see '
                    'your mocked position.',
                    style: TextStyle(color: AppColors.textDim, height: 1.45),
                  ),
                  const SizedBox(height: 20),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: done / 3,
                      minHeight: 6,
                      backgroundColor: AppColors.surfaceHigh,
                      color: AppColors.cyan,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '$done of 3 complete',
                    style: const TextStyle(color: AppColors.textDim, fontSize: 12.5),
                  ),
                  const SizedBox(height: 20),
                  _StepCard(
                    index: 1,
                    done: s.locationPermission,
                    title: 'Allow location & notifications',
                    body:
                        'Needed to run the background service that keeps your mocked location alive, '
                        'with a notification so you can stop it from anywhere.',
                    action: s.locationPermission ? null : 'Grant permissions',
                    onAction: () async {
                      await widget.app.requestPermissions();
                      if (!widget.app.setup.locationPermission && context.mounted) {
                        _snack(
                          context,
                          'Permission denied — enable Location in App settings.',
                          action: SnackBarAction(label: 'Open', onPressed: MockPlatform.openAppSettings),
                        );
                      }
                    },
                  ),
                  _StepCard(
                    index: 2,
                    done: devOn,
                    title: 'Enable Developer options',
                    body:
                        'Open Settings › About phone and tap “Build number” 7 times. '
                        'You\'ll see “You are now a developer!”.',
                    action: devOn ? null : 'Open About phone',
                    onAction: MockPlatform.openDeveloperOptions,
                  ),
                  _StepCard(
                    index: 3,
                    done: s.mockApp,
                    title: 'Select GeoWarp as mock app',
                    body: 'In Developer options, scroll to “Select mock location app” and choose GeoWarp.',
                    action: s.mockApp ? null : 'Open Developer options',
                    onAction: () async {
                      final opened = await MockPlatform.openDeveloperOptions();
                      if (!opened && context.mounted) {
                        _snack(context, 'Enable Developer options first (step 2).');
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: s.ready
                        ? GradientButton(
                            key: const ValueKey('ready'),
                            label: 'All set — start mocking',
                            icon: Icons.rocket_launch_rounded,
                            onPressed: () => Navigator.pop(context),
                          )
                        : const SizedBox.shrink(key: ValueKey('notready')),
                  ),
                  const SizedBox(height: 24),
                  const _Tip(
                    text:
                        'Tip: if a map app keeps snapping back to your real position, turn off improved location '
                        'accuracy and Wi-Fi / Bluetooth scanning in Location settings.',
                  ),
                  const _Tip(
                    text:
                        'Battery savers (Samsung, Xiaomi, OnePlus…) may kill background apps. '
                        'Set GeoWarp\'s battery usage to “Unrestricted” for long sessions.',
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _snack(BuildContext context, String msg, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), action: action));
  }
}

class _StepCard extends StatelessWidget {
  final int index;
  final bool done;
  final String title;
  final String body;
  final String? action;
  final VoidCallback onAction;

  const _StepCard({
    required this.index,
    required this.done,
    required this.title,
    required this.body,
    required this.action,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: done ? AppColors.live.withValues(alpha: 0.5) : AppColors.stroke),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: done
                    ? const LinearGradient(colors: [AppColors.live, AppColors.cyan])
                    : AppColors.accentGradient,
              ),
              child: done
                  ? const Icon(Icons.check_rounded, color: Colors.white, size: 20)
                  : Text(
                      '$index',
                      style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white),
                    ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(body, style: const TextStyle(color: AppColors.textDim, height: 1.4, fontSize: 13.5)),
                  if (action != null) ...[
                    const SizedBox(height: 12),
                    FilledButton.tonalIcon(
                      onPressed: onAction,
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      label: Text(action!),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tip extends StatelessWidget {
  final String text;
  const _Tip({required this.text});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.lightbulb_outline_rounded, size: 18, color: AppColors.amber),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: const TextStyle(color: AppColors.textDim, fontSize: 12.5, height: 1.4)),
        ),
      ],
    ),
  );
}
