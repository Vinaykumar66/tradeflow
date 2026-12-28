import 'package:flutter_test/flutter_test.dart';
import 'package:tradeflow/core/help/help_engine.dart';
import 'package:tradeflow/core/help/help_topic.dart';

/// Topics from the database, without needing a database.
void main() {
  HelpTopic topic(String id, List<String> ask, String answer) =>
      HelpTopic.fromRow({
        'id': id,
        'title': ask.first,
        'about': ['product'],
        'ask': ask,
        'answer': answer,
        'is_workaround': false,
      });

  test('a new topic is used', () {
    final chat = HelpEngine()
      ..updateContent(HelpContent(topics: [
        topic('db_archive', ['archive a catalog item'], 'From the database'),
      ]));
    final reply = chat.ask('how to archive a catalog item').first;
    expect(reply.text, contains('From the database'));
  });

  test('a built-in topic can be changed and hidden', () {
    final changed = HelpEngine()
      ..updateContent(HelpContent(topics: [
        topic('customer_add', ['add customer'], 'New answer'),
      ]));
    expect(changed.ask('add customer').first.text, contains('New answer'));

    final hidden = HelpEngine()
      ..updateContent(const HelpContent(hiddenTopicIds: {'customer_add'}));
    expect(hidden.ask('add customer').first.topicId, isNot('customer_add'));
  });

  test('a new word is understood', () {
    final chat = HelpEngine()
      ..updateContent(const HelpContent(words: {'wholesaler': 'vendor'}));
    expect(chat.ask('how do I add a wholesaler').first.topicId, 'vendor_add');
  });
}
