import 'package:flutter/material.dart';
import 'package:hiways_core/hiways_core.dart';
import 'package:url_launcher/url_launcher.dart';

/// Driver Earnings, Wallet & Commission Ledger screen:
/// Displays `-৳1,500` credit limit settlement alert, online top-up (`POST /api/wallet/driver/topup`),
/// payout requests (`POST /api/wallet/driver/payout`), and full transaction history.
class DriverEarningsScreen extends StatefulWidget {
  const DriverEarningsScreen({
    super.key,
    required this.api,
    required this.auth,
    required this.i18n,
  });

  final ApiClient api;
  final AuthController auth;
  final AppI18n i18n;

  @override
  State<DriverEarningsScreen> createState() => _DriverEarningsScreenState();
}

class _DriverEarningsScreenState extends State<DriverEarningsScreen> {
  Map<String, dynamic>? _wallet;
  List<Map<String, dynamic>> _txs = const [];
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
        widget.api.getDriverWallet(),
        widget.api.listTransactions(walletType: 'driver'),
      ]);
      if (!mounted) return;
      setState(() {
        _wallet = results[0] as Map<String, dynamic>;
        _txs = results[1] as List<Map<String, dynamic>>;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _topUp() async {
    final amtCtrl = TextEditingController(text: '1000');
    var gateway = 'bkash';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: Text(widget.i18n.t('wallet.topup')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amtCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Top-up amount (BDT)',
                  prefixText: '৳ ',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  ChoiceChip(
                    label: const Text('bKash'),
                    selected: gateway == 'bkash',
                    onSelected: (_) => setModal(() => gateway = 'bkash'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('SSLCommerz'),
                    selected: gateway == 'sslcommerz',
                    onSelected: (_) => setModal(() => gateway = 'sslcommerz'),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Proceed'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      final amt = int.tryParse(amtCtrl.text.trim()) ?? 0;
      if (amt > 0) {
        try {
          final res = await widget.api.driverTopup(
            amount: amt,
            gateway: gateway,
          );
          final checkout = res['checkout_url']?.toString();
          if (checkout != null && checkout.isNotEmpty) {
            await launchUrl(
              Uri.parse(checkout),
              mode: LaunchMode.externalApplication,
            );
          }
          await _load();
        } on ApiException catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(e.message)));
          }
        }
      }
    }
    amtCtrl.dispose();
  }

  Future<void> _requestPayout() async {
    final balance = (_wallet?['balance'] as num?)?.toInt() ?? 0;
    if (balance <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Positive wallet balance required for payout.')),
      );
      return;
    }
    final amtCtrl = TextEditingController(text: '$balance');
    final acctCtrl = TextEditingController(
      text: widget.auth.user?.phone ?? '',
    );
    var gateway = 'bkash';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: Text(widget.i18n.t('wallet.payout')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amtCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Amount (max ${HiwaysFormat.bdt(balance)})',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: acctCtrl,
                decoration: const InputDecoration(
                  labelText: 'bKash / Bank account number',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  ChoiceChip(
                    label: const Text('bKash'),
                    selected: gateway == 'bkash',
                    onSelected: (_) => setModal(() => gateway = 'bkash'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('SSLCommerz'),
                    selected: gateway == 'sslcommerz',
                    onSelected: (_) => setModal(() => gateway = 'sslcommerz'),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      final amt = int.tryParse(amtCtrl.text.trim()) ?? 0;
      if (amt > 0 && acctCtrl.text.trim().length >= 6) {
        try {
          await widget.api.requestDriverPayout(
            amount: amt,
            gateway: gateway,
            accountNumber: acctCtrl.text.trim(),
          );
          await _load();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Payout request queued.')),
            );
          }
        } on ApiException catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(e.message)));
          }
        }
      }
    }
    amtCtrl.dispose();
    acctCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final balance = (_wallet?['balance'] as num?)?.toInt() ?? 0;
    final creditLimit = (_wallet?['credit_limit'] as num?)?.toInt() ?? -1500;
    final belowLimit = balance < creditLimit;

    return Scaffold(
      appBar: AppBar(
        title: Text(i18n.t('wallet.driverTitle')),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: _loading
          ? const HiwaysListSkeleton(itemCount: 4)
          : _error != null
              ? HiwaysErrorState(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (belowLimit) ...[
                        HiwaysCard(
                          color: HiwaysColors.clay100,
                          borderColor: const Color(0xFFF1C9BF),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                i18n.t('driver.creditLimitTitle'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: HiwaysColors.clay500,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(i18n.t('driver.creditLimitBody')),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      HiwaysCard(
                        color: HiwaysColors.moss900,
                        borderColor: HiwaysColors.moss900,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Driver Wallet Balance',
                              style: TextStyle(
                                color: HiwaysColors.moss200,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              HiwaysFormat.bdt(balance),
                              style: HiwaysFormat.tabularStyle(
                                Theme.of(context)
                                    .textTheme
                                    .headlineMedium
                                    ?.copyWith(color: HiwaysColors.white),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Credit limit: ${HiwaysFormat.bdt(creditLimit)} · Platform commission 10%',
                              style: const TextStyle(
                                color: HiwaysColors.moss200,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed: _topUp,
                                    style: FilledButton.styleFrom(
                                      backgroundColor: HiwaysColors.white,
                                      foregroundColor: HiwaysColors.moss950,
                                    ),
                                    icon: const Icon(Icons.add_card_rounded,
                                        size: 18),
                                    label: Text(i18n.t('wallet.topup')),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed:
                                        balance > 0 ? _requestPayout : null,
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: HiwaysColors.white,
                                      side: const BorderSide(
                                        color: HiwaysColors.moss400,
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.payments_outlined,
                                      size: 18,
                                    ),
                                    label: Text(i18n.t('wallet.payout')),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Commission & Earnings Ledger (${_txs.length})',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      if (_txs.isEmpty)
                        const HiwaysEmptyState(
                          icon: Icons.receipt_outlined,
                          title: 'No wallet entries yet',
                          subtitle:
                              'Online trip credits, cash commission debits, top-ups, and payouts appear here.',
                        )
                      else
                        for (final tx in _txs) ...[
                          HiwaysCard(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        (tx['tx_type'] ?? 'entry')
                                            .toString()
                                            .replaceAll('_', ' ')
                                            .toUpperCase(),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${HiwaysFormat.bstDateTime(tx['created_at']?.toString())} · ${(tx['status'] ?? '').toString()}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  HiwaysFormat.bdt((tx['amount'] as num?) ?? 0),
                                  style: HiwaysFormat.tabularStyle(
                                    TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                      color: ((tx['amount'] as num?) ?? 0) < 0
                                          ? HiwaysColors.clay500
                                          : HiwaysColors.moss900,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                    ],
                  ),
                ),
    );
  }
}
