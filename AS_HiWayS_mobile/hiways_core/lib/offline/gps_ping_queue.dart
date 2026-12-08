import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class QueuedGpsPing {
  const QueuedGpsPing({
    required this.id,
    required this.rideId,
    required this.lat,
    required this.lng,
    required this.recordedAtMs,
  });

  final int id;
  final int rideId;
  final double lat;
  final double lng;
  final int recordedAtMs;
}

class QueuedChatDraft {
  const QueuedChatDraft({
    required this.id,
    required this.bookingId,
    required this.body,
    required this.isQuickReply,
    required this.createdAtMs,
  });

  final int id;
  final int bookingId;
  final String body;
  final bool isQuickReply;
  final int createdAtMs;
}

/// Abstract persistence interface for SQLite or in-memory unit tests.
abstract class OfflineQueueStore {
  Future<int> insertPing({
    required int rideId,
    required double lat,
    required double lng,
    required int recordedAtMs,
  });
  Future<List<QueuedGpsPing>> readPings({int limit = 100});
  Future<void> deletePing(int id);
  Future<int> countPings();

  Future<int> insertChatDraft({
    required int bookingId,
    required String body,
    required bool isQuickReply,
    required int createdAtMs,
  });
  Future<List<QueuedChatDraft>> readChatDrafts(int bookingId);
  Future<void> deleteChatDraft(int id);
}

/// SQLite-backed offline queue for Bangladesh highway cellular dead zones.
class SqliteOfflineQueueStore implements OfflineQueueStore {
  SqliteOfflineQueueStore({String dbName = 'hiways_offline_queue.db'})
      : _dbName = dbName;

  final String _dbName;
  Database? _db;

