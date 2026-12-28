import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/help/help_content_repository.dart';
import '../../core/help/help_engine.dart';
import '../../core/help/help_question_repository.dart';
import '../../core/help/help_topic.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../features/business/application/business_providers.dart';

// =====================================================================
// Opening and closing the pop-up
// =====================================================================

OverlayEntry? _popup;
StreamSubscription<AuthState>? _signOutWatcher;

/// Opens the help chat as a small window. Call it from any button:
///   onPressed: () => showHelpChat(context)
///
/// Big screens: a floating window at the bottom right. The app behind it
/// stays usable, so the user can follow the steps while reading them.
/// Phones: a sheet from the bottom that covers most of the screen.
void showHelpChat(BuildContext context) {
  final router = GoRouter.of(context);
  final isWide = MediaQuery.sizeOf(context).width >= 600;

  if (!isWide) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      clipBehavior: Clip.antiAlias,
      builder: (sheetContext) => Padding(
        // Keeps the text field above the keyboard.
        padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(sheetContext).bottom),
        child: FractionallySizedBox(
          heightFactor: 0.85,
          child: HelpChatView(
            showHeader: true,
            onClose: () => Navigator.of(sheetContext).pop(),
            onOpenPath: (path) {
              Navigator.of(sheetContext).pop();
              router.go(path);
            },
          ),
        ),
      ),
    );
    return;
  }

  // A second tap on the help button closes the window again.
  if (_popup != null) {
    closeHelpChat();
    return;
  }
  final entry = OverlayEntry(
    builder: (_) => _FloatingHelpWindow(
      onClose: closeHelpChat,
      onOpenPath: router.go,
    ),
  );
  _popup = entry;
  Overlay.of(context, rootOverlay: true).insert(entry);

  // The window must not stay on top of the login screen.
  _signOutWatcher =
      Supabase.instance.client.auth.onAuthStateChange.listen((data) {
    if (data.event == AuthChangeEvent.signedOut) closeHelpChat();
  });
}

/// Closes the floating window. The conversation is kept.
void closeHelpChat() {
  _signOutWatcher?.cancel();
  _signOutWatcher = null;
  final entry = _popup;
  _popup = null;
  entry?.remove();
  entry?.dispose();
}

/// The window on big screens. It can be moved by dragging its title bar.
class _FloatingHelpWindow extends StatefulWidget {
  final VoidCallback onClose;
  final void Function(String path) onOpenPath;
  const _FloatingHelpWindow({required this.onClose, required this.onOpenPath});

  @override
  State<_FloatingHelpWindow> createState() => _FloatingHelpWindowState();
}

class _FloatingHelpWindowState extends State<_FloatingHelpWindow> {
  static const double _gap = 16;

  /// Null = the usual place at the bottom right.
  Offset? _position;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final freeHeight = screen.height - keyboard;

    // Never bigger than the screen.
    final width = (screen.width - 2 * _gap).clamp(0.0, 380.0);
    final height = (freeHeight - 2 * _gap).clamp(0.0, 560.0);
    final maxLeft = screen.width - width - _gap;
    final maxTop = freeHeight - height - _gap;

    // Stay on the screen, also after the browser window is made smaller.
    final wanted = _position ?? Offset(maxLeft, maxTop);
    final left = wanted.dx.clamp(_gap, maxLeft < _gap ? _gap : maxLeft);
    final top = wanted.dy.clamp(_gap, maxTop < _gap ? _gap : maxTop);

    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: Material(
        elevation: 8,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: HelpChatView(
          showHeader: true,
          onClose: widget.onClose,
          onOpenPath: widget.onOpenPath,
          onDrag: (delta) =>
              setState(() => _position = Offset(left, top) + delta),
        ),
      ),
    );
  }
}

// =====================================================================
// The chat itself, used by the pop-up and by the full Help page
// =====================================================================

class _ChatBubble {
  final String text;
  final bool isUser;

  /// Steps, tip, "Open" button and suggestions. Null for the user's own text.
  final HelpReply? reply;

  const _ChatBubble(this.text, this.isUser, {this.reply});
}

/// The conversation stays here while the app is running, so the steps are
/// still there when the user comes back from another tab.
class _HelpSession {
  String? userId;
  HelpEngine engine = HelpEngine();

  final _content = HelpContentRepository();
  bool _savedCopyLoaded = false;
  bool _isRefreshing = false;
  DateTime? _lastRefresh;
  List<_ChatBubble> messages = [];

