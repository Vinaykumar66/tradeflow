import 'package:tradeflow/core/interfaces/i_invoice_printer.dart';
import 'package:tradeflow/core/supabase/supabase_client.dart';
import 'package:tradeflow/shared/models/invoice.dart';
import 'template_config.dart';
import 'package:uuid/uuid.dart';

class TemplateRow {
  // one saved design, as the editor needs it
  final String id, name;
  final Map<String, dynamic> config;
  const TemplateRow(this.id, this.name, this.config);
}

// One saved design in the "My saved designs" list
class DesignInfo {
  final String id, name;
  final bool isDefault; // the one used for printing
  const DesignInfo(this.id, this.name, this.isDefault);
}

class TemplateRepository {
  // ── Named designs (several per layout; one is the default = in use) ──
  Future<List<DesignInfo>> listDesigns(String bizId, String layout) async {
    // [kept from before] .select('id, name, is_default, created_at')
    // [kept from before] .filter('document_type', 'is', null)
    // All designs of this layout for the business (any document type),
    // so a design saved for one document type is listed too
    final rows = await supabase
        .from('invoice_templates')
        .select('id, name, is_default, created_at, document_type')
        .eq('business_id', bizId)
        .eq('layout_key', layout)
        .order('created_at');
    return [
      for (final r in rows)
        DesignInfo('${r['id']}', '${r['name'] ?? 'Design'}',
            r['is_default'] == true)
    ];
  }

  Future<TemplateRow?> loadRow(String id) async {
    final r = await supabase
        .from('invoice_templates')
        .select()
        .eq('id', id)
        .maybeSingle();
    if (r == null) return null;
    return TemplateRow('${r['id']}', '${r['name']}',
        Map<String, dynamic>.from(r['config'] as Map));
  }

  // Makes one design the one used for printing (others of this layout off)
  Future<void> makeDefault(String bizId, String layout, String id) async {
    await supabase
        .from('invoice_templates')
        .update({'is_default': false})
        .eq('business_id', bizId)
        .eq('layout_key', layout)
        .filter('document_type', 'is', null);
    await supabase
        .from('invoice_templates')
        .update({'is_default': true}).eq('id', id);
  }

  // Saves the current design under a NEW name and makes it the one in use
  Future<String> saveAsNew(String bizId, String layout, String name,
      Map<String, dynamic> config) async {
    final id = const Uuid().v4();
    await supabase
        .from('invoice_templates')
        .update({'is_default': false})
        .eq('business_id', bizId)
        .eq('layout_key', layout)
        .filter('document_type', 'is', null);
    await supabase.from('invoice_templates').insert({
      'id': id,
      'business_id': bizId,
      'name': name.trim(),
      'layout_key': layout,
      'is_default': true,
      'config': config
    });
    return id;
  }

  Future<void> renameDesign(String id, String name) => supabase
      .from('invoice_templates')
      .update({'name': name.trim()}).eq('id', id);

  Future<void> deleteDesign(String id) =>
      supabase.from('invoice_templates').delete().eq('id', id);

  // Printing uses the snapshot saved when the invoice was issued. Old invoices keep their look.
  Future<TemplateConfig> resolve(InvoicePrintJob job, String layout) async {
    final snap = job.invoice.templateSnapshot?[layout];
    if (snap is Map)
      return TemplateConfig(layout, Map<String, dynamic>.from(snap));
    return _live(job.business.id, job.invoice.documentType, layout);
  }

// commented on 25.11.2026
  // Future<TemplateConfig> _live(
  //     String bizId, String docType, String layout) async {
  //   final rows = await supabase
  //       .from('invoice_templates')
  //       .select()
  //       .eq('business_id', bizId)
  //       .eq('layout_key', layout)
  //       .eq('is_default', true);
  //   Map<String, dynamic>? pick;
  //   for (final r in rows) {
  //     if (r['document_type'] == docType) pick = r;
  //   }
  //   if (pick == null) {
  //     for (final r in rows) {
  //       if (r['document_type'] == null) pick = r;
  //     }
  //   }
  //   return TemplateConfig(
  //       layout,
  //       pick == null
  //           ? const {}
  //           : Map<String, dynamic>.from(pick['config'] as Map));
  // }

// commented on 25.11.2026

