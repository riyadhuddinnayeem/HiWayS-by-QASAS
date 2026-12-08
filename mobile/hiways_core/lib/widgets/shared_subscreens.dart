import 'package:flutter/material.dart';

import '../l10n/app_i18n.dart';
import '../network/api_client.dart';
import '../theme/hiways_theme.dart';
import 'hiways_primitives.dart';
import 'location_picker_sheet.dart';

/// Shared Notifications screen for both Rider and Driver apps.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    required this.api,
    required this.i18n,
  });

  final ApiClient api;
  final AppI18n i18n;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<Map<String, dynamic>> _items = const [];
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
      final rows = await widget.api.listNotifications();
      if (mounted) setState(() => _items = rows);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _markAllRead() async {
    try {
      await widget.api.markAllNotificationsRead();
      await _load();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.i18n.t('common.notifications')),
        actions: [
          if (_items.any((n) => n['is_read'] != true))
            TextButton(
              onPressed: _markAllRead,
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: _loading
          ? const HiwaysListSkeleton(itemCount: 5)
          : _error != null
              ? HiwaysErrorState(
                  message: _error!,
                  onRetry: _load,
                  retryLabel: widget.i18n.t('common.retry'),
                )
              : _items.isEmpty
                  ? const HiwaysEmptyState(
                      icon: Icons.notifications_none_rounded,
                      title: 'All caught up',
                      subtitle:
                          'Trip reminders, counter-bids, and wallet updates appear here.',
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, idx) {
                          final n = _items[idx];
                          final unread = n['is_read'] != true;
                          return HiwaysCard(
                            color: unread
                                ? HiwaysColors.moss100.withValues(alpha: 0.45)
                                : HiwaysColors.white,
                            onTap: unread
                                ? () async {
                                    await widget.api.markNotificationRead(
                                      (n['id'] as num).toInt(),
                                    );
                                    await _load();
                                  }
                                : null,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        (n['title'] ?? 'Update').toString(),
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall,
                                      ),
                                    ),
                                    if (unread)
                                      const HiwaysBadge(
                                        label: 'New',
                                        tone: HiwaysBadgeTone.sand,
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text((n['body'] ?? '').toString()),
                                const SizedBox(height: 6),
                                Text(
                                  HiwaysFormat.bstDateTime(
                                    n['created_at']?.toString(),
                                  ),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}

/// Shared Saved Places management screen (`GET/POST/DELETE /api/places/saved`).
class SavedPlacesScreen extends StatefulWidget {
  const SavedPlacesScreen({
    super.key,
    required this.api,
    required this.i18n,
  });

  final ApiClient api;
  final AppI18n i18n;

  @override
  State<SavedPlacesScreen> createState() => _SavedPlacesScreenState();
}

class _SavedPlacesScreenState extends State<SavedPlacesScreen> {
  List<Map<String, dynamic>> _places = const [];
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
      final rows = await widget.api.listSavedPlaces();
      if (mounted) setState(() => _places = rows);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addPlace() async {
    final picked = await showBdLocationPicker(
      context: context,
      api: widget.api,
      i18n: widget.i18n,
    );
    if (picked == null || !mounted) return;

    final labelCtrl = TextEditingController(text: 'Home');
    final label = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Label Saved Place'),
        content: TextField(
          controller: labelCtrl,
          decoration: const InputDecoration(
            labelText: 'Label (Home, Office, Terminal...)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(labelCtrl.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    labelCtrl.dispose();
    if (label == null || label.isEmpty) return;

    try {
      await widget.api.createSavedPlace(
        label: label,
        name: picked.name,
        lat: picked.lat,
        lng: picked.lng,
      );
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.i18n.t('common.savedPlaces'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addPlace,
        backgroundColor: HiwaysColors.moss900,
        foregroundColor: HiwaysColors.white,
        icon: const Icon(Icons.add_location_alt_outlined),
        label: const Text('Add Place'),
      ),
      body: _loading
          ? const HiwaysListSkeleton(itemCount: 3)
          : _error != null
              ? HiwaysErrorState(message: _error!, onRetry: _load)
              : _places.isEmpty
                  ? HiwaysEmptyState(
                      icon: Icons.bookmark_border_rounded,
                      title: 'No saved places yet',
                      subtitle:
                          'Add your frequent Bangladesh pickup or drop-off hubs for 1-tap booking.',
                      actionLabel: 'Add Place',
                      onAction: _addPlace,
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: _places.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, idx) {
                        final p = _places[idx];
                        return HiwaysCard(
                          child: Row(
                            children: [
                              const Icon(Icons.bookmark_rounded,
                                  color: HiwaysColors.moss700),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      (p['label'] ?? 'Saved').toString(),
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall,
                                    ),
                                    Text(
                                      (p['name'] ?? '').toString(),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                onPressed: () async {
                                  await widget.api.deleteSavedPlace(
                                    (p['id'] as num).toInt(),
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

/// Shared Two-Way Ratings & Reviews screen + modal sheet.
Future<bool> showRateTripSheet({
  required BuildContext context,
  required int bookingId,
  required String counterpartName,
  required ApiClient api,
  required AppI18n i18n,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: _RateTripSheet(
        bookingId: bookingId,
        counterpartName: counterpartName,
        api: api,
        i18n: i18n,
      ),
    ),
  );
  return result == true;
}

class _RateTripSheet extends StatefulWidget {
  const _RateTripSheet({
    required this.bookingId,
    required this.counterpartName,
    required this.api,
    required this.i18n,
  });

  final int bookingId;
  final String counterpartName;
  final ApiClient api;
  final AppI18n i18n;

  @override
  State<_RateTripSheet> createState() => _RateTripSheetState();
}

class _RateTripSheetState extends State<_RateTripSheet> {
  int _stars = 5;
  final _commentCtrl = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.api.rateBooking(
        widget.bookingId,
        stars: _stars,
        comment: _commentCtrl.text.trim(),
      );
      HiwaysMotion.confirmImpact();
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${widget.i18n.t('common.rateTrip')} · ${widget.counterpartName}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            'Ratings are immutable and help keep HiWayS corridors trustworthy.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(5, (idx) {
              final star = idx + 1;
              return IconButton(
                onPressed: () {
                  HiwaysMotion.tapSelection();
                  setState(() => _stars = star);
                },
                iconSize: 38,
                icon: Icon(
                  star <= _stars
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  color: HiwaysColors.sand500,
                ),
              );
            }),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _commentCtrl,
            maxLength: 500,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Optional comment (max 500 chars)',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: HiwaysColors.clay500)),
          ],
          const SizedBox(height: 14),
          HiwaysPrimaryButton(
            label: widget.i18n.t('common.submit'),
            loading: _submitting,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

/// Shared Trip Disputes screen & dispute submission sheet.
Future<bool> showCreateDisputeSheet({
  required BuildContext context,
  required ApiClient api,
  required AppI18n i18n,
  int? bookingId,
  int? rentalId,
}) async {
  final res = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: _CreateDisputeSheet(
        api: api,
        i18n: i18n,
        bookingId: bookingId,
        rentalId: rentalId,
      ),
    ),
  );
  return res == true;
}

class _CreateDisputeSheet extends StatefulWidget {
  const _CreateDisputeSheet({
    required this.api,
    required this.i18n,
    this.bookingId,
    this.rentalId,
  });

  final ApiClient api;
  final AppI18n i18n;
  final int? bookingId;
  final int? rentalId;

  @override
  State<_CreateDisputeSheet> createState() => _CreateDisputeSheetState();
}

class _CreateDisputeSheetState extends State<_CreateDisputeSheet> {
  String _category = 'fare';
  final _descCtrl = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_descCtrl.text.trim().length < 5) {
      setState(() => _error = 'Please describe the issue (at least 5 chars).');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.api.createDispute(
        bookingId: widget.bookingId,
        rentalId: widget.rentalId,
        category: _category,
        description: _descCtrl.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const categories = <(String, String)>[
      ('fare', 'Fare / Settlement'),
      ('safety', 'Safety'),
      ('lost_item', 'Lost Item'),
      ('behavior', 'Behavior'),
      ('other', 'Other'),
    ];
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.i18n.t('common.reportDispute'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (key, label) in categories)
                ChoiceChip(
                  label: Text(label),
                  selected: _category == key,
                  onSelected: (_) => setState(() => _category = key),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _descCtrl,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Describe what happened',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: HiwaysColors.clay500)),
          ],
          const SizedBox(height: 16),
          HiwaysPrimaryButton(
            label: widget.i18n.t('common.submit'),
            loading: _submitting,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

class DisputesScreen extends StatefulWidget {
  const DisputesScreen({
    super.key,
    required this.api,
    required this.i18n,
  });

  final ApiClient api;
  final AppI18n i18n;

  @override
  State<DisputesScreen> createState() => _DisputesScreenState();
}

class _DisputesScreenState extends State<DisputesScreen> {
  List<Map<String, dynamic>> _items = const [];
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
      final rows = await widget.api.myDisputes();
      if (mounted) setState(() => _items = rows);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.i18n.t('common.disputes'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final created = await showCreateDisputeSheet(
            context: context,
            api: widget.api,
            i18n: widget.i18n,
          );
          if (created) _load();
        },
        backgroundColor: HiwaysColors.moss900,
        foregroundColor: HiwaysColors.white,
        icon: const Icon(Icons.flag_outlined),
        label: Text(widget.i18n.t('common.reportDispute')),
      ),
      body: _loading
          ? const HiwaysListSkeleton(itemCount: 3)
          : _error != null
              ? HiwaysErrorState(message: _error!, onRetry: _load)
              : _items.isEmpty
                  ? const HiwaysEmptyState(
                      icon: Icons.gavel_rounded,
                      title: 'No disputes filed',
                      subtitle:
                          'Any fare, safety, or lost-item reports appear here with resolution status.',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: _items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, idx) {
                        final d = _items[idx];
                        return HiwaysCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  HiwaysBadge(
                                    label: (d['category'] ?? 'other')
                                        .toString()
                                        .toUpperCase(),
                                    tone: HiwaysBadgeTone.sand,
                                  ),
                                  const Spacer(),
                                  HiwaysBadge(
                                    label: (d['status'] ?? 'open').toString(),
                                    tone: d['status'] == 'resolved'
                                        ? HiwaysBadgeTone.moss
                                        : HiwaysBadgeTone.clay,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text((d['description'] ?? '').toString()),
                              if (d['resolution_note'] != null) ...[
                                const SizedBox(height: 6),
                                Text(
                                  'Resolution: ${d['resolution_note']}',
                                  style: const TextStyle(
                                    color: HiwaysColors.moss700,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
    );
  }
}

class RatingsScreen extends StatefulWidget {
  const RatingsScreen({
    super.key,
    required this.api,
    required this.i18n,
  });

  final ApiClient api;
  final AppI18n i18n;

  @override
  State<RatingsScreen> createState() => _RatingsScreenState();
}

class _RatingsScreenState extends State<RatingsScreen> {
  Map<String, dynamic> _data = const {};
  List<Map<String, dynamic>> _pending = const [];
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
      final results = await Future.wait([
        widget.api.myRatings(),
        widget.api.pendingRatings(),
      ]);
      if (!mounted) return;
      setState(() {
        _data = results[0] as Map<String, dynamic>;
        _pending = results[1] as List<Map<String, dynamic>>;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final received = (_data['received'] as List?)
            ?.whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList() ??
        const <Map<String, dynamic>>[];

    return Scaffold(
      appBar: AppBar(title: Text(widget.i18n.t('common.ratings'))),
      body: _loading
          ? const HiwaysListSkeleton(itemCount: 3)
          : _error != null
              ? HiwaysErrorState(message: _error!, onRetry: _load)
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (_pending.isNotEmpty) ...[
                      Text(
                        'Pending Ratings (14-day window)',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      for (final p in _pending)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: HiwaysCard(
                            color: HiwaysColors.sand100,
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Booking #${p['booking_id']} · ${p['ratee_name'] ?? 'Counterpart'}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                FilledButton(
                                  onPressed: () async {
                                    final ok = await showRateTripSheet(
                                      context: context,
                                      bookingId:
                                          (p['booking_id'] as num).toInt(),
                                      counterpartName:
                                          (p['ratee_name'] ?? 'Trip')
                                              .toString(),
                                      api: widget.api,
                                      i18n: widget.i18n,
                                    );
                                    if (ok) _load();
                                  },
                                  child: Text(widget.i18n.t('common.rateTrip')),
                                ),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                    ],
                    Text(
                      'Reviews Received',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    if (received.isEmpty)
                      const HiwaysEmptyState(
                        icon: Icons.star_outline_rounded,
                        title: 'No ratings yet',
                        subtitle:
                            'Complete intercity rides to build your verified HiWayS trust score.',
                      )
                    else
                      for (final r in received)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: HiwaysCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    for (var i = 0;
                                        i < ((r['stars'] as num?)?.toInt() ?? 5);
                                        i++)
                                      const Icon(
                                        Icons.star_rounded,
                                        size: 18,
                                        color: HiwaysColors.sand500,
                                      ),
                                    const Spacer(),
                                    Text(
                                      HiwaysFormat.bstDate(
                                        r['created_at']?.toString(),
                                      ),
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                                if (r['comment'] != null &&
                                    r['comment'].toString().isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(r['comment'].toString()),
                                ],
                              ],
                            ),
                          ),
                        ),
                  ],
                ),
    );
  }
}
