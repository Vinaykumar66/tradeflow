import 'dart:math';

import 'help_topic.dart';
import 'help_topics_admin.dart';
import 'help_topics_catalog.dart';
import 'help_topics_general.dart';
import 'help_topics_purchases.dart';
import 'help_topics_reports.dart';
import 'help_topics_restaurant.dart';
import 'help_topics_sales.dart';
import 'help_words.dart';

/// The topics built into the app. The database can add to them, change them
/// and hide them (table help_topics).
const List<HelpTopic> allHelpTopics = [
  ...salesHelpTopics,
  ...purchaseHelpTopics,
  ...catalogHelpTopics,
  ...restaurantHelpTopics,
  ...reportHelpTopics,
  ...adminHelpTopics,
  ...generalHelpTopics,
];

/// Topics offered when the chat opens or does not understand a question.
const List<String> kHelpStarterIds = [
  'first_steps',
  'invoice_create',
  'po_free_item',
  'payment_part',
  'stock_adjust',
];

/// A topic with its score for the current question.
class _Match {
  final HelpTopic topic;
  final double score;
  const _Match(this.topic, this.score);
}

/// The brain of the help chat.
///
/// Works completely on the device: no internet call, no API, no cost.
/// 1. It turns the question into plain key words (synonyms, typos).
/// 2. It compares those words with every topic and takes the best one.
/// 3. It remembers the last topic, so "and how do I delete it?" works.
class HelpEngine {
  HelpEngine({Random? random}) : _random = random ?? Random() {
    _prepare();
  }

  final Random _random;

  // From this score on we are sure / we think we know what was asked.
  static const double _sureScore = 0.52;
  static const double _maybeScore = 0.34;

  // Words that say what somebody wants to do.
  static const List<String> _actions = [
    'delete', 'cancel', 'print', 'convert', 'restore', 'share', 'return',
  ];

  // Subjects a question can be about. "Discount" is not one of them,
  // so "what about discount?" still belongs to the topic before it.
  static const Set<String> _mainSubjects = {
    'invoice', 'draft', 'quotation', 'creditnote', 'so_doc', 'po', 'grn',
    'pbill', 'bundle', 'kot', 'table', 'customer', 'vendor', 'product',
    'stock', 'report', 'user', 'role', 'printer', 'dashboard', 'gstr1',
    'gstr3b', 'einvoice', 'eway', 'numberrange', 'business',
  };

  // Prepared once: words per topic, words per example question, word weights.
  final Map<String, Map<String, double>> _topicWords = {};
  final Map<String, List<Set<String>>> _topicQuestions = {};
  final Map<String, double> _wordWeight = {};
  final Set<String> _knownWords = {};
  final Set<String> _baseWords = {};

  // Built-in content together with the content of the database.
  List<HelpTopic> _topics = allHelpTopics;
  Map<String, String> _phrases = helpPhrases;
  Map<String, String> _synonyms = helpSynonyms;
  final Map<String, HelpTopic> _byId = {};
  final Map<String, HelpTerm> _terms = {};
  double _unknownWeight = 1;

  // What the conversation was about last.
  HelpTopic? _lastTopic;

  // ------------------------------------------------------------ public

  /// The topics shown as buttons under the first message.
  List<HelpTopic> get starters => _topicsById(kHelpStarterIds);

  /// Start again without remembering the last topic.
  void reset() {
    _lastTopic = null;
  }

