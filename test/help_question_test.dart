import 'package:flutter_test/flutter_test.dart';
import 'package:tradeflow/core/help/help_engine.dart';

/// Which questions are sent to the TradeFlow team by themselves?
void main() {
  test('a question with an answer is not sent', () {
    final reply = HelpEngine().ask('how do I add a customer').first;
    expect(reply.direct, isTrue);
    expect(reply.topicId, 'customer_add');
  });

  test('a question without an answer is sent', () {
    final reply = HelpEngine().ask('who won the cricket match').first;
    expect(reply.direct, isFalse);
  });

  test('small talk has no "send your question" button', () {
    expect(HelpEngine().ask('thank you').first.topicId, isEmpty);
  });
}