  /// The last question the user typed, and what the chat answered.
  String lastQuestion = '';
  String lastTopicId = '';
  bool lastHadAnswer = false;
  bool lastSendFailed = false;

  /// Questions already sent, so the button does not show again.
  final Set<String> sentQuestions = {};

  void startFor(String? newUserId) {
    if (messages.isNotEmpty && userId == newUserId) return;
    userId = newUserId;
    clear();
  }

  /// Gets new and changed topics from the database, at most once a minute.
  Future<void> refreshTopics() async {
    if (_isRefreshing) return;
    final last = _lastRefresh;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(minutes: 1)) {
      return;
    }
    _isRefreshing = true;
    if (!_savedCopyLoaded) {
      final saved = await _content.loadSaved();
      if (saved != null) engine.updateContent(saved);
      _savedCopyLoaded = true;
    }
    final fresh = await _content.refresh();
    if (fresh != null) {
      engine.updateContent(fresh);
      _lastRefresh = DateTime.now();
    }
    _isRefreshing = false;
  }

  void clear() {
    engine.reset();
    lastQuestion = '';
    lastTopicId = '';
    lastHadAnswer = false;
    lastSendFailed = false;
    sentQuestions.clear();
    messages = [
      _ChatBubble(
        'Hi! What are you working on? Ask me in your own words, '
        'like "customer paid only half" or "how do I return goods".',
        false,
        reply: HelpReply(text: '', suggestions: engine.starters),
      ),
    ];
  }
}

final _session = _HelpSession();

class HelpChatView extends ConsumerStatefulWidget {
  /// Title bar with "New chat" and "Close". Off on the full Help page.
  final bool showHeader;
  final VoidCallback? onClose;

  /// Called by the "Open ..." button in an answer.
  final void Function(String path) onOpenPath;

  /// Called while the title bar is dragged (floating window only).
  final void Function(Offset delta)? onDrag;

  const HelpChatView({
    super.key,
    required this.onOpenPath,
    this.showHeader = false,
    this.onClose,
    this.onDrag,
  });

  @override
  ConsumerState<HelpChatView> createState() => HelpChatViewState();
}

class HelpChatViewState extends ConsumerState<HelpChatView> {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _inputFocus = FocusNode();
  bool _isTyping = false;
  bool _isSending = false;

  List<_ChatBubble> get _messages => _session.messages;

  @override
  void initState() {
    super.initState();
    _session.startFor(Supabase.instance.client.auth.currentUser?.id);
    unawaited(_session.refreshTopics());
    _scrollToEnd();
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------- sending

  void _send() {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty || _isTyping || _isSending) return;
    _inputCtrl.clear();
    _inputFocus.requestFocus();
    // _showAnswer(text, _findAnswers(text)); // [kept from before]
    _answerTyped(text);
  }

  /// Answers a typed question. Without a real answer the question goes to
  /// the TradeFlow team, and the chat says so.
  Future<void> _answerTyped(String text) async {
    unawaited(_session.refreshTopics()); // for the next question
    final replies = _findAnswers(text);
    _session.lastQuestion = text;
    _session.lastTopicId = replies.last.topicId;
    _session.lastHadAnswer = replies.any((r) => r.direct);
    _session.lastSendFailed = false;
    await _showAnswer(text, replies);

    // Very short texts like "asdf" are not worth sending.
    if (!_session.lastHadAnswer && text.length >= 8) {
      await _sendToTeam();
    }
  }

  /// Saves the last typed question in the database for review.
  Future<void> _sendToTeam() async {
    final question = _session.lastQuestion;
    if (!mounted || _isSending || question.isEmpty) return;
    if (_session.sentQuestions.contains(question)) return;

    final messages = _messages;
    final businessId = ref.read(activeBusinessProvider).asData?.value?.id;
    setState(() => _isSending = true);
    final result = await const HelpQuestionRepository().send(
      question: question,
      chatHadAnswer: _session.lastHadAnswer,
      topicShown: _session.lastTopicId,
      businessId: businessId,
    );

    _session.lastSendFailed = result != HelpSendResult.saved;
    final String text;
    switch (result) {
      case HelpSendResult.saved:
        _session.sentQuestions.add(question);
        text = 'I\'ve sent your question "$question" to the TradeFlow team, '
            'so an answer can be added here.';
      case HelpSendResult.dailyLimit:
        text = 'You\'ve sent a lot of questions today. '
            'Please send this one again tomorrow.';
      case HelpSendResult.failed:
        text = 'I couldn\'t send your question to the TradeFlow team. '
            'Please check your connection and try again.';
    }
    // Keep the suggestion buttons of the answer above.
    final before = messages.isEmpty ? null : messages.last.reply;
    messages.add(_ChatBubble(text, false,
        reply: HelpReply(
            text: text, suggestions: before?.suggestions ?? const [])));
    if (!mounted) return;
    setState(() => _isSending = false);
    _scrollToEnd();
  }

