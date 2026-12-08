import 'package:flutter/material.dart';
import 'package:hiways_core/hiways_core.dart';

/// Rider Trip History with Hero transitions into itemized HiWayS-WWS Digital Receipts,
/// Two-Way Ratings, and Trip Disputes.
class RiderHistoryScreen extends StatefulWidget {
  const RiderHistoryScreen({
    super.key,
    required this.api,
    required this.i18n,
  });

  final ApiClient api;
  final AppI18n i18n;

  @override
  State<RiderHistoryScreen> createState() => _RiderHistoryScreenState();
}

class _RiderHistoryScreenState extends State<RiderHistoryScreen> {
  List<Map<String, dynamic>> _bookings = const [];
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
      final list = await widget.api.myBookings();
      if (mounted) setState(() => _bookings = list);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    return Scaffold(
      appBar: AppBar(
        title: Text(i18n.t('tab.history')),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: _loading
          ? const HiwaysListSkeleton(itemCount: 4)
          : _error != null
              ? HiwaysErrorState(message: _error!, onRetry: _load)
              : _bookings.isEmpty
                  ? const HiwaysEmptyState(
                      icon: Icons.history_rounded,
                      title: 'No trips recorded yet',
                      subtitle:
                          'Completed and past intercity rides with itemized HiWayS-WWS receipts appear here.',
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _bookings.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (_, idx) {
                          final b = _bookings[idx];
                          final bookingId = (b['id'] as num).toInt();
                          final status = (b['status'] ?? '').toString();
                          final agreed = (b['agreed_fare'] as num?)?.toInt() ?? 0;
                          final charged =
                              (b['final_fare'] as num?)?.toInt() ?? agreed;
                          final savings = (agreed - charged).clamp(0, 1000000);
                          final myRating = b['my_rating'];
                          final driverName =
                              (b['driver']?['first_name'] ?? 'Driver')
                                  .toString();

                          return Hero(
                            tag: 'receipt_$bookingId',
                            child: Material(
                              color: Colors.transparent,
                              child: HiwaysCard(
                                onTap: () => showDigitalReceiptSheet(
                                  context: context,
                                  bookingId: bookingId,
                                  api: widget.api,
                                  i18n: i18n,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        HiwaysBadge(
                                          label: i18n.statusLabel(status),
                                          tone: status == 'completed'
                                              ? HiwaysBadgeTone.moss
                                              : (status == 'cancelled'
                                                  ? HiwaysBadgeTone.clay
                                                  : HiwaysBadgeTone.sand),
                                        ),
                                        const SizedBox(width: 6),
                                        if (savings > 0)
                                          HiwaysBadge(
                                            label:
                                                'Saved ${HiwaysFormat.bdt(savings)}',
                                            tone: HiwaysBadgeTone.sand,
                                          ),
                                        const Spacer(),
                                        Text(
                                          HiwaysFormat.bdt(charged),
                                          style: HiwaysFormat.tabularStyle(
                                            Theme.of(context)
                                                .textTheme
                                                .titleMedium,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Booking #$bookingId · $driverName · ${HiwaysFormat.km((b['contracted_km'] as num?) ?? 0)}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      HiwaysFormat.bstDateTime(
                                        b['created_at']?.toString(),
                                      ),
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        TextButton.icon(
                                          onPressed: () =>
                                              showDigitalReceiptSheet(
                                            context: context,
                                            bookingId: bookingId,
                                            api: widget.api,
                                            i18n: i18n,
                                          ),
                                          icon: const Icon(
                                            Icons.receipt_long_outlined,
                                            size: 17,
                                          ),
                                          label: const Text('Receipt'),
                                        ),
                                        if (status == 'completed' &&
                                            myRating == null)
                                          TextButton.icon(
                                            onPressed: () async {
                                              final ok = await showRateTripSheet(
                                                context: context,
                                                bookingId: bookingId,
                                                counterpartName: driverName,
                                                api: widget.api,
                                                i18n: i18n,
                                              );
                                              if (ok) _load();
                                            },
                                            icon: const Icon(
                                              Icons.star_outline_rounded,
                                              size: 17,
                                            ),
                                            label: Text(
                                                i18n.t('common.rateTrip')),
                                          ),
                                        const Spacer(),
                                        TextButton(
                                          onPressed: () =>
                                              showCreateDisputeSheet(
                                            context: context,
                                            api: widget.api,
                                            i18n: i18n,
                                            bookingId: bookingId,
                                          ),
                                          style: TextButton.styleFrom(
                                            foregroundColor:
                                                HiwaysColors.clay500,
                                          ),
                                          child: Text(
                                              i18n.t('common.reportDispute')),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
