import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_i18n.dart';
import '../network/api_client.dart';
import '../network/realtime_service.dart';
import '../offline/gps_ping_queue.dart';
import '../theme/hiways_theme.dart';
import 'hiways_primitives.dart';

/// Opens the live real-time booking chat bottom sheet with quick-reply chips & offline draft queue.
Future<void> showBookingChatSheet({
  required BuildContext context,
  required int bookingId,
  required int currentUserId,
  required ApiClient api,
  required RealtimeService realtime,
  required AppI18n i18n,
  GpsPingQueue? offlineQueue,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(ctx).height * 0.72,
        child: _BookingChatSheet(
          bookingId: bookingId,
          currentUserId: currentUserId,
          api: api,
          realtime: realtime,
          i18n: i18n,
          offlineQueue: offlineQueue,
        ),
      ),
    ),
  );
}

class _BookingChatSheet extends StatefulWidget {
  const _BookingChatSheet({
    required this.bookingId,
    required this.currentUserId,
    required this.api,
    required this.realtime,
    required this.i18n,
    this.offlineQueue,
  });

  final int bookingId;
  final int currentUserId;
  final ApiClient api;
  final RealtimeService realtime;
  final AppI18n i18n;
  final GpsPingQueue? offlineQueue;

  @override
  State<_BookingChatSheet> createState() => _BookingChatSheetState();
}

class _BookingChatSheetState extends State<_BookingChatSheet> {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  StreamSubscription<RealtimeEvent>? _wsSub;

  List<Map<String, dynamic>> _messages = const [];
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _wsSub = widget.realtime.events.listen((event) {
      if (event.type == HiwaysWsEvent.chatMessage &&
          event.payload['booking_id'] == widget.bookingId) {
        _load(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      await widget.offlineQueue?.flushChatDrafts(
        widget.bookingId,
        (body, isQr) => widget.api.sendChat(
          widget.bookingId,
          body: body,
          isQuickReply: isQr,
        ),
      );
      final msgs = await widget.api.listChat(widget.bookingId);
      if (!mounted) return;
      setState(() => _messages = msgs);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
        }
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send(String text, {bool isQuickReply = false}) async {
    final body = text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final msg = await widget.api.sendChat(
        widget.bookingId,
        body: body,
        isQuickReply: isQuickReply,
      );
      _inputCtrl.clear();
      if (!mounted) return;
      setState(() => _messages = [..._messages, msg]);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.animateTo(
            _scrollCtrl.position.maxScrollExtent,
            duration: HiwaysMotion.micro,
            curve: HiwaysMotion.easeOut,
          );
        }
      });
    } on ApiException catch (e) {
      if (e.isOffline && widget.offlineQueue != null) {
        await widget.offlineQueue!.enqueueChatDraft(
          bookingId: widget.bookingId,
          body: body,
          isQuickReply: isQuickReply,
        );
        _inputCtrl.clear();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Queued offline — will send automatically when signal returns.'),
            ),
          );
        }
      } else if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final quickReplies = [
      i18n.t('chat.qr1'),
      i18n.t('chat.qr2'),
      i18n.t('chat.qr3'),
    ];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 10, 8),
          child: Row(
            children: [
              const Icon(Icons.chat_bubble_outline_rounded,
                  color: HiwaysColors.moss900),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${i18n.t('chat.title')} #${widget.bookingId}',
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
                  : _messages.isEmpty
                      ? const HiwaysEmptyState(
                          icon: Icons.forum_outlined,
                          title: 'Coordinate your highway pickup',
                          subtitle:
                              'Tap a quick reply below or write a message.',
                        )
                      : ListView.builder(
                          controller: _scrollCtrl,
                          padding: const EdgeInsets.all(14),
                          itemCount: _messages.length,
                          itemBuilder: (_, idx) {
                            final m = _messages[idx];
                            final mine = m['sender_id'] == widget.currentUserId;
                            return Align(
                              alignment: mine
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 13,
                                  vertical: 9,
                                ),
                                constraints: BoxConstraints(
                                  maxWidth:
                                      MediaQuery.sizeOf(context).width * 0.76,
                                ),
                                decoration: BoxDecoration(
                                  color: mine
                                      ? HiwaysColors.moss900
                                      : HiwaysColors.moss100,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (!mine && m['sender_name'] != null)
                                      Text(
                                        m['sender_name'].toString(),
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: HiwaysColors.moss700,
                                        ),
                                      ),
                                    Text(
                                      (m['body'] ?? '').toString(),
                                      style: TextStyle(
                                        color: mine
                                            ? HiwaysColors.white
                                            : HiwaysColors.moss950,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
        ),
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: quickReplies.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, idx) {
              final qr = quickReplies[idx];
              return ActionChip(
                label: Text(qr),
                onPressed: _sending ? null : () => _send(qr, isQuickReply: true),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _inputCtrl,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (v) => _send(v),
                  decoration: InputDecoration(
                    hintText: i18n.t('chat.hint'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _sending ? null : () => _send(_inputCtrl.text),
                style: IconButton.styleFrom(
                  backgroundColor: HiwaysColors.moss900,
                  foregroundColor: HiwaysColors.white,
                  minimumSize: const Size(48, 48),
                ),
                icon: _sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: HiwaysColors.white,
                        ),
                      )
                    : const Icon(Icons.send_rounded),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