  /// Takes over topics and words from the database.
  void updateContent(HelpContent content) {
    final fromDatabase = {for (final t in content.topics) t.id: t};
    final builtInIds = allHelpTopics.map((t) => t.id).toSet();

    // New topics come first, the newest at the top: with equal scores the
    // first one wins.
    final newTopics =
        content.topics.where((t) => !builtInIds.contains(t.id)).toList();
    _topics = [
      ...newTopics.reversed,
      ...allHelpTopics
          .where((t) => !content.hiddenTopicIds.contains(t.id))
          .map((t) => fromDatabase[t.id] ?? t),
    ];

    // 'cash memo' is a phrase, 'wholesaler' a single word.
    final newPhrases = <String, String>{};
    final newSynonyms = <String, String>{};
    content.words.forEach((text, means) {
      final word = _plain(text);
      if (word.contains(' ') || helpPhrases.containsKey(word)) {
        newPhrases[word] = means;
      } else {
        newSynonyms[word] = means;
      }
    });
    final hidden = content.hiddenWords.map(_plain).toSet();
    _phrases = {...newPhrases, ...helpPhrases, ...newPhrases}
      ..removeWhere((word, _) => hidden.contains(word));
    _synonyms = {...helpSynonyms, ...newSynonyms}
      ..removeWhere((word, _) => hidden.contains(word));

    _prepare();
  }

  /// The answer for one topic (used by the suggestion buttons).
  HelpReply replyForTopic(HelpTopic button) {
    final topic = _byId[button.id] ?? button; // the newest version
    _lastTopic = topic;
    return _topicReply(topic, '');
  }

  /// Answers a question. One message can hold up to three questions.
  List<HelpReply> ask(String message) {
    final talk = _smallTalk(message);
    if (talk != null) return [talk];

    final sum = _gstCalculation(message);
    if (sum != null) return [sum];

    final replies = <HelpReply>[];
    final usedTopics = <String>{};
    for (final question in _splitQuestions(message)) {
      final reply = _answer(question);
      // Two questions about the same topic need only one answer.
      final key = reply.text;
      if (usedTopics.contains(key)) continue;
      usedTopics.add(key);
      replies.add(reply);
      if (replies.length == 3) break;
    }
    // One part understood, another part not: show only what we know.
    final good = replies.where((r) => r.found).toList();
    if (good.isNotEmpty) return good;
    return replies.take(1).toList();
  }

  // ----------------------------------------------------------- answers

  HelpReply _answer(String question) {
    final raw = _plain(question);
    var words = _keyWords(question);
    final last = _lastTopic;

    // Short follow-ups: "yes", "why?", "tell me more".
    if (last != null && _isMoreRequest(raw)) {
      return _moreAbout(last);
    }

    // "How do I delete it?" -> add what we were talking about.
    if (last != null && _pointsBack(raw, words)) {
      words = {...words, ...last.about.take(1)};
    }

    if (words.isEmpty) return _notUnderstood();

    // "What is a KOT?" or just "kot" -> explain the word.
    final terms = words.where(_terms.containsKey).toList();
    if (terms.length == 1 && words.length == 1) {
      final asksHow = raw.startsWith('how ') || raw.contains(' how ');
      if (!asksHow) return _explainTerm(_terms[terms.first]!);
    }

    final matches = _findTopics(words);
    final best = matches.first;

    if (best.score >= _sureScore) {
      if (last != null && last.id == best.topic.id) {
        return _sameTopicAgain(best.topic, matches);
      }
      _lastTopic = best.topic;
      return _topicReply(best.topic, _opener(raw, best.topic));
    }

    if (best.score >= _maybeScore) {
      _lastTopic = best.topic;
      final others = matches
          .skip(1)
          .take(3)
          .where((m) => m.score > 0.2)
          .map((m) => m.topic)
          .toList();
      return _topicReply(
        best.topic,
        _pick(const [
          'If I understand you right, this is what you need.',
          'I think you mean this.',
          'This is the closest I have to your question.',
        ]),
        others: others,
      );
    }

    // We know the subject but not the exact wish: be honest and offer
    // the nearest things that do exist.
    if (terms.isNotEmpty) {
      final term = _terms[terms.first]!;
      final near = matches
          .map((m) => m.topic)
          .where((t) => t.about.contains(term.key))
          .take(4)
          .toList();
      return HelpReply(
        text: 'I don\'t know a direct way to do exactly that. '
            '${term.name} ${term.meaning} '
            'One of these may get you there:',
        suggestions: near.isEmpty ? starters : near,
        direct: false,
        topicId: term.key,
      );
    }
    return _notUnderstood();
  }

