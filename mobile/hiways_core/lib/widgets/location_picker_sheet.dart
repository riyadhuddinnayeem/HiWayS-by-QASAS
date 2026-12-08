import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../data/bd_places.dart';
import '../l10n/app_i18n.dart';
import '../network/api_client.dart';
import '../theme/hiways_theme.dart';
import 'hiways_map.dart';
import 'hiways_primitives.dart';

/// 4-Way Bangladesh Location Picker:
/// 1) Live debounced search (`GET /api/places/search?q=...` + local hubs)
/// 2) 65+ Major Bangladesh Highway Hubs
/// 3) Division → District → Place hierarchy browser
/// 4) Saved Places & Interactive Map Pin (`GET /api/places/reverse` + GPS)
Future<BdPlace?> showBdLocationPicker({
  required BuildContext context,
  required ApiClient api,
  required AppI18n i18n,
  String? title,
  BdPlace? initial,
}) {
  return showModalBottomSheet<BdPlace>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => SizedBox(
      height: MediaQuery.sizeOf(ctx).height * 0.88,
      child: _BdLocationPickerSheet(
        api: api,
        i18n: i18n,
        title: title ?? i18n.t('picker.title'),
        initial: initial,
      ),
    ),
  );
}

class _BdLocationPickerSheet extends StatefulWidget {
  const _BdLocationPickerSheet({
    required this.api,
    required this.i18n,
    required this.title,
    this.initial,
  });

  final ApiClient api;
  final AppI18n i18n;
  final String title;
  final BdPlace? initial;

  @override
  State<_BdLocationPickerSheet> createState() => _BdLocationPickerSheetState();
}

