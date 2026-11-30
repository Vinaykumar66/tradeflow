import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tradeflow/core/constants/permission_keys.dart';
import 'package:tradeflow/core/interfaces/i_invoice_printer.dart';
import 'package:tradeflow/core/router/app_router.dart';
import 'package:tradeflow/features/admin/application/permission_providers.dart';
import 'package:tradeflow/features/business/application/business_providers.dart';
import 'package:tradeflow/features/invoices/application/template_editor_provider.dart';
import 'package:tradeflow/features/invoices/templates/template_config.dart';
import 'package:tradeflow/shared/utils/appbar_helper.dart';
import 'design_tab.dart';
import 'details_tab.dart';
import 'messages_tab.dart';
import 'preview_tab.dart';
import 'printer_tab.dart';

class PrintSettingsScreen extends ConsumerStatefulWidget {
  const PrintSettingsScreen({super.key});
  @override
  ConsumerState<PrintSettingsScreen> createState() =>
      _PrintSettingsScreenState();
}

class _PrintSettingsScreenState extends ConsumerState<PrintSettingsScreen> {
  late String _layout; // which design the Design and Preview tabs are showing

  @override
  void initState() {
    super.initState();
    // Start on the design that matches the business's default printer
    final format =
        ref.read(activeBusinessProvider).asData?.value?.defaultPrintFormat;
    _layout = switch (format) {
      kPrintFormatThermal => 'receipt',
      kPrintFormatDotMatrix => 'text_grid',
      _ => 'a4_tax_invoice',
    };
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = ref.watch(hasScreenPermissionProvider(
        AppScreenKeys.admin, PermissionAction.edit));
    if (!canEdit) {
      return Scaffold(
          appBar: AppBar(title: const Text('Printing & templates')),
          body: const Center(
              child: Text(
                  'Only the owner or an admin can change print settings.')));
    }

    // Watching all three keeps unsaved edits alive while you move between tabs
    for (final l in kLayouts) {
      ref.watch(templateEditorProvider(l));
    }

    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: const CustomAppBar(
          title: 'Printing & templates',
          bottom: TabBar(isScrollable: true, tabs: [
            Tab(text: 'Printer'),
            Tab(text: 'Design'),
            Tab(text: 'Messages'),
            Tab(text: 'Details'),
            Tab(text: 'Preview'),
          ]),
        ),
        // AppBar(
        //   backgroundColor: const Color(0xF0FFFFFF),
        //   iconTheme: const IconThemeData(color: Color(0xFF2F4F4F)),
        //   title: const Text(
        //       style: const TextStyle(color: Color(0xFF2F4F4F)),
        //       'Printing & templates'),
        //   bottom: const TabBar(isScrollable: true, tabs: [
        //     Tab(text: 'Printer'),
        //     Tab(text: 'Design'),
        //     Tab(text: 'Messages'),
        //     Tab(text: 'Details'),
        //     Tab(text: 'Preview'),
        //   ]),
        // ),
        body: TabBarView(children: [
          // Use the route of your existing thermal pairing screen here
          PrinterTab(
              onOpenThermalPairing: () =>
                  context.push(AppRoutes.thermalPairing)),
          DesignTab(
              layout: _layout,
              onLayoutChanged: (l) => setState(() => _layout = l)),
          const MessagesTab(),
          const DetailsTab(),
          PreviewTab(
              layout: _layout,
              onLayoutChanged: (l) => setState(() => _layout = l)),
        ]),
      ),
    );
  }
}
