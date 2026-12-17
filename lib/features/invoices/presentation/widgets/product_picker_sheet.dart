import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/features/master_codes/presentation/master_code_field.dart';
import '../../../../core/supabase/supabase_client.dart';
import '../../../../shared/models/product.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/di/repository_providers.dart';

class ProductPickerSheet extends ConsumerStatefulWidget {
  final String bizId;
  final void Function(Product) onSelect;
  final String? initialQuery;
  const ProductPickerSheet({
    super.key,
    required this.bizId,
    required this.onSelect,
    this.initialQuery,
  });

  static Future<void> show({
    required BuildContext context,
    required String bizId,
    required void Function(Product) onSelect,
    String? initialQuery,
  }) =>
      showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
          builder: (ctx) => ProviderScope(
              child: ProductPickerSheet(
                  bizId: bizId,
                  onSelect: onSelect,
                  initialQuery: initialQuery)));

  @override
  ConsumerState<ProductPickerSheet> createState() => _ProductPickerSheetState();
}

class _ProductPickerSheetState extends ConsumerState<ProductPickerSheet> {
  final _searchCtrl = TextEditingController();
  List<Product> _results = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialQuery != null && widget.initialQuery!.isNotEmpty) {
      _searchCtrl.text = widget.initialQuery!;
      _search(widget.initialQuery!);
    } else {
      _search(''); // load all, as before
    }
  }

  Future<void> _scanBarcode() async {
    final code = await context.push<String?>(AppRoutes.barcodeScanner);
    if (code == null || !mounted) return;
    final product = await ref
        .read(productRepositoryProvider)
        .getProductByBarcode(widget.bizId, code);

    if (!mounted) return;

    if (product != null) {
      Navigator.pop(context);
      widget.onSelect(product);
      return;
    }

    try {
      // Exact match on barcode — not the fuzzy multi-field search used
      // for typed queries. limit(1) instead of maybeSingle() so this
      // never throws if two products somehow share a barcode.
      final rows = await supabase
          .from('products')
          .select()
          .eq('business_id', widget.bizId)
          .eq('barcode', code)
          .eq('is_active', true)
          .limit(1);

      if (!mounted) return;

      if (rows.isNotEmpty) {
        final product = Product.fromJson(rows.first);
        Navigator.pop(context);
        widget.onSelect(product);
        return; // added directly — skip the fallback below
      }
    } catch (e) {
      debugPrint('Barcode lookup error: $e');
    }

    // No product has this barcode (or the lookup failed) — fall back
    // to search results so the user sees "no match" instead of nothing.
    _searchCtrl.text = code;
    _search(code);
  }

  // Future<void> _search(String query) async {
  //   setState(() => _loading = true);
  //   try {
  //     final rows = await supabase
  //         .from('products')
  //         .select()
  //         .eq('business_id', widget.bizId)
  //         .eq('is_active', true)
  //         .or(query.isEmpty
  //             ? 'id.neq.null'
  //             : 'name.ilike.%$query%,sku.ilike.%$query%,barcode.eq.$query')
  //         .order('name')
  //         .limit(30);
  //     if (mounted)
  //       setState(() {
  //         _results = rows.map((r) => Product.fromJson(r)).toList();
  //         _loading = false;
  //       });
  //   } catch (e) {
  //     if (mounted) setState(() => _loading = false);
  //   }
  // }

  // Future<void> _search(String query) async {
  //   setState(() => _loading = true);

  //   // Commas and brackets break Supabase's "or" filter, so remove them.
  //   final safe = query.replaceAll(RegExp(r'[,()]'), ' ').trim();

  //   try {
  //     final rows = await supabase
  //         .from('products')
  //         .select()
  //         .eq('business_id', widget.bizId)
  //         .eq('is_active', true)
  //         .or(safe.isEmpty
  //             ? 'id.neq.null'
  //             // code + name + SKU (partial, any case), barcode (exact)
  //             : 'code.ilike.%$safe%,name.ilike.%$safe%,sku.ilike.%$safe%,barcode.eq.$safe')
  //         .order('name')
  //         .limit(30);
  //     if (mounted)
  //       setState(() {
  //         _results = rows.map((r) => Product.fromJson(r)).toList();
  //         _loading = false;
  //       });
  //   } catch (e) {
  //     debugPrint('Product search error: $e');
  //     if (mounted) setState(() => _loading = false);
  //   }
  // }

  Future<void> _search(String query) async {
    setState(() => _loading = true);

    // Commas and brackets break Supabase's "or" filter, so remove them.
    final safe = query.replaceAll(RegExp(r'[,()]'), ' ').trim();

    try {
      final rows = await supabase
          .from('products')
          .select()
          .eq('business_id', widget.bizId)
          .eq('is_active', true)
          .or(safe.isEmpty
              ? 'id.neq.null'
              // short code (starts with) + code + name + SKU, barcode exact
              : 'short_code.ilike.$safe%,code.ilike.%$safe%,name.ilike.%$safe%,sku.ilike.%$safe%,barcode.eq.$safe')
          .order('name')
          .limit(30);

      final list = rows.map((r) => Product.fromJson(r)).toList();

      // Exact short-code match first: typing "MC" puts Malai Chaap on top
      final typed = safe.toUpperCase();
      list.sort((a, b) {
        final aRank = a.shortCode == typed ? 0 : 1;
        final bRank = b.shortCode == typed ? 0 : 1;
        if (aRank != bRank) return aRank - bRank;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

      if (mounted)
        setState(() {
          _results = list;
          _loading = false;
        });
    } catch (e) {
      debugPrint('Product search error: $e');
      if (mounted) setState(() => _loading = false);
    }
  }

  // Enter key: if the typed text is an exact short code, add that item now
  void _addExactShortCode(String text) {
    final typed = text.trim().toUpperCase();
    final matches = _results.where((p) => p.shortCode == typed).toList();
    if (matches.length == 1) {
      Navigator.pop(context);
      widget.onSelect(matches.first);
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.95,
        builder: (_, ctrl) => Column(children: [
              const SizedBox(height: 8),
              Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2))),
              //adding a new code to have barcode scanner search
              Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                      controller: _searchCtrl,
                      autofocus: true,
                      decoration: InputDecoration(
                          hintText:
                              'Search Short code, product code, name, SKU or scan barcode…',
                          prefixIcon: const Icon(Icons.search),
                          // Scan icon — reuses the same shared scanner as Catalog
                          suffixIcon: IconButton(
                              icon: const Icon(Icons.qr_code_scanner),
                              tooltip: 'Scan barcode',
                              onPressed: _scanBarcode),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10))),
                      onChanged: (v) => _search(v),
                      onSubmitted: _addExactShortCode)),
