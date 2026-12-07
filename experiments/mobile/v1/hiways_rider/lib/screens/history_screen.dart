import 'package:flutter/material.dart';
import 'package:hiways_core/hiways_core.dart';

class RiderHistoryScreen extends StatefulWidget {
  const RiderHistoryScreen({super.key, required this.api, required this.i18n});

  final HiwaysApiClient api;
  final HiwaysI18n i18n;

  @override
  State<RiderHistoryScreen> createState() => _RiderHistoryScreenState();
}

class _RiderHistoryScreenState extends State<RiderHistoryScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await widget.api.get('/api/bookings/mine');
      if (mounted) {
        setState(() {
          _items = (res is List ? res : [])
              .whereType<Map<String, dynamic>>()
              .where((b) => const {'completed', 'cancelled'}.contains(b['status']))
              .toList();
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showReceipt(int bookingId) async {
    try {
      final r = await widget.api.get('/api/bookings/$bookingId/receipt');
      if (!mounted || r is! Map<String, dynamic>) return;
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('HiWayS Digital Receipt'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Booking #${r['booking_id']}'),
              Text('Agreed Solo Fare: ${formatBdt(r['agreed_fare'] as num?)}'),
              Text('Final Settled Fare: ${formatBdt(r['final_fare'] as num?)}'),
              if ((r['rider_wallet_credit'] as num? ?? 0) > 0)
                Text(
                  'Shared-Ride Wallet Credit: +${formatBdt(r['rider_wallet_credit'] as num?)}',
                  style: const TextStyle(color: HiwaysColors.moss700, fontWeight: FontWeight.w700),
                ),
              Text('Payment: ${r['payment_method'] ?? 'cash'} (${r['payment_status'] ?? 'paid'})'),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _fileDispute(int bookingId) async {
    final descCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Report Trip Issue'),
        content: TextField(
          controller: descCtrl,
          maxLines: 3,
          decoration: const InputDecoration(hintText: 'Describe fare or safety issue...'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (descCtrl.text.trim().isEmpty) return;
              await widget.api.post('/api/disputes', body: {
                'booking_id': bookingId,
                'category': 'fare',
                'description': descCtrl.text.trim(),
              });
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Submit'),
          ),
        ],
      ),
    );
    descCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _load,
      child: _items.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(24),
              children: const [Text('No completed or cancelled trips yet.')],
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final b = _items[i];
                final id = (b['id'] as num).toInt();
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Trip #$id · ${b['status']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                            Text(formatBdt((b['final_fare'] ?? b['agreed_fare']) as num?), style: const TextStyle(fontWeight: FontWeight.w900)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            if (b['status'] == 'completed')
                              OutlinedButton(
                                onPressed: () => _showReceipt(id),
                                child: const Text('Digital Receipt'),
                              ),
                            const SizedBox(width: 8),
                            TextButton(
                              onPressed: () => _fileDispute(id),
                              child: const Text('Report Issue'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