  HelpReply _topicReply(HelpTopic topic, String opener,
      {List<HelpTopic> others = const []}) {
    final suggestions = <HelpTopic>[
      ...others,
      ..._topicsById(topic.next).where((t) => !others.contains(t)),
    ];
    return HelpReply(
      text: opener.isEmpty ? topic.answer : '$opener ${topic.answer}',
      steps: topic.steps,
      tip: topic.tip,
      open: topic.open,
      suggestions: suggestions.take(3).toList(),
      topicId: topic.id,
    );
  }

  HelpReply _sameTopicAgain(HelpTopic topic, List<_Match> matches) {
    final others = matches.skip(1).take(3).map((m) => m.topic).toList();
    return HelpReply(
      text: 'That\'s covered by what I wrote above. If it isn\'t what you '
          'meant, tell me what you see on the screen, or try one of these.',
      open: topic.open,
      suggestions: others,
      topicId: topic.id,
    );
  }

  HelpReply _moreAbout(HelpTopic topic) {
    final next = _topicsById(topic.next);
    if (next.isEmpty) {
      return HelpReply(
        text: 'That\'s all I have on this. What else would you like to know?',
        suggestions: starters,
      );
    }
    _lastTopic = next.first;
    return _topicReply(next.first, 'The next thing worth knowing:');
  }

  HelpReply _explainTerm(HelpTerm term) {
    final related = _topics
        .where((t) => t.about.contains(term.key))
        .take(4)
        .toList();
    if (related.isNotEmpty) _lastTopic = related.first;
    return HelpReply(
      text: '${term.name} ${term.meaning} What would you like to do?',
      suggestions: related,
      topicId: term.key,
    );
  }

  HelpReply _notUnderstood() {
    return HelpReply(
      text: _pick(const [
        'I\'m not sure what you mean. Which screen are you on, and what '
            'would you like to do there?',
        'I didn\'t get that one. Could you say it in other words, for '
            'example "how do I return an item"?',
        'I don\'t have an answer for that. I know TradeFlow well, so ask me '
            'about billing, stock, purchases, GST, printing or your team.',
      ]),
      suggestions: starters.take(3).toList(),
      found: false,
      direct: false,
    );
  }

  /// A short, natural first sentence that fits the question.
  String _opener(String raw, HelpTopic topic) {
    if (topic.limited) return '';
    final hasTrouble = raw.contains('not working') ||
        raw.contains('problem') ||
        raw.contains('error') ||
        raw.contains('stuck');
    if (hasTrouble) return 'Sorry about that.';
    if (topic.steps.isEmpty || topic.answer.startsWith('It depends')) {
      return '';
    }
    final yesNo = raw.startsWith('can i ') ||
        raw.startsWith('can we ') ||
        raw.startsWith('is it possible') ||
        raw.startsWith('is there');
    if (yesNo && !topic.answer.startsWith('Yes')) return 'Yes, you can.';
    if (raw.startsWith('how')) {
      return _pick(const ['Sure.', 'Happy to help.', '', '']);
    }
    return '';
  }

  // ------------------------------------------------ follow-up questions

  bool _isMoreRequest(String raw) {
    const more = {
      'yes', 'yes please', 'more', 'tell me more', 'next', 'what next',
      'what else', 'anything else', 'go on', 'continue', 'and then',
      'then what', 'what now', 'sure', 'ok next',
    };
    return more.contains(raw);
  }

  bool _pointsBack(String raw, Set<String> words) {
    // The question already names its own subject.
    if (words.isEmpty || words.any(_mainSubjects.contains)) return false;
    final padded = ' $raw ';
    const pointers = [' it ', ' that ', ' this ', ' them ', ' one ', ' those '];
    if (pointers.any(padded.contains)) return true;
    if (raw.startsWith('and ') || raw.startsWith('what about')) return true;
    // One word like "delete". But "gst" alone is a new subject.
    return words.length == 1 && !words.any(_terms.containsKey);
  }

