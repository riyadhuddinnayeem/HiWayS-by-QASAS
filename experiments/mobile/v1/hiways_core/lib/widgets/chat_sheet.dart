import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../network/api_client.dart';
import '../network/realtime_service.dart';
import '../theme/hiways_theme.dart';

/// Per-booking real-time WebSocket Chat + Time-Boxed Phone Reveal sheet.
class BookingChatSheet extends StatefulWidget {
  const BookingChatSheet({
    super.key,
    required this.bookingId,
    required this.peerName,
    required this.currentUserId,
    required this.api,
    required this.realtime,
  });

  final int bookingId;
  final String peerName;
  final int currentUserId;
  final HiwaysApiClient api;
  final RealtimeService realtime;

  @override
  State<BookingChatSheet> createState() => _BookingChatSheetState();
}

class _BookingChatSheetState extends State<BookingChatSheet> {
  final _ctrl = TextEditingController();
  List<Map<String, dynamic>> _messages = [];
  String? _phone;
  bool _loading = true;
  bool _sending = false;
  StreamSubscription? _sub;

  @override
  void initState() {
    super.initState();
    _load();
    _sub = widget.realtime.events.listen((ev) {
      if (ev['type'] == 'chat.message') {
        _load(silent: true);
      }
    });
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final msgs = await widget.api.get('/api/bookings/${widget.bookingId}/chat');
      final contact = await widget.api.get('/api/bookings/${widget.bookingId}/contact');
      if (!mounted) return;
      setState(() {
        _messages = (msgs is List)
            ? msgs.whereType<Map<String, dynamic>>().toList()
            : [];
        if (contact is Map<String, dynamic> && contact['phone'] is String) {
          _phone = contact['phone'] as String;
        }
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _ctrl.text).trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await widget.api.post(
        '/api/bookings/${widget.bookingId}/chat',
        body: {'body': text},
      );
      if (preset == null) _ctrl.clear();
      await _load(silent: true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _call() async {
    if (_phone == null || _phone!.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: _phone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 12,
          bottom: MediaQuery.of(context).viewInsets.bottom + 12,
        ),
        child: SizedBox(
          height: 460,
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Chat · ${widget.peerName}',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                        ),
                        Text(
                          _phone != null ? 'Phone: $_phone' : 'Phone masked for privacy',
                          style: const TextStyle(fontSize: 12, color: HiwaysColors.moss600),
                        ),
                      ],
                    ),
                  ),
                  if (_phone != null)
                    IconButton.filled(
                      style: IconButton.styleFrom(backgroundColor: HiwaysColors.moss900),
                      onPressed: _call,
                      icon: const Icon(Icons.call, color: Colors.white, size: 18),
                    ),
                ],
              ),
              const Divider(height: 18),
              Wrap(
                spacing: 6,
                children: [
                  "I'm at the pickup point",
                  '5 mins away',
                  'Please call me',
                ].map((q) {
                  return ActionChip(
                    label: Text(q, style: const TextStyle(fontSize: 11)),
                    onPressed: () => _send(q),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _messages.isEmpty
                        ? const Center(
                            child: Text(
                              'No messages yet. Say hello!',
                              style: TextStyle(color: HiwaysColors.moss600),
                            ),
                          )
                        : ListView.builder(
                            itemCount: _messages.length,
                            itemBuilder: (_, i) {
                              final m = _messages[i];
                              final mine = m['sender_id'] == widget.currentUserId;
                              return Align(
                                alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                                child: Container(
                                  margin: const EdgeInsets.symmetric(vertical: 3),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: mine ? HiwaysColors.moss900 : HiwaysColors.moss100,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Text(
                                    m['body']?.toString() ?? '',
                                    style: TextStyle(
                                      color: mine ? Colors.white : HiwaysColors.moss950,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      decoration: const InputDecoration(hintText: 'Write a message...'),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    style: IconButton.styleFrom(backgroundColor: HiwaysColors.moss900),
                    onPressed: _sending ? null : () => _send(),
                    icon: const Icon(Icons.send, color: Colors.white),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
