import 'package:flutter/material.dart';
import 'package:hiways_core/hiways_core.dart';
import 'package:latlong2/latlong.dart';

/// Driver Saved Highway Corridors screen (`GET/POST/DELETE /api/drivers/me/corridors`)
/// supporting `origin`, `destination`, ordered `via` waypoints, and corridor `width_km`.
class DriverCorridorsScreen extends StatefulWidget {
  const DriverCorridorsScreen({
    super.key,
    required this.api,
    required this.i18n,
  });

  final ApiClient api;
  final AppI18n i18n;

  @override
  State<DriverCorridorsScreen> createState() => _DriverCorridorsScreenState();
}

class _DriverCorridorsScreenState extends State<DriverCorridorsScreen> {
  List<Map<String, dynamic>> _corridors = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.api.listCorridors();
      if (mounted) setState(() => _corridors = list);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openCreateSheet() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => SizedBox(
        height: MediaQuery.sizeOf(ctx).height * 0.85,
        child: _AddCorridorSheet(api: widget.api, i18n: widget.i18n),
      ),
    );
    if (created == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.i18n.t('driver.corridors'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreateSheet,
        backgroundColor: HiwaysColors.moss900,
        foregroundColor: HiwaysColors.white,
        icon: const Icon(Icons.add_road_rounded),
        label: const Text('Add Corridor'),
      ),
      body: _loading
          ? const HiwaysListSkeleton(itemCount: 3)
          : _error != null
              ? HiwaysErrorState(message: _error!, onRetry: _load)
              : _corridors.isEmpty
                  ? HiwaysEmptyState(
                      icon: Icons.alt_route_rounded,
                      title: 'No saved highway corridors',
                      subtitle:
                          'Save routes like Dhaka → Chattogram via Cumilla to match passengers along your way.',
                      actionLabel: 'Add Corridor',
                      onAction: _openCreateSheet,
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: _corridors.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (_, idx) {
                        final c = _corridors[idx];
                        final origin = c['origin'] as Map? ?? const {};
                        final dest = c['destination'] as Map? ?? const {};
                        final via = (c['via'] as List?) ?? const [];
                        return HiwaysCard(
                          child: Row(
                            children: [
                              Container(
                                height: 42,
                                width: 42,
                                decoration: BoxDecoration(
                                  color: HiwaysColors.moss100,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.alt_route_rounded,
                                    color: HiwaysColors.moss900),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      (c['name'] ?? 'Corridor').toString(),
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${origin['name'] ?? 'Origin'} → ${dest['name'] ?? 'Destination'}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Width: ${c['width_km'] ?? 15} km · ${via.length} via waypoint(s)',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: HiwaysColors.moss700,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                onPressed: () async {
                                  await widget.api.deleteCorridor(
                                    (c['id'] as num).toInt(),
                                  );
                                  await _load();
                                },
                                icon: const Icon(Icons.delete_outline_rounded,
                                    color: HiwaysColors.clay500),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
    );
  }
}

class _AddCorridorSheet extends StatefulWidget {
  const _AddCorridorSheet({required this.api, required this.i18n});

  final ApiClient api;
  final AppI18n i18n;

  @override
  State<_AddCorridorSheet> createState() => _AddCorridorSheetState();
}

class _AddCorridorSheetState extends State<_AddCorridorSheet> {
  final _nameCtrl = TextEditingController(text: 'Dhaka–Chattogram N1');
  BdPlace _origin = BdGeo.majorHubs[5]; // Sayedabad
  BdPlace _dest = BdGeo.majorHubs[22]; // Chattogram GEC
  final List<BdPlace> _via = [];
  double _widthKm = 15;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().length < 2) {
      setState(() => _error = 'Enter a corridor name.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.api.addCorridor({
        'name': _nameCtrl.text.trim(),
        'origin': _origin.toApiJson(),
        'destination': _dest.toApiJson(),
        'via': _via.map((p) => p.toApiJson()).toList(),
        'width_km': _widthKm,
      });
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'New Highway Corridor',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 170,
          child: HiwaysMap(
            pickup: _origin.latLng,
            dropoff: _dest.latLng,
            waypoints: _via.map((p) => LatLng(p.lat, p.lng)).toList(),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Corridor name'),
              ),
              const SizedBox(height: 12),
              ListTile(
                tileColor: HiwaysColors.moss50,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                leading: const Icon(Icons.trip_origin_rounded,
                    color: HiwaysColors.moss900),
                title: Text(_origin.name),
                subtitle: const Text('Origin'),
                onTap: () async {
                  final p = await showBdLocationPicker(
                    context: context,
                    api: widget.api,
                    i18n: widget.i18n,
                  );
                  if (p != null) setState(() => _origin = p);
                },
              ),
              const SizedBox(height: 8),
              ListTile(
                tileColor: HiwaysColors.moss50,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                leading: const Icon(Icons.flag_rounded,
                    color: HiwaysColors.clay500),
                title: Text(_dest.name),
                subtitle: const Text('Destination'),
                onTap: () async {
                  final p = await showBdLocationPicker(
                    context: context,
                    api: widget.api,
                    i18n: widget.i18n,
                  );
                  if (p != null) setState(() => _dest = p);
                },
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < _via.length; i++)
                    InputChip(
                      label: Text('Via: ${_via[i].name}'),
                      onDeleted: () => setState(() => _via.removeAt(i)),
                    ),
                  if (_via.length < 10)
                    ActionChip(
                      avatar: const Icon(Icons.add_rounded, size: 17),
                      label: const Text('Add Via Waypoint'),
                      onPressed: () async {
                        final p = await showBdLocationPicker(
                          context: context,
                          api: widget.api,
                          i18n: widget.i18n,
                          title: 'Select Via Waypoint',
                        );
                        if (p != null) setState(() => _via.add(p));
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Corridor Match Width: ${_widthKm.round()} km',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              Slider(
                value: _widthKm,
                min: 5,
                max: 60,
                divisions: 11,
                label: '${_widthKm.round()} km',
                onChanged: (v) => setState(() => _widthKm = v),
              ),
              if (_error != null) ...[
                Text(_error!,
                    style: const TextStyle(color: HiwaysColors.clay500)),
                const SizedBox(height: 8),
              ],
              HiwaysPrimaryButton(
                label: widget.i18n.t('common.save'),
                loading: _saving,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
