import 'package:flutter/material.dart';

import '../l10n/app_i18n.dart';
import '../network/api_client.dart';
import '../theme/hiways_theme.dart';
import 'hiways_primitives.dart';

/// Opens the itemized HiWayS Win-Win Segment Fare Splitting (HiWayS-WWS) Digital Receipt sheet.
Future<void> showDigitalReceiptSheet({
  required BuildContext context,
  required int bookingId,
  required ApiClient api,
  required AppI18n i18n,
  bool driverView = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => SizedBox(
      height: MediaQuery.sizeOf(ctx).height * 0.82,
      child: _DigitalReceiptSheet(
        bookingId: bookingId,
        api: api,
        i18n: i18n,
        driverView: driverView,
      ),
    ),
  );
}

class _DigitalReceiptSheet extends StatefulWidget {
  const _DigitalReceiptSheet({
    required this.bookingId,
    required this.api,
    required this.i18n,
    required this.driverView,
  });

  final int bookingId;
  final ApiClient api;
  final AppI18n i18n;
  final bool driverView;

  @override
  State<_DigitalReceiptSheet> createState() => _DigitalReceiptSheetState();
}

class _DigitalReceiptSheetState extends State<_DigitalReceiptSheet> {
  Map<String, dynamic>? _receipt;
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
      final data = await widget.api.getBookingReceipt(widget.bookingId);
      if (mounted) setState(() => _receipt = data);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 10, 8),
          child: Row(
            children: [
              const Icon(Icons.receipt_long_rounded,
                  color: HiwaysColors.moss900),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  i18n.t('receipt.title'),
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
        const Divider(),
        Expanded(
          child: _loading
              ? const HiwaysListSkeleton(itemCount: 3)
              : _error != null
                  ? HiwaysErrorState(
                      message: _error!,
                      onRetry: _load,
                      retryLabel: i18n.t('common.retry'),
                    )
                  : DigitalReceiptContent(
                      receipt: _receipt!,
                      i18n: i18n,
                      driverView: widget.driverView,
                    ),
        ),
      ],
    );
  }
}

/// Pure, testable widget rendering HiWayS-WWS itemized digital receipt data.
class DigitalReceiptContent extends StatelessWidget {
  const DigitalReceiptContent({
    super.key,
    required this.receipt,
    required this.i18n,
    this.driverView = false,
  });

  final Map<String, dynamic> receipt;
  final AppI18n i18n;
  final bool driverView;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final numStyle = HiwaysFormat.tabularStyle(theme.textTheme.titleMedium);

