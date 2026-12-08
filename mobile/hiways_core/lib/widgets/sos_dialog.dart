import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_i18n.dart';
import '../network/api_client.dart';
import '../theme/hiways_theme.dart';
import 'hiways_primitives.dart';

/// Emergency SOS dialog: sends live GPS alert to `POST /api/safety/sos` + one-tap 999 dialer.
Future<void> showSosEmergencyDialog({
  required BuildContext context,
  required ApiClient api,
  required AppI18n i18n,
  int? bookingId,
  int? rideId,
}) {
  HiwaysMotion.sosImpact();
  return showDialog<void>(
    context: context,
    builder: (ctx) => _SosDialog(
      api: api,
      i18n: i18n,
      bookingId: bookingId,
      rideId: rideId,
    ),
  );
}

class _SosDialog extends StatefulWidget {
  const _SosDialog({
    required this.api,
    required this.i18n,
    this.bookingId,
    this.rideId,
  });

  final ApiClient api;
  final AppI18n i18n;
  final int? bookingId;
  final int? rideId;

  @override
  State<_SosDialog> createState() => _SosDialogState();
}

class _SosDialogState extends State<_SosDialog> {
  final _noteCtrl = TextEditingController();
  bool _sending = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _dispatchSos() async {
    HiwaysMotion.sosImpact();
    setState(() {
      _sending = true;
      _error = null;
    });
    double? lat;
    double? lng;
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 4),
        ),
      );
      lat = pos.latitude;
      lng = pos.longitude;
    } catch (_) {
      // Never block SOS dispatch if GPS times out.
    }

    try {
      await widget.api.triggerSos(
        bookingId: widget.bookingId,
        rideId: widget.rideId,
        lat: lat,
        lng: lng,
        note: _noteCtrl.text.trim(),
      );
      if (mounted) setState(() => _sent = true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _call999() async {
    HiwaysMotion.sosImpact();
    final uri = Uri(scheme: 'tel', path: '999');
    await launchUrl(uri);
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    return AlertDialog(
      backgroundColor: HiwaysColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Row(
        children: [
          Container(
            height: 36,
            width: 36,
            decoration: BoxDecoration(
              color: HiwaysColors.clay100,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.emergency_rounded,
              color: HiwaysColors.clay500,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              i18n.t('sos.title'),
              style: const TextStyle(
                color: HiwaysColors.clay500,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(i18n.t('sos.body')),
          const SizedBox(height: 12),
          if (_sent)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: HiwaysColors.moss100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                i18n.t('sos.sent'),
                style: const TextStyle(
                  color: HiwaysColors.moss900,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          else ...[
            TextField(
              controller: _noteCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                hintText: i18n.t('sos.noteHint'),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: const TextStyle(
                  color: HiwaysColors.clay500,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
          const SizedBox(height: 16),
          if (!_sent)
            HiwaysPrimaryButton(
              label: i18n.t('sos.sendAlert'),
              icon: Icons.warning_amber_rounded,
              backgroundColor: HiwaysColors.clay500,
              loading: _sending,
              onPressed: _dispatchSos,
            ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _call999,
            style: OutlinedButton.styleFrom(
              foregroundColor: HiwaysColors.clay500,
              side: const BorderSide(color: HiwaysColors.clay500, width: 1.4),
            ),
            icon: const Icon(Icons.call_rounded),
            label: Text(i18n.t('sos.call999')),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(i18n.t('common.close')),
        ),
      ],
    );
  }
}
