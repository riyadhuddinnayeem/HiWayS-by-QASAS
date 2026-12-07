import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../network/api_client.dart';
import '../theme/hiways_theme.dart';

/// Emergency SOS Alert dialog: triggers instant Admin Command Center alert
/// (`POST /api/safety/sos`) + provides one-tap 999 National Emergency dialer.
Future<void> showSosDialog(
  BuildContext context, {
  required HiwaysApiClient api,
  int? rideId,
  int? bookingId,
  double lat = 23.7808,
  double lng = 90.4009,
}) async {
  final noteCtrl = TextEditingController();
  bool busy = false;
  bool sent = false;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.emergency, color: HiwaysColors.clay500),
            SizedBox(width: 8),
            Text('SOS Emergency', style: TextStyle(fontWeight: FontWeight.w800)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Alert HiWayS Live Operations immediately with your GPS location, or dial 999 National Emergency Service.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                hintText: 'Optional note (e.g., unsafe driving, breakdown)',
              ),
            ),
            if (sent) ...[
              const SizedBox(height: 10),
              const Text(
                'SOS Alert sent to HiWayS Command Center.',
                style: TextStyle(
                  color: HiwaysColors.clay500,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              final uri = Uri(scheme: 'tel', path: '999');
              if (await canLaunchUrl(uri)) await launchUrl(uri);
            },
            icon: const Icon(Icons.call, color: HiwaysColors.clay500),
            label: const Text('Dial 999', style: TextStyle(color: HiwaysColors.clay500)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: HiwaysColors.clay500),
            onPressed: busy || sent
                ? null
                : () async {
                    setState(() => busy = true);
                    try {
                      await api.post('/api/safety/sos', body: {
                        'ride_id': ?rideId,
                        'booking_id': ?bookingId,
                        'lat': lat,
                        'lng': lng,
                        'note': noteCtrl.text.trim().isEmpty
                            ? 'Mobile SOS triggered'
                            : noteCtrl.text.trim(),
                      });
                      setState(() {
                        busy = false;
                        sent = true;
                      });
                    } catch (e) {
                      setState(() => busy = false);
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(content: Text(e.toString())),
                        );
                      }
                    }
                  },
            child: Text(busy ? 'Sending...' : 'Send SOS Alert'),
          ),
        ],
      ),
    ),
  );
  noteCtrl.dispose();
}