//commented instead of replacing with new code just for refence
              // Padding(
              //     padding: const EdgeInsets.all(12),
              //     child: TextField(
              //         controller: _searchCtrl,
              //         autofocus: true,
              //         decoration: InputDecoration(
              //             hintText: 'Search product name, SKU or scan barcode…',
              //             prefixIcon: const Icon(Icons.search),
              //             border: OutlineInputBorder(
              //                 borderRadius: BorderRadius.circular(10))),
              //         onChanged: (v) => _search(v))),
              if (_loading)
                const Expanded(
                    child: Center(child: CircularProgressIndicator()))
              else
                Expanded(
                    child: _results.isEmpty
                        ? Center(
                            child: Text(
                                _searchCtrl.text.isEmpty
                                    ? 'No products yet'
                                    : 'No match for "${_searchCtrl.text}"',
                                style: const TextStyle(color: Colors.grey)))
                        : ListView.builder(
                            controller: ctrl,
                            itemCount: _results.length,
                            itemBuilder: (_, i) {
                              final p = _results[i];
                              return ListTile(
                                  //  Text(p.name),
                                  title: Row(children: [
                                    Flexible(
                                        child: Text(p.name,
                                            overflow: TextOverflow.ellipsis)),
                                    if (p.code != null) ...[
                                      const SizedBox(width: 8),
                                      MasterCodeChip(p.code!),
                                    ],
                                  ]),
                                  subtitle: Text([
                                    if (p.shortCode != null)
                                      'Short: ${p.shortCode}',
                                    if (p.sku.isNotEmpty) 'SKU: ${p.sku}',
                                    p.trackInventory
                                        ? 'Stock: ${p.stockQty}'
                                        : (p.isService
                                            ? 'Service'
                                            : 'No stock'),
                                  ].join('  |  ')),
                                  // Text(
                                  //     'SKU: ${p.sku}  |  Stock: ${p.stockQty}'),
                                  trailing: Text((p.sellingPrice / 100)
                                      .toStringAsFixed(2)),
                                  onTap: () {
                                    Navigator.pop(context);
                                    widget.onSelect(p);
                                  });
                            })),
            ]));
  }
}
