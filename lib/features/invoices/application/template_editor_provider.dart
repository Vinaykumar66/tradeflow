import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/features/business/application/business_providers.dart';
import 'package:tradeflow/features/invoices/templates/template_config.dart';
import 'package:tradeflow/features/invoices/templates/template_repository.dart';

class TemplateEditorState {
  final String layout; // 'a4_tax_invoice' | 'receipt' | 'text_grid'
  final String? rowId; // id of the saved design (null: nothing saved yet)
  final String? name; // name of the saved design, e.g. "Restaurant bill"
  final Map<String, dynamic>
      overrides; // only what this business changed from the built-in design
  final bool loading, saving, dirty; // dirty = there are unsaved changes
  final int
      version; // goes up when text fields must redraw (preset, paste, reset)
  final String? error;

  const TemplateEditorState(
      {required this.layout,
      this.rowId,
      this.name,
      this.overrides = const {},
      this.loading = false,
      this.saving = false,
      this.dirty = false,
      this.version = 0,
      this.error});

  TemplateConfig get config => TemplateConfig(layout, overrides);

  TemplateEditorState copyWith(
          {String? rowId,
          String? name,
          Map<String, dynamic>? overrides,
          bool? loading,
          bool? saving,
          bool? dirty,
          int? version,
          String? error,
          bool clearError = false}) =>
      TemplateEditorState(
          layout: layout,
          rowId: rowId ?? this.rowId,
          name: name ?? this.name,
          overrides: overrides ?? this.overrides,
          loading: loading ?? this.loading,
          saving: saving ?? this.saving,
          dirty: dirty ?? this.dirty,
          version: version ?? this.version,
          error: clearError ? null : (error ?? this.error));
}

class TemplateEditorNotifier
    extends AutoDisposeFamilyNotifier<TemplateEditorState, String> {
  @override
  TemplateEditorState build(String layout) {
    Future.microtask(_load);
    return TemplateEditorState(layout: layout, loading: true);
  }

  Future<void> _load() async {
    final bizId = ref.read(activeBusinessProvider).asData?.value?.id;
    if (bizId == null) {
      state = state.copyWith(loading: false);
      return;
    }
    try {
      final row = await TemplateRepository().loadDefaultRow(bizId, arg);
      state = state.copyWith(
          loading: false,
          rowId: row?.id,
          name: row?.name,
          overrides: row?.config ?? {},
          version: state.version + 1);
    } catch (e) {
      state = state.copyWith(loading: false, error: '$e');
    }
  }

  /// Save the current design under a new name; it becomes the one in use.
  Future<bool> saveAs(String name) async {
    final bizId = ref.read(activeBusinessProvider).asData?.value?.id;
    if (bizId == null || name.trim().isEmpty) return false;
    state = state.copyWith(saving: true, clearError: true);
    try {
      final id = await TemplateRepository()
          .saveAsNew(bizId, arg, name, state.overrides);
      state = state.copyWith(
          saving: false, dirty: false, rowId: id, name: name.trim());
      return true;
    } catch (e) {
      state = state.copyWith(saving: false, error: '$e');
      return false;
    }
  }

  /// Open a saved design and use it for printing from now on.
  Future<bool> openDesign(String id) async {
    final bizId = ref.read(activeBusinessProvider).asData?.value?.id;
    if (bizId == null) return false;
    try {
      final row = await TemplateRepository().loadRow(id);
      if (row == null) return false;
      await TemplateRepository().makeDefault(bizId, arg, id);
      state = state.copyWith(
          rowId: row.id,
          name: row.name,
          overrides: row.config,
          dirty: false,
          version: state.version + 1);
      return true;
    } catch (e) {
      state = state.copyWith(error: '$e');
      return false;
    }
  }

  /// Change one setting, e.g. set('show_upi_qr', false).
  void set(String key, dynamic value) => state =
      state.copyWith(overrides: {...state.overrides, key: value}, dirty: true);

  /// Start from a ready-made design. The copy labels are kept, because they belong to the business.
  void applyPreset(String presetKey) {
    final preset = Map<String, dynamic>.from(kPresets[presetKey]!);
    if (state.overrides.containsKey('copy_labels'))
      preset['copy_labels'] = state.overrides['copy_labels'];
    state = state.copyWith(
        overrides: preset, dirty: true, version: state.version + 1);
  }

  void resetToDefault() => state =
      state.copyWith(overrides: {}, dirty: true, version: state.version + 1);

  /// Used by "Paste template" to copy a design from another business.
  void replaceAll(Map<String, dynamic> overrides) => state = state.copyWith(
      overrides: overrides, dirty: true, version: state.version + 1);

  Future<bool> save() async {
    final bizId = ref.read(activeBusinessProvider).asData?.value?.id;
    if (bizId == null) return false;
    state = state.copyWith(saving: true, clearError: true);
    try {
      final id = await TemplateRepository()
          .saveDefault(bizId, arg, state.overrides, rowId: state.rowId);
      state = state.copyWith(saving: false, dirty: false, rowId: id);
      return true;
    } catch (e) {
      state = state.copyWith(saving: false, error: '$e');
      return false;
    }
  }
}

final templateEditorProvider = NotifierProvider.autoDispose
    .family<TemplateEditorNotifier, TemplateEditorState, String>(
        TemplateEditorNotifier.new);