  Future<TemplateConfig> _live(
      String bizId, String docType, String layout) async {
    final rows = await supabase
        .from('invoice_templates')
        .select()
        .eq('business_id', bizId)
        .eq('layout_key', layout)
        .eq('is_default', true);
    Map<String, dynamic>? pick;
    for (final r in rows) {
      if (r['document_type'] == docType) pick = r;
    }
    if (pick == null) {
      for (final r in rows) {
        if (r['document_type'] == null) pick = r;
      }
    }
    final overrides = pick == null
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(pick['config'] as Map);

    // The messages live in businesses.print_prefs, shared by every layout
    final biz = await supabase
        .from('businesses')
        .select('print_prefs')
        .eq('id', bizId)
        .single();
    final prefs =
        Map<String, dynamic>.from((biz['print_prefs'] as Map?) ?? const {});
    overrides['text_blocks'] = prefs['text_blocks'] ?? const [];
    // Printer settings switch, shared by every layout (saved in the snapshot)
    overrides['hide_bundle_items'] = prefs['hide_bundle_items'] == true;
    return TemplateConfig(layout, overrides);
  }

  Future<Map<String, dynamic>> snapshot(String bizId, String docType) async =>
      {for (final l in kLayouts) l: (await _live(bizId, docType, l)).toJson()};

  Future<void> applyPreset(String bizId, String presetKey,
      {String? name}) async {
    final cfg = kPresets[presetKey]!;
    final layout = cfg['layout'] as String;
    await supabase
        .from('invoice_templates')
        .update({'is_default': false})
        .eq('business_id', bizId)
        .eq('layout_key', layout)
        .filter('document_type', 'is', null);
    await supabase.from('invoice_templates').insert({
      'business_id': bizId,
      'name': name ?? presetKey,
      'layout_key': layout,
      'is_default': true,
      'config': cfg
    });
  }

  // Extra fields the invoice screen should ask for, from the business's templates
  Future<List<String>> captureKeys(String bizId) async {
    final keys = <String>{};
    for (final l in kLayouts) {
      final c = await _live(bizId, kDocTypeInvoice, l);
      keys.addAll(c.strings('capture_fields'));
      if (l == 'a4_tax_invoice') {
        keys.addAll(c.strings('header_fields'));
        if (c.flag('show_ship_to'))
          keys.addAll(['ship_to_name', 'ship_to_address']);
      }
    }
    return keys.toList();
  }

  Future<TemplateRow?> loadDefaultRow(String bizId, String layout) async {
    final rows = await supabase
        .from('invoice_templates')
        .select()
        .eq('business_id', bizId)
        .eq('layout_key', layout)
        .eq('is_default', true)
        .filter('document_type', 'is', null);
    if (rows.isEmpty) return null;
    final r = rows.first;
    return TemplateRow('${r['id']}', '${r['name']}',
        Map<String, dynamic>.from(r['config'] as Map));
  }

  /// Saves the design. Updates the existing row, or creates the first one. Returns its id.
  Future<String> saveDefault(
      String bizId, String layout, Map<String, dynamic> config,
      {String? rowId}) async {
    if (rowId != null) {
      final saved = await supabase
          .from('invoice_templates')
          .update({'config': config})
          .eq('id', rowId)
          .select();
      if (saved.isEmpty)
        throw Exception('The design was not saved. Check your permission.');
      return rowId;
    }
    final id = const Uuid().v4();
    await supabase.from('invoice_templates').insert({
      'id': id,
      'business_id': bizId,
      'name': 'Default',
      'layout_key': layout,
      'is_default': true,
      'config': config
    });
    return id;
  }
}
