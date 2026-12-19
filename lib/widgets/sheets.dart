import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import '../app_controller.dart';
import '../services/places_store.dart';
import '../theme.dart';

Future<T?> showGlassSheet<T>(BuildContext context, WidgetBuilder builder) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      child: Glass(
        opacity: 0.94,
        borderRadius: BorderRadius.circular(28),
        child: SafeArea(top: false, child: builder(ctx)),
      ),
    ),
  );
}

// ------------------------------------------------------------------ map style

class MapStyleSheet extends StatelessWidget {
  final AppController app;
  const MapStyleSheet({super.key, required this.app});

  @override
  Widget build(BuildContext context) {
    const styles = [
      (MapStyle.dark, 'Midnight', Icons.dark_mode_rounded, [Color(0xFF1B1F2E), Color(0xFF2A3047)]),
      (MapStyle.light, 'Daylight', Icons.light_mode_rounded, [Color(0xFFE9EEF6), Color(0xFFC9D6EA)]),
      (MapStyle.satellite, 'Satellite', Icons.satellite_alt_rounded, [Color(0xFF2F4F2F), Color(0xFF6B5B3E)]),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SheetHandle(),
          const Text('Map style', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          Row(
            children: [
              for (final s in styles)
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      app.setMapStyle(s.$1);
                      Navigator.pop(context);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 5),
                      height: 104,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: s.$4),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: app.mapStyle == s.$1 ? AppColors.cyan : AppColors.stroke,
                          width: app.mapStyle == s.$1 ? 2.5 : 1,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(s.$3, color: s.$1 == MapStyle.light ? const Color(0xFF3B4466) : Colors.white),
                          const SizedBox(height: 8),
                          Text(
                            s.$2,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: s.$1 == MapStyle.light ? const Color(0xFF3B4466) : Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// --------------------------------------------------------------- saved places

class SavedPlacesSheet extends StatefulWidget {
  final AppController app;
  final void Function(LatLng, String) onPick;
  const SavedPlacesSheet({super.key, required this.app, required this.onPick});

  @override
  State<SavedPlacesSheet> createState() => _SavedPlacesSheetState();
}

class _SavedPlacesSheetState extends State<SavedPlacesSheet> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final list = _tab == 0 ? app.places.favorites : app.places.recents;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SheetHandle(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  children: [
                    Expanded(
                      child: SegmentedButton<int>(
                        segments: const [
                          ButtonSegment(value: 0, label: Text('Saved'), icon: Icon(Icons.star_rounded)),
                          ButtonSegment(value: 1, label: Text('Recent'), icon: Icon(Icons.history_rounded)),
                        ],
                        selected: {_tab},
                        showSelectedIcon: false,
                        onSelectionChanged: (s) => setState(() => _tab = s.first),
                      ),
                    ),
                    if (_tab == 1 && list.isNotEmpty)
                      IconButton(
                        tooltip: 'Clear recents',
                        onPressed: app.clearRecents,
                        icon: const Icon(Icons.delete_sweep_rounded, color: AppColors.textDim),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
                  child: Column(
                    children: [
                      Icon(
                        _tab == 0 ? Icons.star_outline_rounded : Icons.history_toggle_off_rounded,
                        size: 44,
                        color: AppColors.textDim,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _tab == 0
                            ? 'Tap the ☆ on a location to save it here'
                            : 'Places you mock will show up here',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.textDim),
                      ),
                    ],
                  ),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.only(bottom: 12),
                    itemCount: list.length,
                    itemBuilder: (context, i) => _placeTile(list[i]),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _placeTile(SavedPlace place) {
    final tile = ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 18),
      onTap: () {
        Navigator.pop(context);
        widget.onPick(place.position, place.name);
      },
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: (_tab == 0 ? AppColors.amber : AppColors.violet).withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          _tab == 0 ? Icons.star_rounded : Icons.history_rounded,
          color: _tab == 0 ? AppColors.amber : AppColors.cyan,
          size: 20,
        ),
      ),
      title: Text(
        place.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        formatLatLng(place.position),
        style: const TextStyle(color: AppColors.textDim, fontSize: 12.5),
      ),
      trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textDim),
    );
    if (_tab != 0) return tile;
    return Dismissible(
      key: ValueKey(place.savedAt.millisecondsSinceEpoch),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        color: AppColors.danger.withValues(alpha: 0.2),
        child: const Icon(Icons.delete_rounded, color: AppColors.danger),
      ),
      onDismissed: (_) => widget.app.removeFavorite(place),
      child: tile,
    );
  }
}

// ------------------------------------------------------------------- iOS help

