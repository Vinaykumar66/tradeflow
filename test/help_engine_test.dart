import 'package:flutter_test/flutter_test.dart';
import 'package:tradeflow/core/help/help_engine.dart';

/// Run with: flutter test test/help_engine_test.dart
void main() {
  /// Question -> a piece of text that must be in the answer.
  const questions = {
    'how to make an item free in PO?': 'put it in a bundle',
    'how to create free po line item': 'put it in a bundle',
    'vendor gives one box extra free': 'purchase order',
    'hw do i crate an invioce': 'Invoices tab',
    'customer gave half the money now': 'part payments',
    'i deleted a bill by mistake': 'Deleted section',
    'printer is not working': 'usual causes',
    'who deleted my invoice': 'Change log',
    'can i use it without internet': 'connection',
    'how do i return damaged goods to vendor': 'Reverse the receipt',
    'gst on 1180 at 18% inclusive': '1000.00 plus 180.00',
    'gst on 2500 at 18%': '450.00',
    'are you human': 'not a person',
  };

  questions.forEach((question, expected) {
    test(question, () {
      final replies = HelpEngine().ask(question);
      expect(replies.first.found, isTrue);
      expect(replies.first.text, contains(expected));
    });
  });

  test('remembers what we talked about', () {
    final chat = HelpEngine();
    chat.ask('how do I create a purchase order');
    final reply = chat.ask('and how do I delete it?').first;
    expect(reply.text, contains('draft order is removed'));
  });

  test('says so when it does not know', () {
    expect(HelpEngine().ask('who won the cricket match').first.found, isFalse);
  });

  test('two questions get two answers', () {
    final replies =
        HelpEngine().ask('how do I add a customer? how do I add a vendor?');
    expect(replies.length, 2);
  });

  test('every topic is reachable and every link exists', () {
    final ids = allHelpTopics.map((t) => t.id).toSet();
    expect(ids.length, allHelpTopics.length);
    for (final topic in allHelpTopics) {
      for (final next in topic.next) {
        expect(ids, contains(next), reason: '${topic.id} -> $next');
      }
    }
  });
}
