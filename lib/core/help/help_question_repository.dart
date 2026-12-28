import 'package:supabase_flutter/supabase_flutter.dart';

/// What happened to a question that was sent to the TradeFlow team.
enum HelpSendResult { saved, dailyLimit, failed }

/// Saves questions the help chat could not answer (table help_questions).
/// The app can only add questions, it can never read them.
class HelpQuestionRepository {
  const HelpQuestionRepository();

  Future<HelpSendResult> send({
    required String question,
    required bool chatHadAnswer,
    String topicShown = '',
    String? businessId,
  }) async {
    try {
      final result = await Supabase.instance.client.rpc(
        'ask_help_question',
        params: {
          'p_question': question,
          'p_reason': chatHadAnswer ? 'not_helpful' : 'no_answer',
          'p_topic_shown': topicShown,
          'p_business_id': businessId,
        },
      );
      return result == 'limit'
          ? HelpSendResult.dailyLimit
          : HelpSendResult.saved;
    } catch (_) {
      // No internet, or the migration has not been run yet.
      return HelpSendResult.failed;
    }
  }
}