  List<String> _splitQuestions(String message) {
    final parts = message
        .replaceAll('\n', '?')
        .replaceAll(RegExp(r'\band (?=how |what |where |can |why )',
            caseSensitive: false), '?and ')
        .replaceAll(RegExp(r'\balso\b', caseSensitive: false), '?')
        .split('?')
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    return parts.isEmpty ? [message] : parts;
  }

  // --------------------------------------------------------- small talk

  HelpReply? _smallTalk(String message) {
    final raw = _plain(message);
    if (raw.isEmpty) return _notUnderstood();

    bool isOneOf(List<String> list) => list.contains(raw);
    bool has(List<String> list) => list.any((p) => ' $raw '.contains(' $p '));

    if (isOneOf(const [
      'hi', 'hello', 'hey', 'hii', 'hi there', 'hello there', 'namaste',
      'good morning', 'good afternoon', 'good evening', 'vanakkam',
    ])) {
      return HelpReply(
        text: _pick(const [
          'Hi! What are you working on?',
          'Hello! What can I help you with?',
          'Hey, good to see you. What do you need?',
        ]),
        suggestions: starters.take(3).toList(),
      );
    }
    if (has(const ['thanks', 'thank you', 'thank u', 'thx']) &&
        raw.split(' ').length <= 6) {
      return HelpReply(
        text: _pick(const [
          'You\'re welcome!',
          'Glad that helped.',
          'Any time. Just ask if something else comes up.',
        ]),
      );
    }
    if (isOneOf(const [
      'ok', 'okay', 'great', 'nice', 'super', 'cool', 'got it', 'perfect',
      'good', 'understood', 'it worked', 'that worked', 'works now', 'done',
    ])) {
      return HelpReply(
        text: _pick(const [
          'Good to hear. I\'m here if you need anything else.',
          'Great. Anything else?',
        ]),
      );
    }
    if (isOneOf(const ['bye', 'goodbye', 'good night', 'see you'])) {
      return const HelpReply(text: 'Bye, and good business!');
    }
    if (isOneOf(const ['how are you', 'how r u', 'how are you doing'])) {
      return const HelpReply(
          text: 'All good here, thanks! What can I do for you?');
    }
    // Always tell the truth about what this chat is.
    if (has(const [
      'who are you', 'what are you', 'are you human', 'are you a human',
      'are you real', 'are you a bot', 'are you a robot', 'are you ai',
      'are you an ai', 'is this a bot', 'is this ai', 'am i talking to',
      'chatgpt', 'your name',
    ])) {
      return HelpReply(
        text: 'I\'m the TradeFlow assistant, a program built into the app and '
            'not a person. I know how TradeFlow works, so ask me anything '
            'about billing, stock, purchases, GST or settings.',
        suggestions: starters.take(3).toList(),
      );
    }
    if (isOneOf(const [
      'help', 'help me', 'what can you do', 'i need help', 'menu',
      'what can i ask', 'what can you help with', 'need help',
    ])) {
      return HelpReply(
        text: 'Ask me how to do something, why something looks the way it '
            'does, or what a word means. I can also work out GST, for '
            'example "GST on 2500 at 18%".',
        suggestions: starters,
      );
    }
    if (has(const [
      'not helpful', 'useless', 'you are wrong', 'thats wrong',
      'that is wrong', 'wrong answer', 'not what i asked', 'not what i meant',
      'didnt help', 'did not help', 'you dont understand', 'stupid',
    ])) {
      final last = _lastTopic;
      return HelpReply(
        text: 'Sorry, I got that wrong. Tell me which screen you\'re on and '
            'what you expected to happen, and I\'ll try again.',
        suggestions: last == null
            ? starters.take(3).toList()
            : _topicsById(last.next),
      );
    }
    return null;
  }

  // ---------------------------------------------------- GST calculation