  /// Show "send my question" after every answer to a typed question.
  bool get _canSendQuestion =>
      _session.lastQuestion.isNotEmpty &&
      (_session.lastTopicId.isNotEmpty || _session.lastSendFailed) &&
      !_session.sentQuestions.contains(_session.lastQuestion);

  /// A suggestion button was tapped.
  void _askTopic(HelpTopic topic) {
    if (_isTyping) return;
    _showAnswer(topic.title, [_session.engine.replyForTopic(topic)]);
  }

  List<HelpReply> _findAnswers(String text) {
    final replies = _session.engine.ask(text);
    if (replies.any((r) => r.found)) return replies;

    // The old FAQ list is no longer asked here. It matched too loosely:
    // "free po line item" got the answer for creating an invoice.
    // final match = FaqMatcher.findBestMatch(text, kFaqSeedData); // [kept from before]
    // if (match != null) return [HelpReply(text: match.answer)]; // [kept from before]

    // Shows in the debug console which questions still need a topic.
    if (kDebugMode) debugPrint('Help chat has no answer for: $text');
    return replies;
  }

  Future<void> _showAnswer(String question, List<HelpReply> replies) async {
    // Keep the list: "New chat" may replace it while we wait.
    final messages = _messages;
    setState(() {
      messages.add(_ChatBubble(question, true));
      _isTyping = true;
    });
    _scrollToEnd();

    for (final reply in replies) {
      // A short pause, a little longer for longer answers.
      final pause = (350 + reply.text.length * 3).clamp(400, 1100);
      await Future<void>.delayed(Duration(milliseconds: pause));
      messages.add(_ChatBubble(reply.text, false, reply: reply));
      if (!mounted) continue; // screen closed: just keep the answer
      setState(() {});
      _scrollToEnd();
    }
    if (!mounted) return;
    setState(() => _isTyping = false);
    _scrollToEnd();
  }

