// Writes the topics of your Dart files, with your own changes, into an SQL
// file. Run it once, then run the SQL file in the Supabase SQL editor:
//   ./.fvm/flutter_sdk/bin/dart run tool/export_help_topics.dart
//
// Topics that are already in the database are left as they are.
import 'dart:io';

import 'package:tradeflow/core/help/help_topic.dart';
import 'package:tradeflow/core/help/help_topics_admin.dart';
import 'package:tradeflow/core/help/help_topics_catalog.dart';
import 'package:tradeflow/core/help/help_topics_general.dart';
import 'package:tradeflow/core/help/help_topics_purchases.dart';
import 'package:tradeflow/core/help/help_topics_reports.dart';
import 'package:tradeflow/core/help/help_topics_restaurant.dart';
import 'package:tradeflow/core/help/help_topics_sales.dart';

const _outputFile = 'supabase/migrations/20261228_help_topics_data.sql';

void main() {
  const areas = <String, List<HelpTopic>>{
    'sales': salesHelpTopics,
    'purchases': purchaseHelpTopics,
    'catalog': catalogHelpTopics,
    'restaurant': restaurantHelpTopics,
    'reports': reportHelpTopics,
    'admin': adminHelpTopics,
    'general': generalHelpTopics,
  };

  final rows = <String>[];
  areas.forEach((area, topics) {
    for (final topic in topics) {
      rows.add('  (${[
        _text(topic.id),
        _text(area),
        _text(topic.title),
        _list(topic.about),
        _list(topic.ask),
        _text(topic.answer),
        _list(topic.steps),
        _text(topic.tip),
        _text(topic.open),
        _list(topic.next),
        '${topic.limited}',
      ].join(', ')})');
    }
  });

  final sql = '-- Written by tool/export_help_topics.dart. Do not edit.\n'
      'insert into public.help_topics\n'
      '  (id, area, title, about, ask, answer, steps, tip, open_tab,\n'
      '   next_ids, is_workaround)\n'
      'values\n${rows.join(',\n')}\n'
      'on conflict (id) do nothing;\n\n'
      '-- CHECK: must show ${rows.length} or more\n'
      'select count(*) as topics from public.help_topics;\n';

  File(_outputFile).writeAsStringSync(sql);
  stdout.writeln('${rows.length} topics written to $_outputFile');
}

String _text(String value) => "'${value.replaceAll("'", "''")}'";

String _list(List<String> values) =>
    'array[${values.map(_text).join(', ')}]::text[]';