  Future<Database> _open() async {
    if (_db != null) return _db!;
    final dir = await getDatabasesPath();
    final path = p.join(dir, _dbName);
    _db = await openDatabase(
      path,
      version: 1,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE gps_pings (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            ride_id INTEGER NOT NULL,
            lat REAL NOT NULL,
            lng REAL NOT NULL,
            recorded_at_ms INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE chat_drafts (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            booking_id INTEGER NOT NULL,
            body TEXT NOT NULL,
            is_quick_reply INTEGER NOT NULL DEFAULT 0,
            created_at_ms INTEGER NOT NULL
          )
        ''');
      },
    );
    return _db!;
  }

  @override
  Future<int> insertPing({
    required int rideId,
    required double lat,
    required double lng,
    required int recordedAtMs,
  }) async {
    final db = await _open();
    return db.insert('gps_pings', <String, Object?>{
      'ride_id': rideId,
      'lat': lat,
      'lng': lng,
      'recorded_at_ms': recordedAtMs,
    });
  }

  @override
  Future<List<QueuedGpsPing>> readPings({int limit = 100}) async {
    final db = await _open();
    final rows = await db.query(
      'gps_pings',
      orderBy: 'recorded_at_ms ASC, id ASC',
      limit: limit,
    );
    return rows
        .map(
          (r) => QueuedGpsPing(
            id: r['id'] as int,
            rideId: r['ride_id'] as int,
            lat: (r['lat'] as num).toDouble(),
            lng: (r['lng'] as num).toDouble(),
            recordedAtMs: r['recorded_at_ms'] as int,
          ),
        )
        .toList();
  }

  @override
  Future<void> deletePing(int id) async {
    final db = await _open();
    await db.delete('gps_pings', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<int> countPings() async {
    final db = await _open();
    final res = await db.rawQuery('SELECT COUNT(*) AS c FROM gps_pings');
    return Sqflite.firstIntValue(res) ?? 0;
  }

  @override
  Future<int> insertChatDraft({
    required int bookingId,
    required String body,
    required bool isQuickReply,
    required int createdAtMs,
  }) async {
    final db = await _open();
    return db.insert('chat_drafts', <String, Object?>{
      'booking_id': bookingId,
      'body': body,
      'is_quick_reply': isQuickReply ? 1 : 0,
      'created_at_ms': createdAtMs,
    });
  }

  @override
  Future<List<QueuedChatDraft>> readChatDrafts(int bookingId) async {
    final db = await _open();
    final rows = await db.query(
      'chat_drafts',
      where: 'booking_id = ?',
      whereArgs: [bookingId],
      orderBy: 'created_at_ms ASC, id ASC',
    );
    return rows
        .map(
          (r) => QueuedChatDraft(
            id: r['id'] as int,
            bookingId: r['booking_id'] as int,
            body: r['body'] as String,
            isQuickReply: (r['is_quick_reply'] as int) == 1,
            createdAtMs: r['created_at_ms'] as int,
          ),
        )
        .toList();
  }

  @override
  Future<void> deleteChatDraft(int id) async {
    final db = await _open();
    await db.delete('chat_drafts', where: 'id = ?', whereArgs: [id]);
  }
}

/// Deterministic in-memory offline store for unit tests.
class MemoryOfflineQueueStore implements OfflineQueueStore {
  int _seq = 1;
  final List<QueuedGpsPing> _pings = [];
  final List<QueuedChatDraft> _drafts = [];

  @override
  Future<int> insertPing({
    required int rideId,
    required double lat,
    required double lng,
    required int recordedAtMs,
  }) async {
    final id = _seq++;
    _pings.add(
      QueuedGpsPing(
        id: id,
        rideId: rideId,
        lat: lat,
        lng: lng,
        recordedAtMs: recordedAtMs,
      ),
    );
    return id;
  }

  @override
  Future<List<QueuedGpsPing>> readPings({int limit = 100}) async {
    return _pings.take(limit).toList();
  }

  @override
  Future<void> deletePing(int id) async {
    _pings.removeWhere((p) => p.id == id);
  }

  @override
  Future<int> countPings() async => _pings.length;

  @override
  Future<int> insertChatDraft({
    required int bookingId,
    required String body,
    required bool isQuickReply,
    required int createdAtMs,
  }) async {
    final id = _seq++;
    _drafts.add(
      QueuedChatDraft(
        id: id,
        bookingId: bookingId,
        body: body,
        isQuickReply: isQuickReply,
        createdAtMs: createdAtMs,
      ),
    );
    return id;
  }

  @override
  Future<List<QueuedChatDraft>> readChatDrafts(int bookingId) async {
    return _drafts.where((d) => d.bookingId == bookingId).toList();
  }

  @override
  Future<void> deleteChatDraft(int id) async {
    _drafts.removeWhere((d) => d.id == id);
  }
}

/// Highway dead-zone GPS ping & chat draft queue with ordered auto-flush.
class GpsPingQueue extends ChangeNotifier {
  GpsPingQueue({OfflineQueueStore? store})
      : _store = store ?? SqliteOfflineQueueStore();

  final OfflineQueueStore _store;
  int _pendingCount = 0;
  bool _flushing = false;

  int get pendingCount => _pendingCount;
  bool get isFlushing => _flushing;

  Future<void> refreshCount() async {
    _pendingCount = await _store.countPings();
    notifyListeners();
  }

  Future<void> enqueuePing({
    required int rideId,
    required double lat,
    required double lng,
  }) async {
    await _store.insertPing(
      rideId: rideId,
      lat: lat,
      lng: lng,
      recordedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    await refreshCount();
  }

  /// Sends queued pings strictly in chronological order; stops on first network error.
  Future<int> flushPings(
    Future<void> Function(int rideId, double lat, double lng) sender,
  ) async {
    if (_flushing) return 0;
    _flushing = true;
    var flushed = 0;
    try {
      final batch = await _store.readPings(limit: 200);
      for (final ping in batch) {
        try {
          await sender(ping.rideId, ping.lat, ping.lng);
          await _store.deletePing(ping.id);
          flushed++;
        } catch (_) {
          // Stop flushing so remaining pings preserve order until network returns.
          break;
        }
      }
      await refreshCount();
      return flushed;
    } finally {
      _flushing = false;
    }
  }

  Future<void> enqueueChatDraft({
    required int bookingId,
    required String body,
    bool isQuickReply = false,
  }) async {
    await _store.insertChatDraft(
      bookingId: bookingId,
      body: body,
      isQuickReply: isQuickReply,
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );
  }

  Future<int> flushChatDrafts(
    int bookingId,
    Future<void> Function(String body, bool isQuickReply) sender,
  ) async {
    final drafts = await _store.readChatDrafts(bookingId);
    var flushed = 0;
    for (final d in drafts) {
      try {
        await sender(d.body, d.isQuickReply);
        await _store.deleteChatDraft(d.id);
        flushed++;
      } catch (_) {
        break;
      }
    }
    return flushed;
  }
}