  /// "GST on 1180 at 18% inclusive". Uses whole paise only (R-01).
  HelpReply? _gstCalculation(String message) {
    final text = message.toLowerCase().replaceAll(',', '');
    if (!text.contains('gst') && !text.contains('tax')) return null;

    final rateMatch =
        RegExp(r'(\d{1,2}(?:\.\d{1,2})?)\s*(?:%|percent|per cent)')
            .firstMatch(text);
    if (rateMatch == null) return null;

    final withoutRate = text.replaceFirst(rateMatch.group(0)!, ' ');
    final amountMatch =
        RegExp(r'(?:^|[\s₹$.:]|rs)(\d{1,10}(?:\.\d{1,2})?)(?=$|[\s?!./])')
            .firstMatch(withoutRate);
    if (amountMatch == null) return null;

    // "5% and 18% on 2 items" is a question, not a sum.
    if (withoutRate.contains('%')) return null;
    if (RegExp(r'\d\s*(items?|products?|pieces|pcs|kg|days|months|people)\b')
        .hasMatch(withoutRate)) {
      return null;
    }

    final amount = _toHundredths(amountMatch.group(1)!); // paise
    final rate = _toHundredths(rateMatch.group(1)!); // 18% = 1800
    if (amount == 0 || rate == 0) return null;

    final inclusive = text.contains('incl') || text.contains('already');
    final int base;
    final int tax;
    if (inclusive) {
      base = (amount * 10000 + (10000 + rate) ~/ 2) ~/ (10000 + rate);
      tax = amount - base;
    } else {
      base = amount;
      tax = (amount * rate + 5000) ~/ 10000;
    }
    // An odd paisa goes to SGST, the same as on the invoice.
    final cgst = tax ~/ 2;
    final sgst = tax - cgst;

    return HelpReply(
      text: inclusive
          ? '${_money(amount)} including ${rateMatch.group(1)}% GST is '
              '${_money(base)} plus ${_money(tax)} tax.'
          : '${rateMatch.group(1)}% GST on ${_money(amount)} is '
              '${_money(tax)}, so the total is ${_money(base + tax)}.',
      tip: 'In the same state that is CGST ${_money(cgst)} and '
          'SGST ${_money(sgst)}. For another state it is '
          'IGST ${_money(tax)}.',
      suggestions: _topicsById(const ['tax_inclusive', 'gst_split']),
    );
  }

  /// '99.5' -> 9950, without using doubles.
  int _toHundredths(String number) {
    final parts = number.split('.');
    final whole = int.parse(parts[0]);
    if (parts.length == 1) return whole * 100;
    return whole * 100 + int.parse(parts[1].padRight(2, '0'));
  }

  String _money(int hundredths) {
    final rest = (hundredths % 100).toString().padLeft(2, '0');
    return '${hundredths ~/ 100}.$rest';
  }

  // ----------------------------------------------------- finding topics

