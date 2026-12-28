/// One thing the help chat can explain.
class HelpTopic {
  final String id;

  /// Shown on the suggestion buttons.
  final String title;

  /// What the topic is about, e.g. ['po', 'free'].
  final List<String> about;

  /// The ways people ask for it. More lines = better understanding.
  final List<String> ask;

  final String answer;
  final List<String> steps;
  final String tip;

  /// Which tab the "Open" button goes to. Empty = no button.
  final String open;

  /// Ids of topics that make sense to ask next.
  final List<String> next;

  /// true = the app can't do it directly, the answer explains a way around.
  final bool limited;

  const HelpTopic({
    required this.id,
    required this.title,
    required this.about,
    required this.ask,
    required this.answer,
    this.steps = const [],
    this.tip = '',
    this.open = '',
    this.next = const [],
    this.limited = false,
  });
}

/// A word of the app with its meaning.
class HelpTerm {
  final String key;
  final String name;
  final String meaning;
  const HelpTerm(this.key, this.name, this.meaning);
}

/// What the chat shows as an answer.
class HelpReply {
  final String text;
  final List<String> steps;
  final String tip;
  final String open;
  final List<HelpTopic> suggestions;

  /// false = the chat did not understand the question.
  final bool found;

  /// false = no real answer, only suggestions. The question is then sent
  /// to the TradeFlow team.
  final bool direct;

  /// The topic or word this answer came from. Empty for small talk.
  final String topicId;

  const HelpReply({
    required this.text,
    this.steps = const [],
    this.tip = '',
    this.open = '',
    this.suggestions = const [],
    this.found = true,
    this.direct = true,
    this.topicId = '',
  });
}