class _BdLocationPickerSheetState extends State<_BdLocationPickerSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

  List<BdPlace> _remoteResults = const [];
  List<Map<String, dynamic>> _savedPlaces = const [];
  bool _searching = false;
  bool _loadingSaved = false;
  bool _locatingGps = false;

  String _selectedDivision = 'Dhaka';
  String? _selectedDistrict;

  LatLng _pinPoint = BdGeo.bangladeshCenter;
  String? _pinName;
  String? _pinError;
  bool _reversing = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    if (widget.initial != null) {
      _pinPoint = widget.initial!.latLng;
      _pinName = widget.initial!.name;
    }
    _loadSavedPlaces();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _tabs.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSavedPlaces() async {
    setState(() => _loadingSaved = true);
    try {
      final list = await widget.api.listSavedPlaces();
      if (mounted) setState(() => _savedPlaces = list);
    } catch (_) {
      // Non-fatal if offline or unauthenticated.
    } finally {
      if (mounted) setState(() => _loadingSaved = false);
    }
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    final q = value.trim();
    if (q.length < 3) {
      setState(() {
        _remoteResults = const [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      try {
        final rows = await widget.api.searchPlaces(q);
        if (!mounted) return;
        setState(() {
          _remoteResults = rows
              .where((r) => r['lat'] != null && r['lng'] != null)
              .map(BdPlace.fromJson)
              .toList();
        });
      } catch (_) {
        if (mounted) setState(() => _remoteResults = const []);
      } finally {
        if (mounted) setState(() => _searching = false);
      }
    });
  }

  Future<void> _useCurrentGps() async {
    setState(() {
      _locatingGps = true;
      _pinError = null;
    });
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        setState(() => _pinError = 'Location permission denied.');
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      if (!BdGeo.isInsideBangladesh(pos.latitude, pos.longitude)) {
        setState(() => _pinError = widget.i18n.t('picker.outsideBd'));
        return;
      }
      await _selectPin(LatLng(pos.latitude, pos.longitude));
      _tabs.animateTo(3);
    } catch (e) {
      if (mounted) setState(() => _pinError = 'GPS unavailable: $e');
    } finally {
      if (mounted) setState(() => _locatingGps = false);
    }
  }

  Future<void> _selectPin(LatLng point) async {
    if (!BdGeo.isInsideBangladesh(point.latitude, point.longitude)) {
      setState(() => _pinError = widget.i18n.t('picker.outsideBd'));
      return;
    }
    setState(() {
      _pinPoint = point;
      _pinError = null;
      _reversing = true;
    });
    try {
      final rev = await widget.api.reversePlace(point.latitude, point.longitude);
      if (!mounted) return;
      setState(() {
        _pinName = rev?['name']?.toString() ??
            '${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)}';
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _pinName =
              '${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)}';
        });
      }
    } finally {
      if (mounted) setState(() => _reversing = false);
    }
  }

  void _pick(BdPlace place) {
    HiwaysMotion.tapSelection();
    Navigator.of(context).pop(place);
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final query = _searchCtrl.text.trim();
    final localMatches = BdGeo.searchLocal(query);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              TextButton.icon(
                onPressed: _locatingGps ? null : _useCurrentGps,
                icon: _locatingGps
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location_rounded, size: 18),
                label: Text(i18n.t('picker.useGps')),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: _searchCtrl,
            onChanged: _onSearchChanged,
            decoration: InputDecoration(
              hintText: i18n.t('picker.search'),
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        _searchCtrl.clear();
                        _onSearchChanged('');
                      },
                      icon: const Icon(Icons.clear_rounded, size: 18),
                    ),
            ),
          ),
        ),
        if (query.isNotEmpty) ...[
          if (_searching)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                if (_remoteResults.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
                    child: Text(
                      'Bangladesh Search Results',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                  for (final p in _remoteResults) _placeTile(p),
                ],
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
                  child: Text(
                    'Highway Hubs & Towns',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ),
                for (final p in localMatches) _placeTile(p),
              ],
            ),
          ),
        ] else ...[
          TabBar(
            controller: _tabs,
            labelColor: HiwaysColors.moss950,
            unselectedLabelColor: HiwaysColors.moss600,
            indicatorColor: HiwaysColors.moss900,
            tabs: [
              Tab(text: i18n.t('picker.tabHubs')),
              Tab(text: i18n.t('picker.tabBrowse')),
              Tab(text: i18n.t('picker.tabSaved')),
              Tab(text: i18n.t('picker.tabMap')),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                // 1. Highway Hubs
                ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: BdGeo.majorHubs.length,
                  itemBuilder: (_, idx) => _placeTile(BdGeo.majorHubs[idx]),
                ),
                // 2. Division -> District -> Place
                _buildHierarchyTab(),
                // 3. Saved Places
                _buildSavedTab(),
                // 4. Interactive Map Pin
                _buildMapPinTab(i18n),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _placeTile(BdPlace p) {
    final subtitle = [
      if (p.upazila.isNotEmpty) p.upazila,
      if (p.district.isNotEmpty) p.district,
      if (p.division.isNotEmpty) p.division,
    ].join(' · ');

    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      leading: Container(
        height: 36,
        width: 36,
        decoration: BoxDecoration(
          color: HiwaysColors.moss100,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(
          Icons.place_outlined,
          size: 19,
          color: HiwaysColors.moss900,
        ),
      ),
      title: Text(
        p.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
      subtitle: subtitle.isEmpty
          ? null
          : Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: HiwaysColors.moss700),
            ),
      onTap: () => _pick(p),
    );
  }

  Widget _buildHierarchyTab() {
    final map = BdGeo.divisionDistricts;
    final divisions = map.keys.toList();
    final districts = map[_selectedDivision] ?? const <String>[];
    final currentDistrict =
        districts.contains(_selectedDistrict) ? _selectedDistrict : null;
    final places = currentDistrict == null
        ? BdGeo.majorHubs
            .where((p) => p.division == _selectedDivision)
            .toList()
        : BdGeo.placesInDistrict(_selectedDivision, currentDistrict);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 50,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            itemCount: divisions.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, idx) {
              final div = divisions[idx];
              return ChoiceChip(
                label: Text(div),
                selected: div == _selectedDivision,
                onSelected: (_) => setState(() {
                  _selectedDivision = div;
                  _selectedDistrict = null;
                }),
              );
            },
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            itemCount: districts.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, idx) {
              final dist = districts[idx];
              return FilterChip(
                label: Text(dist),
                selected: dist == currentDistrict,
                onSelected: (v) =>
                    setState(() => _selectedDistrict = v ? dist : null),
              );
            },
          ),
        ),
        const Divider(),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(10),
            itemCount: places.length,
            itemBuilder: (_, idx) => _placeTile(places[idx]),
          ),
        ),
      ],
    );
  }

  Widget _buildSavedTab() {
    if (_loadingSaved) return const HiwaysListSkeleton(itemCount: 3);
    if (_savedPlaces.isEmpty) {
      return const HiwaysEmptyState(
        icon: Icons.bookmark_border_rounded,
        title: 'No saved places yet',
        subtitle: 'Save frequent stops like Home, Office, or Highway Terminals from Account.',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _savedPlaces.length,
      itemBuilder: (_, idx) {
        final item = _savedPlaces[idx];
        final place = BdPlace(
          name: (item['name'] ?? item['label'] ?? 'Saved Place').toString(),
          lat: (item['lat'] as num).toDouble(),
          lng: (item['lng'] as num).toDouble(),
        );
        return ListTile(
          leading: const Icon(Icons.bookmark_rounded, color: HiwaysColors.moss700),
          title: Text((item['label'] ?? place.name).toString()),
          subtitle: Text(place.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: () => _pick(place),
        );
      },
    );
  }

  Widget _buildMapPinTab(AppI18n i18n) {
    return Column(
      children: [
        Expanded(
          child: HiwaysMap(
            pickup: _pinPoint,
            onTapMap: _selectPin,
          ),
        ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: const BoxDecoration(
            color: HiwaysColors.white,
            border: Border(top: BorderSide(color: HiwaysColors.moss200)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_pinError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    _pinError!,
                    style: const TextStyle(
                      color: HiwaysColors.clay500,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              Text(
                _reversing
                    ? 'Resolving Bangladesh place...'
                    : (_pinName ?? 'Tap anywhere inside Bangladesh to place pin'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 12),
              HiwaysPrimaryButton(
                label: i18n.t('picker.confirmPin'),
                onPressed: _pinError != null
                    ? null
                    : () => _pick(
                          BdPlace(
                            name: _pinName ??
                                '${_pinPoint.latitude.toStringAsFixed(4)}, ${_pinPoint.longitude.toStringAsFixed(4)}',
                            lat: _pinPoint.latitude,
                            lng: _pinPoint.longitude,
                          ),
                        ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
