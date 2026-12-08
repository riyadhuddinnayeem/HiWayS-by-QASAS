import 'package:flutter/material.dart';
import 'package:hiways_core/hiways_core.dart';

/// Rider Account Hub: Rider Wallet (shared-ride savings + withdrawal),
/// instant EN/বাংলা toggle, Biometric Lock, Saved Places, Notifications, Ratings, Disputes.
class RiderAccountScreen extends StatefulWidget {
  const RiderAccountScreen({
    super.key,
    required this.api,
    required this.auth,
    required this.i18n,
  });

  final ApiClient api;
  final AuthController auth;
  final AppI18n i18n;

  @override
  State<RiderAccountScreen> createState() => _RiderAccountScreenState();
}

class _RiderAccountScreenState extends State<RiderAccountScreen> {
  Map<String, dynamic>? _wallet;
  List<Map<String, dynamic>> _txs = const [];
  bool _biometricAvailable = false;
  bool _biometricEnabled = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final bioAvail = await widget.auth.biometricGuard.isAvailable();
      final bioOn = await widget.auth.biometricGuard.isEnabled();
      final results = await Future.wait([
        widget.api.getRiderWallet(),
        widget.api.listTransactions(walletType: 'rider'),
      ]);
      if (!mounted) return;
      setState(() {
        _biometricAvailable = bioAvail;
        _biometricEnabled = bioOn;
        _wallet = results[0] as Map<String, dynamic>;
        _txs = results[1] as List<Map<String, dynamic>>;
      });
    } catch (_) {
      // Partial load resilient when offline.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _withdrawSavings() async {
    final balance = (_wallet?['balance'] as num?)?.toInt() ?? 0;
    if (balance <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No withdrawable wallet savings yet.')),
      );
      return;
    }

    final amountCtrl = TextEditingController(text: '$balance');
    final accountCtrl = TextEditingController(
      text: widget.auth.user?.phone ?? '',
    );
    var gateway = 'bkash';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: Text(widget.i18n.t('wallet.withdraw')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Amount (max ${HiwaysFormat.bdt(balance)})',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: accountCtrl,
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
              child: const Text('Request'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      final amt = int.tryParse(amountCtrl.text.trim()) ?? 0;
      if (amt > 0 && accountCtrl.text.trim().length >= 6) {
        try {
          await widget.api.requestRiderWithdraw(
            amount: amt,
            gateway: gateway,
            accountNumber: accountCtrl.text.trim(),
          );
          await _load();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Withdrawal request submitted.')),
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
    amountCtrl.dispose();
    accountCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final user = widget.auth.user;
    final balance = (_wallet?['balance'] as num?)?.toInt() ?? 0;

    return Scaffold(
      appBar: AppBar(title: Text(i18n.t('tab.account'))),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Profile Header
            HiwaysCard(
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: HiwaysColors.moss900,
                    child: Text(
                      (user?.fullName.isNotEmpty == true
                              ? user!.fullName[0]
                              : 'R')
                          .toUpperCase(),
                      style: const TextStyle(
                        color: HiwaysColors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user?.fullName ?? 'Passenger',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          '@${user?.username ?? ''} · ${user?.phone ?? user?.email ?? ''}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Rider Wallet Card (Instant Shared Savings)
            HiwaysCard(
              color: HiwaysColors.moss900,
              borderColor: HiwaysColors.moss900,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    i18n.t('wallet.riderTitle'),
                    style: const TextStyle(
                      color: HiwaysColors.moss200,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (_loading)
                    const HiwaysShimmerBox(height: 30, width: 120)
                  else
                    Text(
                      HiwaysFormat.bdt(balance),
                      style: HiwaysFormat.tabularStyle(
                        Theme.of(context)
                            .textTheme
                            .headlineMedium
                            ?.copyWith(color: HiwaysColors.white),
                      ),
                    ),
                  const SizedBox(height: 6),
                  const Text(
                    'Shared-ride savings from upfront online payments credit here instantly on drop-off.',
                    style: TextStyle(color: HiwaysColors.moss200, fontSize: 12),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: balance > 0 ? _withdrawSavings : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: HiwaysColors.white,
                      foregroundColor: HiwaysColors.moss950,
                    ),
                    icon: const Icon(Icons.account_balance_wallet_outlined,
                        size: 18),
                    label: Text(i18n.t('wallet.withdraw')),
                  ),
                ],
              ),
            ),
            if (_txs.isNotEmpty) ...[
              const SizedBox(height: 12),
              HiwaysCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Recent Wallet Activity',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    for (final tx in _txs.take(5))
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text((tx['tx_type'] ?? 'transaction').toString()),
                        subtitle: Text(
                          HiwaysFormat.bstDateTime(tx['created_at']?.toString()),
                        ),
                        trailing: Text(
                          HiwaysFormat.bdt((tx['amount'] as num?) ?? 0),
                          style: HiwaysFormat.tabularStyle(
                            const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),

            // Preferences & Sub-screens
            HiwaysCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.translate_rounded),
                    title: Text(i18n.t('common.language')),
                    trailing: SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'en', label: Text('EN')),
                        ButtonSegment(value: 'bn', label: Text('বাংলা')),
                      ],
                      selected: {i18n.lang},
                      onSelectionChanged: (s) =>
                          widget.auth.switchLanguage(s.first),
                    ),
                  ),
                  if (_biometricAvailable)
                    SwitchListTile(
                      secondary: const Icon(Icons.fingerprint_rounded),
                      title: const Text('Biometric App Lock'),
                      value: _biometricEnabled,
                      onChanged: (v) async {
                        await widget.auth.biometricGuard.setEnabled(v);
                        setState(() => _biometricEnabled = v);
                      },
                    ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.bookmark_outline_rounded),
                    title: Text(i18n.t('common.savedPlaces')),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => SavedPlacesScreen(
                          api: widget.api,
                          i18n: i18n,
                        ),
                      ),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.notifications_none_rounded),
                    title: Text(i18n.t('common.notifications')),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => NotificationsScreen(
                          api: widget.api,
                          i18n: i18n,
                        ),
                      ),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.star_outline_rounded),
                    title: Text(i18n.t('common.ratings')),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => RatingsScreen(
                          api: widget.api,
                          i18n: i18n,
                        ),
                      ),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.gavel_outlined),
                    title: Text(i18n.t('common.disputes')),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => DisputesScreen(
                          api: widget.api,
                          i18n: i18n,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => widget.auth.signOut(),
              style: OutlinedButton.styleFrom(
                foregroundColor: HiwaysColors.clay500,
                side: const BorderSide(color: HiwaysColors.clay500),
              ),
              icon: const Icon(Icons.logout_rounded),
              label: Text(i18n.t('auth.signOut')),
            ),
          ],
        ),
      ),
    );
  }
}