class IosHelpSheet extends StatelessWidget {
  final LatLng? position;
  final VoidCallback onExportGpx;
  const IosHelpSheet({super.key, required this.position, required this.onExportGpx});

  @override
  Widget build(BuildContext context) {
    final lat = position?.latitude.toStringAsFixed(6) ?? '<lat>';
    final lng = position?.longitude.toStringAsFixed(6) ?? '<lng>';
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        children: [
          const SheetHandle(),
          const Text('Mocking on iPhone', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          const Text(
            'iOS doesn\'t let apps change the location other apps see. Location simulation on iPhone '
            'uses Apple\'s developer tools on a Mac. Once set, every app on your iPhone, maps included, '
            'sees the simulated location.',
            style: TextStyle(color: AppColors.textDim, height: 1.45),
          ),
          const SizedBox(height: 18),
          _Step(
            n: 1,
            title: 'Xcode command line (recommended)',
            body:
                'Phone plugged in and unlocked. Nothing to install — uses Xcode\'s devicectl. '
                'Replace <iPhone-UDID> with the Identifier shown by the first command.',
            commands: [
              ('Find device ID', 'xcrun devicectl list devices'),
              (
                'Set location',
                'xcrun devicectl device simulate location coordinate '
                    '--device <iPhone-UDID> --latitude $lat --longitude $lng',
              ),
              (
                'Clear (back to real GPS)',
                'xcrun devicectl device simulate location clear '
                    '--device <iPhone-UDID>',
              ),
            ],
          ),
          _Step(
            n: 2,
            title: 'pymobiledevice3',
            body:
                'On iOS 17+ keep the tunnel running in its own Terminal window, then set or clear '
                'the location from another window.',
            commands: [
              ('1 · Start tunnel (leave running)', 'sudo pymobiledevice3 remote tunneld'),
              ('2 · Set location', 'pymobiledevice3 developer dvt simulate-location set -- $lat $lng'),
              ('Clear (back to real GPS)', 'pymobiledevice3 developer dvt simulate-location clear'),
            ],
          ),
          _Step(
            n: 3,
            title: 'Xcode with GPX',
            body:
                'Export the GPX below, run any app on the iPhone from Xcode and choose '
                'Debug › Simulate Location › Add GPX File… Works while the debug session is attached; '
                'choose “Don\'t Simulate Location” to clear.',
          ),
          _Step(
            n: 4,
            title: 'iOS Simulator',
            body: 'Applies to every app in the booted simulator.',
            commands: [
              ('Set location', 'xcrun simctl location booted set $lat,$lng'),
              ('Clear', 'xcrun simctl location booted clear'),
            ],
          ),
          const SizedBox(height: 8),
          GradientButton(
            label: 'Export GPX for this spot',
            icon: Icons.ios_share_rounded,
            onPressed: position == null
                ? null
                : () {
                    Navigator.pop(context);
                    onExportGpx();
                  },
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final int n;
  final String title;
  final String body;
  final List<(String, String)> commands;
  const _Step({required this.n, required this.title, required this.body, this.commands = const []});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: const BoxDecoration(gradient: AppColors.accentGradient, shape: BoxShape.circle),
            child: Text(
              '$n',
              style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 4),
                Text(body, style: const TextStyle(color: AppColors.textDim, height: 1.4)),
                for (final (label, command) in commands) ...[
                  const SizedBox(height: 10),
                  Text(
                    label.toUpperCase(),
                    style: const TextStyle(
                      color: AppColors.textDim,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 4),
                  _CommandBox(command: command),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Monospace command with tap-to-copy; the icon flips to a check for feedback
/// (a SnackBar would be hidden behind the modal sheet).
class _CommandBox extends StatefulWidget {
  final String command;
  const _CommandBox({required this.command});

  @override
  State<_CommandBox> createState() => _CommandBoxState();
}

class _CommandBoxState extends State<_CommandBox> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.command));
    HapticFeedback.selectionClick();
    if (!mounted) return;
    setState(() => _copied = true);
    await Future<void>.delayed(const Duration(milliseconds: 1400));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _copy,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.command,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontFamilyFallback: ['Menlo', 'Courier'],
                    fontSize: 12.5,
                    height: 1.35,
                    color: AppColors.cyan,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: _copied
                    ? const Icon(
                        Icons.check_circle_rounded,
                        key: ValueKey('ok'),
                        size: 18,
                        color: AppColors.live,
                      )
                    : const Icon(
                        Icons.copy_rounded,
                        key: ValueKey('copy'),
                        size: 16,
                        color: AppColors.textDim,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
