import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../network/api_client.dart';

class QueuedGpsPing {
  QueuedGpsPing({
    required this.rideId,
    required this.lat,
    required this.lng,
    required this.tsIso,
  });

  final int rideId;
  final double lat;
  final double lng;
  final String tsIso;

  Map<String, dynamic> toJson() => {
        'ride_id': rideId,
        'lat': lat,
        'lng': lng,
        'ts': tsIso,
      };

  static QueuedGpsPing fromJson(Map<String, dynamic> j) => QueuedGpsPing(
        rideId: (j['ride_id'] as num).toInt(),
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
        tsIso: j['ts'] as String? ?? DateTime.now().toUtc().toIso8601String(),
      );
}

/// Highway offline resilience: persists GPS pings locally when mobile internet
/// drops between districts, and flushes them in chronological order on reconnect.
class OfflineGpsQueue extends ChangeNotifier {
  OfflineGpsQueue({this.storageFile});

  final File? storageFile;
  final List<QueuedGpsPing> _items = [];
  bool _flushing = false;

  int get pendingCount => _items.length;
  bool get isFlushing => _flushing;

  Future<File> _resolveFile() async {
    if (storageFile != null) return storageFile!;
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/hiways_offline_gps_queue.json');
  }

  Future<void> load() async {
    try {
      final f = await _resolveFile();
      if (!await f.exists()) return;
      final raw = await f.readAsString();
      final list = jsonDecode(raw);
      if (list is List) {
        _items
          ..clear()
          ..addAll(list
              .whereType<Map<String, dynamic>>()
              .map(QueuedGpsPing.fromJson));
        notifyListeners();
      }
    } catch (_) {
      // Ignore corrupt cache safely
    }
  }

  Future<void> _persist() async {
    try {
      final f = await _resolveFile();
      await f.writeAsString(jsonEncode(_items.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }

  /// Sends a GPS ping immediately; if network fails, queues it locally.
  Future<bool> sendOrQueue(
    HiwaysApiClient api, {
    required int rideId,
    required double lat,
    required double lng,
  }) async {
    try {
      await api.post('/api/rides/$rideId/location', body: {'lat': lat, 'lng': lng});
      if (_items.isNotEmpty) {
        unawaited(flush(api));
      }
      return true;
    } catch (_) {
      _items.add(QueuedGpsPing(
        rideId: rideId,
        lat: lat,
        lng: lng,
        tsIso: DateTime.now().toUtc().toIso8601String(),
      ));
      // Keep queue bounded to last 300 pings (~40 minutes of driving)
      if (_items.length > 300) {
        _items.removeRange(0, _items.length - 300);
      }
      await _persist();
      notifyListeners();
      return false;
    }
  }

  Future<int> flush(HiwaysApiClient api) async {
    if (_flushing || _items.isEmpty) return 0;
    _flushing = true;
    notifyListeners();
    int sent = 0;
    try {
      while (_items.isNotEmpty) {
        final head = _items.first;
        try {
          await api.post(
            '/api/rides/${head.rideId}/location',
            body: {'lat': head.lat, 'lng': head.lng},
          );
          _items.removeAt(0);
          sent++;
        } catch (_) {
          break; // Still offline; keep remaining pings in order
        }
      }
      await _persist();
    } finally {
      _flushing = false;
      notifyListeners();
    }
    return sent;
  }
}

void unawaited(Future<void> f) {}
