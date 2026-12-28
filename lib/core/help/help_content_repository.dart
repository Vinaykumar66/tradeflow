import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'help_topic.dart';

/// Loads the help topics from Supabase and keeps a copy on the device.
///
/// Only rows that changed since the last time are downloaded. Without
/// internet the copy is used, and without a copy the topics in the app.
class HelpContentRepository {
  static const String _storageKey = 'help_content_v1';

  Map<String, dynamic> _topicRows = {};
  Map<String, dynamic> _wordRows = {};
  String _topicsUntil = '';
  String _wordsUntil = '';

  /// The copy on the device. Null when there is none.
  Future<HelpContent?> loadSaved() async {
    try {
      final storage = await SharedPreferences.getInstance();
      final text = storage.getString(_storageKey);
      if (text == null) return null;
      final saved = jsonDecode(text) as Map<String, dynamic>;
      _topicRows = saved['topics'] as Map<String, dynamic>;
      _wordRows = saved['words'] as Map<String, dynamic>;
      _topicsUntil = saved['topicsUntil'] as String;
      _wordsUntil = saved['wordsUntil'] as String;
      return _toContent();
    } catch (_) {
      return null; // damaged copy: everything is downloaded again
    }
  }

  /// Downloads what changed. Null when it did not work.
  Future<HelpContent?> refresh() async {
    try {
      final topics = await _changedRows('help_topics', _topicsUntil);
      final words = await _changedRows('help_words', _wordsUntil);
      for (final row in topics) {
        _topicRows[row['id'] as String] = row;
      }
      for (final row in words) {
        _wordRows[row['word'] as String] = row;
      }
      // Rows come oldest first, so the last one has the newest time.
      if (topics.isNotEmpty) _topicsUntil = topics.last['updated_at'] as String;
      if (words.isNotEmpty) _wordsUntil = words.last['updated_at'] as String;

      final content = _toContent();
      final storage = await SharedPreferences.getInstance();
      await storage.setString(
          _storageKey,
          jsonEncode({
            'topics': _topicRows,
            'words': _wordRows,
            'topicsUntil': _topicsUntil,
            'wordsUntil': _wordsUntil,
          }));
      return content;
    } catch (_) {
      return null; // no internet, or the migration has not been run yet
    }
  }

  Future<List<Map<String, dynamic>>> _changedRows(
      String table, String since) async {
    var query = Supabase.instance.client.from(table).select();
    if (since.isNotEmpty) query = query.gte('updated_at', since);
    final rows = await query.order('updated_at', ascending: true);
    return List<Map<String, dynamic>>.from(rows);
  }

  HelpContent _toContent() {
    final topics = <HelpTopic>[];
    final hiddenTopicIds = <String>{};
    for (final row in _topicRows.values) {
      if (row['is_active'] == true) {
        topics.add(HelpTopic.fromRow(row as Map<String, dynamic>));
      } else {
        hiddenTopicIds.add(row['id'] as String);
      }
    }
    final words = <String, String>{};
    final hiddenWords = <String>{};
    for (final row in _wordRows.values) {
      if (row['is_active'] == true) {
        words[row['word'] as String] = row['means'] as String;
      } else {
        hiddenWords.add(row['word'] as String);
      }
    }
    return HelpContent(
      topics: topics,
      hiddenTopicIds: hiddenTopicIds,
      words: words,
      hiddenWords: hiddenWords,
    );
  }
}