    final receiptNo = (receipt['receipt_number'] ?? 'HWS').toString();
    final agreed = (receipt['agreed_fare'] as num?)?.toInt() ?? 0;
    final finalFare = (receipt['final_fare'] as num?)?.toInt() ?? agreed;
    final savings = (agreed - finalFare).clamp(0, 1000000);
    final walletCredit = (receipt['rider_wallet_credit'] as num?)?.toInt() ?? 0;
    final commission = (receipt['platform_commission'] as num?)?.toInt() ?? 0;
    final driverNet = (receipt['driver_net'] as num?)?.toInt() ?? 0;
    final km = (receipt['contracted_km'] as num?)?.toDouble() ?? 0.0;
    final seats = (receipt['seats'] as num?)?.toInt() ?? 1;
    final category = (receipt['category'] ?? 'sedan').toString();
    final paymentMethod = (receipt['payment_method'] ?? 'cash').toString();
    final fareDetail = receipt['fare_detail'] is Map
        ? Map<String, dynamic>.from(receipt['fare_detail'] as Map)
        : const <String, dynamic>{};
    final overshootCharge = (fareDetail['overshoot_fare'] as num?)?.toInt() ?? 0;
    final driverInfo = receipt['driver'] is Map
        ? Map<String, dynamic>.from(receipt['driver'] as Map)
        : null;
    final vehicleInfo = driverInfo?['vehicle'] is Map
        ? Map<String, dynamic>.from(driverInfo!['vehicle'] as Map)
        : null;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Hero(
          tag: 'receipt_${receipt['booking_id']}',
          child: Material(
            color: Colors.transparent,
            child: HiwaysCard(
              color: HiwaysColors.moss900,
              borderColor: HiwaysColors.moss900,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        receiptNo,
                        style: const TextStyle(
                          color: HiwaysColors.moss200,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      HiwaysBadge(
                        label: i18n.statusLabel(
                          (receipt['status'] ?? 'completed').toString(),
                        ),
                        tone: HiwaysBadgeTone.moss,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    HiwaysFormat.bdt(finalFare),
                    style: HiwaysFormat.tabularStyle(
                      theme.textTheme.headlineMedium?.copyWith(
                        color: HiwaysColors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${i18n.vehicleLabel(category)} · $seats seat(s) · ${HiwaysFormat.km(km)} · ${paymentMethod.toUpperCase()}',
                    style: const TextStyle(
                      color: HiwaysColors.moss200,
                      fontSize: 13,
                    ),
                  ),
                  if (vehicleInfo != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      '${driverInfo?['first_name'] ?? 'Driver'} · ${vehicleInfo['model'] ?? ''} (${vehicleInfo['plate'] ?? ''})',
                      style: const TextStyle(
                        color: HiwaysColors.moss100,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),

        if (savings > 0) ...[
          HiwaysCard(
            color: HiwaysColors.sand100,
            borderColor: const Color(0xFFE6D9AE),
            child: Row(
              children: [
                const Icon(Icons.savings_outlined, color: Color(0xFF6B5B23)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Win-Win Shared Savings: ${HiwaysFormat.bdt(savings)}',
                        style: HiwaysFormat.tabularStyle(
                          const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF6B5B23),
                          ),
                        ),
                      ),
                      if (walletCredit > 0)
                        Text(
                          '${i18n.t('receipt.savingsCredited')}: +${HiwaysFormat.bdt(walletCredit)}',
                          style: HiwaysFormat.tabularStyle(
                            const TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFF6B5B23),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        HiwaysCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Fare Breakdown', style: theme.textTheme.titleSmall),
              const SizedBox(height: 12),
              _row('Max Contracted Solo Bid', HiwaysFormat.bdt(agreed), numStyle),
              if (savings > 0)
                _row(
                  'Shared Pool Split Discount',
                  '-${HiwaysFormat.bdt(savings)}',
                  numStyle.copyWith(color: HiwaysColors.moss700),
                ),
              if (overshootCharge > 0)
                _row(
                  'Overshoot (Sole Liability)',
                  '+${HiwaysFormat.bdt(overshootCharge)}',
                  numStyle.copyWith(color: HiwaysColors.clay500),
                ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Divider(),
              ),
              _row('Final Settled Fare', HiwaysFormat.bdt(finalFare), numStyle),
              if (driverView) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(),
                ),
                _row(
                  'Platform Commission',
                  '-${HiwaysFormat.bdt(commission)}',
                  numStyle.copyWith(color: HiwaysColors.clay500),
                ),
                _row(
                  'Driver Net Earnings',
                  HiwaysFormat.bdt(driverNet),
                  numStyle.copyWith(color: HiwaysColors.moss900),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        HiwaysCard(
          color: HiwaysColors.moss50,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'HiWayS-WWS Guarantees',
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              _guaranteeLine(i18n.t('receipt.capGuarantee')),
              const SizedBox(height: 6),
              _guaranteeLine(i18n.t('receipt.detourGuarantee')),
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(String label, String value, TextStyle valueStyle) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(value, style: valueStyle),
        ],
      ),
    );
  }

  Widget _guaranteeLine(String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.verified_outlined,
            size: 16, color: HiwaysColors.moss700),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 12.5, color: HiwaysColors.moss700),
          ),
        ),
      ],
    );
  }
}