  void startNewChat() {
    if (_isTyping || _isSending) return;
    setState(_session.clear);
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(_scrollCtrl.position.maxScrollExtent,
            duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      }
    });
  }

  // ------------------------------------------------------ "Open" button

  /// Only tabs and routes that check the user's permission themselves.
  String? _pathFor(String key) {
    switch (key) {
      case 'dashboard':
        return AppRoutes.dashboard;
      case 'catalog':
        return AppRoutes.catalog;
      case 'inventory':
        return AppRoutes.inventory;
      case 'customers':
        return AppRoutes.customers;
      case 'vendors':
        return AppRoutes.vendors;
      case 'invoices':
        return AppRoutes.invoices;
      case 'reports':
        return AppRoutes.reports;
      case 'purchases':
        return AppRoutes.purchases;
      case 'admin':
        return AppRoutes.admin;
      case 'kot':
        return AppRoutes.kot;
      case 'purchaseOrders':
        return '/purchase-orders';
      case 'salesOrders':
        return '/sales-orders';
      case 'goodsReceipts':
        return '/goods-receipts';
      case 'gstReports':
        return '/reports/gst';
      case 'staffReport':
        return '/reports/staff-orders';
    }
    return null;
  }

  String _labelFor(String key) {
    const labels = {
      'kot': 'Tables & KOT',
      'purchaseOrders': 'Purchase Orders',
      'salesOrders': 'Sales Orders',
      'goodsReceipts': 'Goods Receipts',
      'gstReports': 'GST reports',
      'staffReport': 'Staff orders report',
    };
    return labels[key] ?? '${key[0].toUpperCase()}${key.substring(1)}';
  }

  // ------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    // The chat adapts to its own width, not to the width of the screen.
    return LayoutBuilder(builder: (context, box) {
      final maxBubble = (box.maxWidth * 0.82).clamp(0.0, 560.0);
      return Column(children: [
        if (widget.showHeader) _buildHeader(),
        Expanded(
            child: ListView.builder(
                controller: _scrollCtrl,
                padding: const EdgeInsets.all(16),
                itemCount: _messages.length + (_isTyping ? 1 : 0),
                itemBuilder: (_, i) {
                  if (i == _messages.length) return const _TypingBubble();
                  final isLast = i == _messages.length - 1;
                  return _buildMessage(_messages[i], isLast, maxBubble);
                })),
        SafeArea(
            top: false,
            child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Expanded(
                      child: TextField(
                          controller: _inputCtrl,
                          focusNode: _inputFocus,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: InputDecoration(
                              isDense: true,
                              hintText: 'Ask a question...',
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(24))),
                          onSubmitted: (_) => _send())),
                  const SizedBox(width: 8),
                  IconButton.filled(
                      icon: const Icon(Icons.send),
                      onPressed: _isTyping ? null : _send),
                ]))),
      ]);
    });
  }

  Widget _buildHeader() {
    final onDrag = widget.onDrag;
    return GestureDetector(
      onPanUpdate: onDrag == null ? null : (d) => onDrag(d.delta),
      child: Container(
        color: AppColors.primary,
        padding: const EdgeInsets.only(left: 16, right: 4),
        child: Row(children: [
          const Expanded(
              child: Text('Help',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600))),
          IconButton(
              tooltip: 'New chat',
              color: Colors.white,
              icon: const Icon(Icons.refresh, size: 20),
              onPressed: startNewChat),
          IconButton(
              tooltip: 'Close',
              color: Colors.white,
              icon: const Icon(Icons.close, size: 20),
              onPressed: widget.onClose),
        ]),
      ),
    );
  }

  Widget _buildMessage(_ChatBubble m, bool isLast, double maxWidth) {
    final suggestions = m.reply?.suggestions ?? const <HelpTopic>[];

    return Column(
        crossAxisAlignment:
            m.isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Container(
              margin: const EdgeInsets.symmetric(vertical: 4),
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              constraints: BoxConstraints(maxWidth: maxWidth),
              decoration: BoxDecoration(
                  color: m.isUser ? AppColors.primary : Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(14)),
              child: _buildContent(m)),
          // Suggestions only under the newest answer, to keep the chat calm.
          if (isLast && !_isTyping && suggestions.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 8),
                child: Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final topic in suggestions)
                    ActionChip(
                        label: Text(topic.title),
                        onPressed: () => _askTopic(topic)),
                ])),
          if (isLast && !m.isUser && !_isTyping && _canSendQuestion)
            TextButton.icon(
                style: TextButton.styleFrom(minimumSize: const Size(64, 40)),
                icon: const Icon(Icons.outgoing_mail, size: 16),
                label: Text(_session.lastSendFailed
                    ? 'Send my question again'
                    : 'Not what you asked? Send us your question'),
                onPressed: _isSending ? null : _sendToTeam),
        ]);
  }

  Widget _buildContent(_ChatBubble m) {
    final color = m.isUser ? Colors.white : Colors.black87;
    final style = TextStyle(color: color, height: 1.35);
    final reply = m.reply;
    if (reply == null) return Text(m.text, style: style);

    final path = _pathFor(reply.open);
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(m.text, style: style),
          for (var i = 0; i < reply.steps.length; i++)
            Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${i + 1}.  ', style: style),
                      Expanded(child: Text(reply.steps[i], style: style)),
                    ])),
          if (reply.tip.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(reply.tip, style: style)),
          if (path != null)
            TextButton.icon(
                style: TextButton.styleFrom(
                    padding: EdgeInsets.zero, minimumSize: const Size(64, 40)),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: Text('Open ${_labelFor(reply.open)}'),
                onPressed: () => widget.onOpenPath(path)),
        ]);
  }
}

/// Three moving dots while the answer is on its way.
class _TypingBubble extends StatefulWidget {
  const _TypingBubble();

  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _dots = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat();

  @override
  void dispose() {
    _dots.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
        alignment: Alignment.centerLeft,
        child: Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
                color: Colors.grey.shade200,
                borderRadius: BorderRadius.circular(14)),
            child: AnimatedBuilder(
                animation: _dots,
                builder: (_, __) {
                  final active = (_dots.value * 3).floor();
                  return Row(mainAxisSize: MainAxisSize.min, children: [
                    for (var i = 0; i < 3; i++)
                      Container(
                          width: 7,
                          height: 7,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: i == active
                                  ? Colors.grey.shade700
                                  : Colors.grey.shade400)),
                  ]);
                })));
  }
}
