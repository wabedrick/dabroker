import 'dart:async';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/data/models/inquiry.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/inquiries/providers/conversation_provider.dart';
import 'package:broker_app/features/inquiries/widgets/site_visit_card.dart';
import 'package:broker_app/features/safety/models/report_subject.dart';
import 'package:broker_app/features/safety/widgets/report_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({
    super.key,
    this.bookingId,
    this.inquiryId,
    required this.title,
  }) : assert(bookingId != null || inquiryId != null);
  final String? bookingId, inquiryId;
  final String title;
  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen>
    with WidgetsBindingObserver {
  final _message = TextEditingController();
  final _scroll = ScrollController();
  final _newMessages = ValueNotifier(false);
  Timer? _timer;
  bool _foreground = true;
  ConversationKey get _key =>
      (bookingId: widget.bookingId, inquiryId: widget.inquiryId);
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual(authStateProvider.select((s) => s.user?.id), (
      old,
      current,
    ) {
      if (old != current) {
        _message.clear();
        _newMessages.value = false;
      }
    });
    _startPolling();
  }

  void _startPolling() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted && _foreground && ModalRoute.of(context)?.isCurrent == true) {
        ref.read(conversationProvider(_key).notifier).refresh();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _timer?.cancel();
    if (_foreground) {
      if (ModalRoute.of(context)?.isCurrent == true) {
        ref.read(conversationProvider(_key).notifier).refresh();
      }
      _startPolling();
    }
  }

  @override
  void didUpdateWidget(covariant ChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bookingId != widget.bookingId ||
        oldWidget.inquiryId != widget.inquiryId) {
      _message.clear();
      _newMessages.value = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _message.dispose();
    _scroll.dispose();
    _newMessages.dispose();
    super.dispose();
  }

  void _latest() {
    _newMessages.value = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send() async {
    final sentKey = _key;
    final sentUser = ref.read(authStateProvider).user?.id;
    final text = _message.text;
    final success = await ref
        .read(conversationProvider(_key).notifier)
        .send(text);
    if (!mounted ||
        !success ||
        sentKey != _key ||
        sentUser != ref.read(authStateProvider).user?.id) {
      return;
    }
    if (_message.text == text) _message.clear();
    _latest();
  }

  Future<void> _personAction(String action, InquirySender person) async {
    if (action == 'report') {
      await reportContent(context, ref, ReportSubject.person(person.id));
      return;
    }
    final blocked = await blockPerson(
      context,
      ref,
      userId: person.id,
      name: person.name,
    );
    if (blocked && mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final provider = conversationProvider(_key);
    final userId = ref.watch(authStateProvider.select((s) => s.user?.id));
    final state = ref.watch(provider);
    ref.listen(
      provider.select(
        (s) => s.entries.isEmpty ? null : s.entries.first.message.publicId,
      ),
      (old, current) {
        if (old == current || current == null) return;
        if (!_scroll.hasClients || _scroll.position.pixels < 120) {
          _latest();
        } else {
          _newMessages.value = true;
        }
      },
    );
    final colors = Theme.of(context).colorScheme;
    // The person on the other side of the conversation.
    final other = [
      state.inquiry?.sender,
      state.inquiry?.owner,
    ].whereType<InquirySender>().where((p) => p.id != 0 && p.id != userId);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Refresh conversation',
            onPressed: state.sending
                ? null
                : ref.read(provider.notifier).refresh,
            icon: const Icon(Icons.refresh),
          ),
          if (userId != null && other.isNotEmpty)
            PopupMenuButton<String>(
              tooltip: 'Conversation options',
              onSelected: (action) => _personAction(action, other.first),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'report',
                  child: Text('Report ${other.first.name}'),
                ),
                PopupMenuItem(
                  value: 'block',
                  child: Text('Block ${other.first.name}'),
                ),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          if (state.failed && state.inquiry != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  const Text('Could not refresh messages.'),
                  TextButton(
                    onPressed: ref.read(provider.notifier).refresh,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: state.loading
                ? const Center(child: CircularProgressIndicator())
                : state.inquiry == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.chat_bubble_outline, size: 40),
                          const SizedBox(height: 16),
                          Text(
                            userId == null
                                ? 'Sign in to view this conversation.'
                                : 'Could not load this conversation.',
                          ),
                          if (userId != null)
                            TextButton(
                              onPressed: ref.read(provider.notifier).refresh,
                              child: const Text('Retry'),
                            ),
                        ],
                      ),
                    ),
                  )
                : state.entries.isEmpty
                ? const Center(
                    child: Text('Start the conversation with a message.'),
                  )
                : ListView.builder(
                    controller: _scroll,
                    reverse: true,
                    padding: const EdgeInsets.all(16),
                    itemCount: state.entries.length,
                    itemBuilder: (context, index) => _MessageBubble(
                      key: ValueKey(state.entries[index].message.publicId),
                      entry: state.entries[index],
                      mine: state.entries[index].message.senderId == userId,
                      onReport: () => reportContent(
                        context,
                        ref,
                        ReportSubject.message(
                          state.entries[index].message.publicId,
                        ),
                      ),
                    ),
                  ),
          ),
          ValueListenableBuilder(
            valueListenable: _newMessages,
            builder: (_, value, _) => value
                ? TextButton.icon(
                    onPressed: _latest,
                    icon: const Icon(Icons.arrow_downward),
                    label: const Text('New messages'),
                  )
                : const SizedBox.shrink(),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border(top: BorderSide(color: colors.outlineVariant)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (state.deliveryUnconfirmed)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: AppNotice.warning(
                          message:
                              'Delivery not confirmed. Your draft is kept. Refresh and check before retrying.',
                        ),
                      ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _message,
                            readOnly: state.sending,
                            enabled: state.inquiry != null,
                            minLines: 1,
                            maxLines: 3,
                            textCapitalization: TextCapitalization.sentences,
                            keyboardType: TextInputType.multiline,
                            textInputAction: TextInputAction.newline,
                            decoration: const InputDecoration(
                              hintText: 'Write a message',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ValueListenableBuilder(
                          valueListenable: _message,
                          builder: (_, value, _) {
                            final valid =
                                value.text.trim().isNotEmpty &&
                                value.text.trim().runes.length <= 1000;
                            return IconButton.filled(
                              tooltip: 'Send message',
                              onPressed:
                                  valid &&
                                      !state.sending &&
                                      state.inquiry != null
                                  ? _send
                                  : null,
                              icon: state.sending
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.arrow_upward),
                            );
                          },
                        ),
                      ],
                    ),
                    ValueListenableBuilder(
                      valueListenable: _message,
                      builder: (_, value, _) => value.text.runes.length > 1000
                          ? Text(
                              'Use 1,000 characters or fewer.',
                              style: TextStyle(color: colors.error),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    super.key,
    required this.entry,
    required this.mine,
    required this.onReport,
  });
  final ConversationEntry entry;
  final bool mine;
  final VoidCallback onReport;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * .82,
                ),
                child: entry.visit != null
                    ? SiteVisitCard(data: entry.visit!, isSender: mine)
                    : DecoratedBox(
                        decoration: BoxDecoration(
                          color: mine
                              ? colors.primaryContainer
                              : colors.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                entry.message.message,
                                style: TextStyle(
                                  color: mine
                                      ? colors.onPrimaryContainer
                                      : colors.onSurface,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                entry.time,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: mine
                                          ? colors.onPrimaryContainer
                                          : colors.onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
              ),
            ),
            if (!mine)
              IconButton(
                tooltip: 'Report this message',
                iconSize: 18,
                color: colors.onSurfaceVariant,
                icon: const Icon(Icons.flag_outlined),
                onPressed: onReport,
              ),
          ],
        ),
      ),
    );
  }
}
