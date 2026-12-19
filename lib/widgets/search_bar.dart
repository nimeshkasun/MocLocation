import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../app_controller.dart';
import '../services/geocoding.dart';
import '../theme.dart';

/// Floating search field with live place results and coordinate parsing.
class PlaceSearchBar extends StatefulWidget {
  final void Function(LatLng position, String? label) onPicked;

  const PlaceSearchBar({super.key, required this.onPicked});

  @override
  State<PlaceSearchBar> createState() => _PlaceSearchBarState();
}

class _PlaceSearchBarState extends State<PlaceSearchBar> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  List<PlaceResult> _results = [];
  LatLng? _coords;
  bool _loading = false;
  String? _error;
  int _token = 0;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    setState(() {
      _coords = Geocoding.parseCoordinates(text);
      _error = null;
      if (text.trim().length < 3) {
        _results = [];
        _loading = false;
      }
    });
    if (_coords != null || text.trim().length < 3) return;
    _debounce = Timer(const Duration(milliseconds: 500), () => _search(text));
  }

  Future<void> _search(String text) async {
    final token = ++_token;
    setState(() => _loading = true);
    try {
      final results = await Geocoding.search(text);
      if (!mounted || token != _token) return;
      setState(() {
        _results = results;
        _loading = false;
        _error = results.isEmpty ? 'No places found' : null;
      });
    } catch (_) {
      if (!mounted || token != _token) return;
      setState(() {
        _loading = false;
        _error = 'Search failed — check your connection';
      });
    }
  }

  void _pick(LatLng p, String? label) {
    _focus.unfocus();
    _controller.clear();
    setState(() {
      _results = [];
      _coords = null;
      _error = null;
    });
    widget.onPicked(p, label);
  }

  @override
  Widget build(BuildContext context) {
    final showDropdown = _focus.hasFocus && (_results.isNotEmpty || _coords != null || _loading || _error != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Glass(
          borderRadius: BorderRadius.circular(18),
          child: Row(
            children: [
              const SizedBox(width: 14),
              ShaderMask(
                shaderCallback: (r) => AppColors.accentGradient.createShader(r),
                child: const Icon(Icons.search_rounded, color: Colors.white),
              ),
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _focus,
                  onChanged: _onChanged,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (t) {
                    if (_coords != null) {
                      _pick(_coords!, null);
                    } else if (_results.isNotEmpty) {
                      _pick(_results.first.position, _results.first.title);
                    }
                  },
                  style: const TextStyle(color: AppColors.text, fontSize: 15.5),
                  cursorColor: AppColors.cyan,
                  decoration: const InputDecoration(
                    hintText: 'Search a place or paste "lat, lng"',
                    hintStyle: TextStyle(color: AppColors.textDim),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                  ),
                ),
              ),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.only(right: 14),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.cyan),
                  ),
                )
              else if (_controller.text.isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: AppColors.textDim),
                  onPressed: () {
                    _controller.clear();
                    _onChanged('');
                  },
                ),
            ],
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: !showDropdown
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Glass(
                    opacity: 0.9,
                    borderRadius: BorderRadius.circular(18),
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 320),
                      child: ListView(
                        padding: EdgeInsets.zero,
                        shrinkWrap: true,
                        children: [
                          if (_coords != null)
                            _ResultTile(
                              icon: Icons.my_location_rounded,
                              title: 'Go to coordinates',
                              subtitle: formatLatLng(_coords!),
                              onTap: () => _pick(_coords!, null),
                            ),
                          for (final r in _results)
                            _ResultTile(
                              icon: Icons.place_outlined,
                              title: r.title,
                              subtitle: r.subtitle,
                              onTap: () => _pick(r.position, r.title),
                            ),
                          if (_error != null && _coords == null)
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(_error!, style: const TextStyle(color: AppColors.textDim)),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

class _ResultTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ResultTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => ListTile(
        onTap: onTap,
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AppColors.violet.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: AppColors.cyan, size: 20),
        ),
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: AppColors.text, fontWeight: FontWeight.w600),
        ),
        subtitle: subtitle.isEmpty
            ? null
            : Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.textDim, fontSize: 12.5),
              ),
      );
}