  List<_Match> _findTopics(Set<String> words) {
    final subjects = words.where(_terms.containsKey).toSet();

    // Words the chat has never seen ("shampoo") count little when we know
    // the subject, but fully when we don't ("who won the cricket match").
    final unknown = words.where((w) => !_wordWeight.containsKey(w)).length;
    final mostlyUnknown = unknown * 2 >= words.length;
    final unknownWeight =
        subjects.isNotEmpty ? _unknownWeight * 0.3 : _unknownWeight;
    double weightOf(String word) => _wordWeight[word] ?? unknownWeight;

    var total = 0.0;
    for (final word in words) {
      total += weightOf(word);
    }

    final matches = <_Match>[];
    for (final topic in _topics) {
      // How much of the question does this topic cover?
      final topicWords = _topicWords[topic.id]!;
      var covered = 0.0;
      for (final word in words) {
        covered += weightOf(word) * (topicWords[word] ?? 0);
      }

      // How close is the question to one of the example questions?
      var closest = 0.0;
      for (final example in _topicQuestions[topic.id]!) {
        var common = 0.0;
        var exampleTotal = 0.0;
        for (final word in example) {
          exampleTotal += weightOf(word);
          if (words.contains(word)) common += weightOf(word);
        }
        final closeness = 2 * common / (total + exampleTotal);
        if (closeness > closest) closest = closeness;
      }

      var score = 0.55 * covered / total + 0.45 * closest;

      // Asked about vendors but the topic is about something else:
      // the more subjects are missing, the lower the score.
      if (subjects.isNotEmpty) {
        final hits =
            subjects.where((s) => (topicWords[s] ?? 0) >= 0.9).length;
        score *= 0.75 + 0.25 * hits / subjects.length;
      } else if (mostlyUnknown) {
        score *= 0.6;
      }
      // "Delete" was asked, but the topic says nothing about deleting.
      for (final action in _actions) {
        if (words.contains(action) && (topicWords[action] ?? 0) < 0.9) {
          score *= 0.85;
        }
      }
      matches.add(_Match(topic, score));
    }
    // Best first. With equal scores the topic listed first wins.
    final order = {for (final (i, t) in _topics.indexed) t.id: i};
    matches.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      return order[a.topic.id]!.compareTo(order[b.topic.id]!);
    });
    return matches;
  }

  void _prepare() {
    _topicWords.clear();
    _topicQuestions.clear();
    _wordWeight.clear();
    _knownWords.clear();
    _byId.clear();
    _baseWords
      ..clear()
      ..addAll(_synonyms.values);

    for (final term in helpTerms) {
      _terms[term.key] = term;
      _knownWords.add(term.key);
    }

    // First collect the words exactly as written, so that spelling
    // correction knows them before any topic is read.
    for (final topic in _topics) {
      _byId[topic.id] = topic;
      for (final line in [topic.title, ...topic.ask]) {
        _knownWords.addAll(_keyWords(line, fixTypos: false));
      }
    }

    final topicsWithWord = <String, int>{};
    for (final topic in _topics) {
      final words = <String, double>{};

      // Words that appear only in the answer count a little.
      for (final line in [topic.answer, topic.tip, ...topic.steps]) {
        for (final word in _keyWords(line, fixTypos: false)) {
          words[word] = 0.35;
        }
      }
      final questions = <Set<String>>[];
      for (final line in [topic.title, ...topic.ask]) {
        final lineWords = _keyWords(line, fixTypos: false);
        if (lineWords.isEmpty) continue;
        questions.add(lineWords);
        for (final word in lineWords) {
          words[word] = 0.9;
        }
      }
      for (final word in topic.about) {
        words[word] = 1.0;
      }

      _topicWords[topic.id] = words;
      _topicQuestions[topic.id] = questions;
      for (final word in words.keys) {
        topicsWithWord[word] = (topicsWithWord[word] ?? 0) + 1;
      }
    }

    // Rare words ("tip") say more than common ones ("invoice").
    final count = _topics.length;
    topicsWithWord.forEach((word, n) {
      _wordWeight[word] = log(1 + count / n);
    });
    _unknownWeight = log(1 + count / 2);
  }

  // ------------------------------------------------------ reading words

  /// Lower case, no punctuation, single spaces.
  String _plain(String text) {
    return text
        .toLowerCase()
        .replaceAll(RegExp(r"['’`]"), '')
        .replaceAll(RegExp(r'[^a-z0-9%]+'), ' ')
        .trim();
  }

  /// 'How do I remove a supplier?' -> {delete, vendor}
  Set<String> _keyWords(String text, {bool fixTypos = true}) {
    var line = _readSalesOrder(' ${_plain(text)} ');
    _phrases.forEach((phrase, word) {
      line = line.replaceAll(' $phrase ', ' $word ');
    });

    final result = <String>{};
    for (final word in line.trim().split(' ')) {
      if (word.isEmpty || helpStopWords.contains(word)) continue;
      if (int.tryParse(word) != null) continue; // plain numbers
      result.add(_sameWord(word, fixTypos));
    }
    result.removeWhere(helpStopWords.contains);
    return result;
  }

  /// 'SO' means sales order in "create a SO", but not in "so how do I".
  String _readSalesOrder(String line) {
    return line.replaceAllMapped(
      RegExp(r' (a|an|the|my|this|from|new|create|make|delete|cancel|convert'
          r'|edit|invoice|open|against|in|for) so '),
      (m) => ' ${m.group(1)} so_doc ',
    );
  }

  /// Brings a word to its basic form: synonym, singular, spelling.
  String _sameWord(String word, bool fixTypos) {
    final direct = _synonyms[word];
    if (direct != null) return direct;
    if (_terms.containsKey(word) || _baseWords.contains(word)) return word;

    final stem = _stem(word);
    final viaStem = _synonyms[stem];
    if (viaStem != null) return viaStem;
    if (!fixTypos || _knownWords.contains(stem)) return stem;
    if (_knownWords.contains(word)) return word;

    final fixed = _closestWord(word);
    if (fixed == null) return stem;
    return _synonyms[fixed] ?? fixed;
  }

  /// 'received' and 'receive' both become 'receiv'.
  String _stem(String word) {
    if (word.contains('_') || word.contains(RegExp(r'[0-9]'))) return word;
    final short = _withoutEnding(word);
    if (short.length > 4 && short.endsWith('e')) {
      return short.substring(0, short.length - 1);
    }
    return short;
  }

  String _withoutEnding(String word) {
    if (word.length > 4 && word.endsWith('ies')) {
      return '${word.substring(0, word.length - 3)}y';
    }
    if (word.length > 5 && word.endsWith('ing')) {
      return word.substring(0, word.length - 3);
    }
    if (word.length > 4 && word.endsWith('ed')) {
      return word.substring(0, word.length - 2);
    }
    if (word.length > 3 &&
        word.endsWith('s') &&
        !word.endsWith('ss') &&
        !word.endsWith('us') &&
        !word.endsWith('is')) {
      return word.substring(0, word.length - 1);
    }
    return word;
  }

  /// Finds the word somebody meant to type: 'invioce' -> 'invoice'.
  String? _closestWord(String word) {
    if (word.length < 4 || word.contains(RegExp(r'[0-9]'))) return null;
    final allowed = word.length >= 7 ? 2 : 1;
    String? best;
    var bestDistance = allowed + 1;
    for (final known in [
      ..._knownWords,
      ..._synonyms.keys,
      ...helpStopWords,
    ]) {
      if (known.length < 4 || known[0] != word[0]) continue;
      if ((known.length - word.length).abs() > allowed) continue;
      // Four letters: only accept a missing letter ('stok' -> 'stock').
      if (word.length == 4 && known.length <= 4) continue;
      final distance = _typoDistance(word, known);
      if (distance < bestDistance) {
        bestDistance = distance;
        best = known;
      }
    }
    return best;
  }

  /// Number of typing mistakes between two words (a swap counts as one).
  int _typoDistance(String a, String b) {
    final table = List.generate(
        a.length + 1, (_) => List<int>.filled(b.length + 1, 0));
    for (var i = 0; i <= a.length; i++) {
      table[i][0] = i;
    }
    for (var j = 0; j <= b.length; j++) {
      table[0][j] = j;
    }
    for (var i = 1; i <= a.length; i++) {
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        var value = min(table[i - 1][j] + 1, table[i][j - 1] + 1);
        value = min(value, table[i - 1][j - 1] + cost);
        final swapped = i > 1 &&
            j > 1 &&
            a[i - 1] == b[j - 2] &&
            a[i - 2] == b[j - 1];
        if (swapped) value = min(value, table[i - 2][j - 2] + 1);
        table[i][j] = value;
      }
    }
    return table[a.length][b.length];
  }

  // ----------------------------------------------------------- helpers

  List<HelpTopic> _topicsById(List<String> ids) =>
      ids.map((id) => _byId[id]).whereType<HelpTopic>().toList();

  String _pick(List<String> options) =>
      options[_random.nextInt(options.length)];
}
