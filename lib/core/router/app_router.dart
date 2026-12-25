import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:tradeflow/features/admin/presentation/business_settings_screen.dart'
    show BusinessSettingsScreen;
import 'package:tradeflow/features/master_codes/presentation/number_ranges_screen.dart';
import 'package:tradeflow/features/vendors/presentation/vendors_screen.dart';
import 'package:tradeflow/features/admin/presentation/change_log_screen.dart';
import '../../features/admin/presentation/printer_settings_screen.dart';
import '../../features/admin/presentation/tax_codes_screen.dart';
import '../../features/admin/presentation/team_members_screen.dart';
import '../../features/auth/application/auth_providers.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/signup_screen.dart';
import '../../features/auth/presentation/terms_acceptance_screen.dart';
import '../../features/auth/presentation/terms_gate.dart';
import '../../features/auth/presentation/verify_email_screen.dart';
import '../../features/business/presentation/business_gate.dart';
import '../../features/business/presentation/join_business_screen.dart';
import '../../features/business/presentation/onboarding_screen.dart';
import '../../features/customers/presentation/add_edit_customer_screen.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/inventory/presentation/inventory_screen.dart';
import '../../features/customers/presentation/customers_screen.dart';
import '../../features/invoices/presentation/create_credit_note_screen.dart';
import '../../features/invoices/presentation/invoices_screen.dart';
import '../../features/invoices/presentation/thermal_printer_pairing_screen.dart';
import '../../features/payments/presentation/payment_page.dart';
import '../../features/purchases/presentation/create_purchase_bill_screen.dart'
    show CreatePurchaseBillScreen;
import '../../features/purchases/presentation/purchase_bill_detail_screen.dart'
    show PurchaseBillDetailScreen;
import '../../features/purchases/presentation/purchase_bills_screen.dart';
import '../../features/purchases/presentation/record_vendor_payment_screen.dart'
    show RecordVendorPaymentScreen;
import '../../features/purchases/presentation/vendor_ledger_screen.dart';
import '../../features/reports/presentation/reports_screen.dart';
import '../../features/admin/presentation/admin_screen.dart';
// import '../../features/admin/presentation/permission_settings_screen.dart';
import '../../features/admin/presentation/permission_config_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/vendors/presentation/add_edit_vendor_screen.dart';
import '../../shared/models/invoice.dart';
import '../../shared/models/purchase_bill.dart';
import '../../shared/models/vendor.dart';
import '../../shared/widgets/app_shell.dart';
import '../../features/catalog/presentation/catalog_screen.dart';
import '../../features/catalog/presentation/add_edit_product_screen.dart';
import '../../shared/models/product.dart';
import '../../shared/widgets/barcode_scanner_screen.dart';
import '../../features/customers/presentation/customer_detail_screen.dart';
import '../../features/customers/presentation/customer_ledger_screen.dart';
import '../../shared/models/customer.dart';
import '../../features/invoices/presentation/invoices_screen.dart';
import '../../features/invoices/presentation/create_invoice_screen.dart';
import '../../features/customers/presentation/customer_picker_screen.dart';
import '../../features/invoices/presentation/invoice_detail_screen.dart';
import '../../features/invoices/presentation/record_payment_screen.dart';
import '../../features/reports/presentation/gst_compliance_screen.dart';
import '../../features/reports/presentation/gstr1_report_screen.dart';
import '../../features/reports/presentation/hsn_summary_screen.dart';
import '../../features/reports/presentation/gstr3b_summary_screen.dart';
import '../../features/reports/presentation/staff_orders_report_screen.dart';
import '../../features/reports/application/report_access.dart';
import '../../features/invoices/presentation/print_settings/print_settings_screen.dart';

import 'router_notifier.dart';
import '../constants/permission_keys.dart';
import '../../shared/widgets/require_permission.dart';
import '../../features/kot/presentation/running_tables_screen.dart';
// Purchase Orders (D-42)
import '../../features/purchase_orders/presentation/purchase_orders_screen.dart';
import '../../features/purchase_orders/presentation/purchase_order_screen.dart';
import '../../features/purchase_orders/presentation/gl_accounts_screen.dart';
import '../../features/purchase_orders/presentation/goods_receipts_screen.dart';
import '../../features/sales_orders/presentation/sales_orders_screen.dart';

part 'app_router.g.dart';

abstract class AppRoutes {
  static const String login = '/login';
  static const String signup = '/signup';
  static const String onboarding = '/onboarding';
  static const String dashboard = '/dashboard';
  static const String inventory = '/inventory';
  static const String customers = '/customers';
  static const String invoices = '/invoices';
  static const String reports = '/reports';
  static const String admin = '/admin';
  static const String profile = '/profile';
  static const String permissionSettings = '/permission-settings';
  static const String catalog = '/catalog';
  static const String addProduct = '/catalog/add';
  static const String editProduct = '/catalog/edit';
  static const String barcodeScanner = '/barcode-scanner';
  static const String addCustomer = '/customers/add';
  static const String editCustomer = '/customers/edit';
  static const String customerDetail = '/customers/detail';
  static const String customerLedger = '/customers/ledger';
  static const String createInvoice = '/invoices/create';
  static const String invoiceDetail = '/invoices/detail';
  static const String customerPicker = '/customers/picker';
  static const String recordPayment = '/invoices/payment';
  static const String taxCodes = '/admin/tax-codes';
  static const String businessSettings = '/admin/business-settings';
  static const String printerSettings = '/admin/printer-settings';
  static const String thermalPairing = '/invoices/thermal-pairing';
  static const String gstCompliance = '/reports/gst';
  static const String gstr1Report = '/reports/gst/gstr1';
  static const String hsnSummary = '/reports/gst/hsn';
  static const String gstr3bSummary = '/reports/gst/gstr3b';
  // Hotels: staff orders report (moved from Admin to Reports)
  static const String staffOrdersReport = '/reports/staff-orders';
  static const String joinBusiness = '/join-business';
  static const String manageTeamMembers = '/admin/manage-team';
  static const String vendors = '/vendors';
  static const String addVendor = '/vendors/add';
  static const String editVendor = '/vendors/edit';
  static const String payVendor = '/vendors/pay';
  // static const String purchaseBillDetail = '/purchases/detail';
  static const String purchases = '/purchases';
  static const String createPurchaseBill = '/purchases/create';
  static const String editPurchaseBill = '/purchases/edit';
  static const String vendorLedger = '/vendors/ledger';
  static const String paymentscreen = '/paymentscreen';
  static const String createCreditNote = '/invoices/credit-note';
  static const String termsAcceptance = '/terms-acceptance';
  static const String verifyEmail = '/verify-email';
  static const String printSettings = '/settings/print';
  static const String numberRanges = '/admin/number-ranges';
  static const changeLog = '/admin/change-log';
  // Hotels: Tables & KOT (tab in the shell)
  static const String kot = '/kot';
  // Purchase Orders (D-42): list, one PO (extra = PO id or null), GL accounts
  static const String purchaseOrders = '/purchase-orders';
  static const String purchaseOrderEdit = '/purchase-orders/edit';
  static const String glAccounts = '/admin/gl-accounts';
  static const String salesOrders = '/sales-orders';
  static const String goodsReceipts = '/goods-receipts';
}

// const _publicRoutes = [AppRoutes.login, AppRoutes.signup, AppRoutes.onboarding];
const _publicRoutes = [
  AppRoutes.login,
  AppRoutes.signup,
  AppRoutes.verifyEmail
];

@riverpod
GoRouter appRouter(Ref ref) {
  // Watch auth state so router rebuilds on auth change
  // Use watch not read — this tells Riverpod to rebuild the router
  // provider when auth changes, which refreshes GoRouter correctly
  final authState = ref.watch(supabaseAuthStateProvider);
  // Create notifier once using ref.watch
  // Do not create RouterNotifier inside the function body
  // Use keepAlive to prevent disposal during navigation
  ref.keepAlive();
  final notifier = RouterNotifier(ref);
  return GoRouter(
    initialLocation: AppRoutes.login,
    refreshListenable: notifier,
    debugLogDiagnostics: true,
    redirect: (context, state) {
      // Wait for auth to finish loading
      // If auth state is still loading return null — do not redirect yet
      // This prevents the loop caused by redirecting before auth settles
      if (authState is AsyncLoading) {
        return null;
      }
      final user = ref.read(currentSupabaseUserProvider);
      final isPublic = _publicRoutes.contains(state.matchedLocation);
      if (user == null && !isPublic) return AppRoutes.login;
      //   if (user != null && state.matchedLocation == AppRoutes.login)
      //     return AppRoutes.dashboard;

      final onAuthPage = state.matchedLocation == AppRoutes.login ||
          state.matchedLocation == AppRoutes.signup ||
          state.matchedLocation == AppRoutes.verifyEmail;
      if (user != null && onAuthPage) return AppRoutes.dashboard;

      return null;
    },
    routes: [
      GoRoute(path: AppRoutes.login, builder: (_, __) => const LoginScreen()),
      GoRoute(path: AppRoutes.signup, builder: (_, __) => const SignupScreen()),
      GoRoute(
          path: AppRoutes.verifyEmail,
          builder: (_, s) =>
              VerifyEmailScreen(email: s.extra as String? ?? '')),
      GoRoute(
          path: AppRoutes.onboarding,
          builder: (_, __) => const OnboardingScreen()),
      GoRoute(
          path: AppRoutes.joinBusiness,
          builder: (_, __) => const JoinBusinessScreen()),
      ShellRoute(
        builder: (context, state, child) =>
            // BusinessGate(child: AppShell(child: child)),
            TermsGate(child: BusinessGate(child: AppShell(child: child))),
        routes: [
          GoRoute(
              path: AppRoutes.dashboard,
              // builder: (_, __) => const DashboardScreen()),
              // Roles without Dashboard go to their first allowed tab
              builder: (_, __) =>
                  const DashboardGate(child: DashboardScreen())),
          GoRoute(
              path: AppRoutes.inventory,
              builder: (_, __) => const InventoryScreen()),

          // GoRoute(
          //     path: AppRoutes.customers,
          //     builder: (_, __) => const CustomersScreen()),
// Customer picker as a full-screen route
          GoRoute(
              path: AppRoutes.customerPicker,
              builder: (_, __) => const CustomerPickerScreen()),

          GoRoute(
              path: AppRoutes.customers,
              builder: (_, __) => const CustomersScreen(),
              routes: [
                // Guarded: roles without Customers → Create / Edit see "No access"
                GoRoute(
                    path: 'add',
                    builder: (_, __) =>
                        // ↓↓ [kept from before] old code, replaced below – safe to delete later
                        // [kept from before] const AddEditCustomerScreen(customer: null)),
                        // ↑↑ [kept from before] end
                        // const AddEditCustomerScreen(customer: null)),
                        const RequirePermission(
                            screenKey: AppScreenKeys.customers,
                            action: PermissionAction.create,
                            child: AddEditCustomerScreen(customer: null))),
                GoRoute(
                    path: 'edit',
                    builder: (_, s) =>
                        // ↓↓ [kept from before] old code, replaced below – safe to delete later
                        // [kept from before] AddEditCustomerScreen(customer: s.extra as Customer?)),
                        // ↑↑ [kept from before] end
                        // AddEditCustomerScreen(customer: s.extra as Customer?)),
                        RequirePermission(
                            screenKey: AppScreenKeys.customers,
                            action: PermissionAction.edit,
                            child: AddEditCustomerScreen(
                                customer: s.extra as Customer?))),
                GoRoute(
                    path: 'detail',
                    builder: (_, s) =>
                        CustomerDetailScreen(customer: s.extra as Customer)),
                GoRoute(
                    path: 'ledger',
                    builder: (_, s) =>
                        CustomerLedgerScreen(customer: s.extra as Customer)),
              ]),

          GoRoute(
              path: AppRoutes.vendors,
              builder: (_, __) => const VendorsScreen(),
              routes: [
                // Guarded: roles without Vendors → Create / Edit see "No access"
                GoRoute(
                    path: 'add',
                    builder: (_, __) =>
                        // ↓↓ [kept from before] old code, replaced below – safe to delete later
                        // [kept from before] const AddEditVendorScreen(vendor: null)),
                        // ↑↑ [kept from before] end
                        // const AddEditVendorScreen(vendor: null)),
                        const RequirePermission(
                            screenKey: AppScreenKeys.vendors,
                            action: PermissionAction.create,
                            child: AddEditVendorScreen(vendor: null))),
                GoRoute(
                    path: 'edit',
                    builder: (_, s) =>
                        // ↓↓ [kept from before] old code, replaced below – safe to delete later
                        // [kept from before] AddEditVendorScreen(vendor: s.extra as Vendor?)),
                        // ↑↑ [kept from before] end
                        // AddEditVendorScreen(vendor: s.extra as Vendor?)),
                        RequirePermission(
                            screenKey: AppScreenKeys.vendors,
                            action: PermissionAction.edit,
                            child: AddEditVendorScreen(
                                vendor: s.extra as Vendor?))),
              ]),
          // Hotels: Tables & KOT (waiters, cashier)
          GoRoute(
              path: AppRoutes.kot,
              builder: (_, __) => const RequirePermission(
                  // screenKey: AppScreenKeys.invoices,
                  // action: PermissionAction.create,
                  screenKey: AppScreenKeys.kot,
                  action: PermissionAction.view,
                  child: RunningTablesScreen())),
          GoRoute(
              path: AppRoutes.invoices,
              builder: (_, __) => const InvoicesScreen(),
              routes: [
                //commented on 11/11/2026 to select customer from customer screen
                // GoRoute(
                //     path: 'create',
                //     builder: (_, __) => const CreateInvoiceScreen()),
                GoRoute(
                    path: 'create',
                    builder: (_, s) {
                      final a = s.extra;
                      // Guarded: needs Invoices → Create
                      Widget guard(Widget w) => RequirePermission(
                          screenKey: AppScreenKeys.invoices,
                          action: PermissionAction.create,
                          child: w);
                      if (a is CreateInvoiceArgs) {
                        // ↓↓ [kept from before] old code, replaced below – safe to delete later
                        // [kept from before] return CreateInvoiceScreen(
                        // ↑↑ [kept from before] end
                        return guard(CreateInvoiceScreen(
                            initialDocType: a.docType ?? kDocTypeInvoice,
                            initialCustomer: a.customer,
                            // ↓↓ [kept from before] old code, replaced below – safe to delete later
                            // [kept from before] editInvoice: a.editInvoice);
                            // ↑↑ [kept from before] end
                            editInvoice: a.editInvoice));
                      }
                      // ↓↓ [kept from before] old code, replaced below – safe to delete later
                      // [kept from before] return CreateInvoiceScreen(
                      // [kept from before] initialDocType: a is String ? a : kDocTypeInvoice);
                      // ↑↑ [kept from before] end
                      return guard(CreateInvoiceScreen(
                          initialDocType: a is String ? a : kDocTypeInvoice));
                    }),
                GoRoute(
                    path: 'detail',
                    builder: (_, s) =>
                        InvoiceDetailScreen(invoice: s.extra as Invoice)),
                GoRoute(
                    path: 'payment',
                    builder: (_, s) =>
                        RecordPaymentScreen(invoice: s.extra as Invoice)),
                GoRoute(
                    path: 'credit-note',
                    builder: (_, s) =>
                        CreateCreditNoteScreen(invoice: s.extra as Invoice)),
              ]),

          // GoRoute(
          //     path: AppRoutes.invoices,
          //     builder: (_, __) => const InvoicesScreen()),
          GoRoute(
              path: AppRoutes.reports,
              builder: (_, __) => const ReportsScreen()),
          GoRoute(
              path: AppRoutes.admin, builder: (_, __) => const AdminScreen()),
          GoRoute(
              path: AppRoutes.profile,
              builder: (_, __) => const ProfileScreen()),
          // GoRoute(
          //   path: AppRoutes.permissionSettings,
          //   builder: (_, __) => const PermissionSettingsScreen(),
          // ),
          GoRoute(
            path: AppRoutes.permissionSettings,
            builder: (_, __) => const PermissionConfigScreen(),
          ),
          GoRoute(
              path: AppRoutes.catalog,
              builder: (_, __) => const CatalogScreen(),
              routes: [
                // Guarded: roles without Catalog → Create / Edit see "No access"
                GoRoute(
                    path: 'add',
                    // ↓↓ [kept from before] old code, replaced below – safe to delete later
                    // [kept from before] builder: (_, s) => AddEditProductScreen(
                    // [kept from before] product: null,
                    // [kept from before] initialBarcode:
                    // [kept from before] s.extra is String ? s.extra as String : null)),
                    // ↑↑ [kept from before] end
                    // builder: (_, s) => AddEditProductScreen(
                    //     product: null,
                    //     initialBarcode:
                    //         s.extra is String ? s.extra as String : null)),
                    builder: (_, s) => RequirePermission(
                        screenKey: AppScreenKeys.catalog,
                        action: PermissionAction.create,
                        child: AddEditProductScreen(
                            product: null,
                            initialBarcode:
                                s.extra is String ? s.extra as String : null))),
                GoRoute(
                    path: 'edit',
                    // ↓↓ [kept from before] old code, replaced below – safe to delete later
                    // [kept from before] builder: (_, s) => AddEditProductScreen(
                    // [kept from before] product: s.extra as Product?, initialBarcode: null)),
                    // ↑↑ [kept from before] end
                    // builder: (_, s) => AddEditProductScreen(
                    //     product: s.extra as Product?, initialBarcode: null)),
                    builder: (_, s) => RequirePermission(
                        screenKey: AppScreenKeys.catalog,
                        action: PermissionAction.edit,
                        child: AddEditProductScreen(
                            product: s.extra as Product?,
                            initialBarcode: null))),
              ]),
          // GoRoute(
          //     path: AppRoutes.barcodeScanner,
          //     builder: (_, __) => const BarcodeScannerScreen()),
          GoRoute(
              path: AppRoutes.barcodeScanner,
              pageBuilder: (context, state) => const MaterialPage(
                  fullscreenDialog: true, child: BarcodeScannerScreen())),
          GoRoute(
              path: AppRoutes.taxCodes,
              builder: (_, __) => const TaxCodesScreen()),
          GoRoute(
              path: AppRoutes.numberRanges,
              builder: (_, __) => const NumberRangesScreen()),
          GoRoute(
            path: AppRoutes.changeLog,
            builder: (context, state) => const ChangeLogScreen(),
          ),
          GoRoute(
              path: AppRoutes.businessSettings,
              builder: (_, __) => const BusinessSettingsScreen()),
          GoRoute(
              path: AppRoutes.printerSettings,
              builder: (_, __) => const PrinterSettingsScreen()),
          GoRoute(
              path: AppRoutes.printSettings,
              builder: (_, __) => const PrintSettingsScreen()),

          GoRoute(
              path: AppRoutes.thermalPairing,
              builder: (_, __) => const ThermalPrinterPairingScreen()),
          // ↓↓ [kept from before] old code, replaced below – safe to delete later
          // GoRoute(
          //     path: AppRoutes.gstCompliance,
          //     builder: (_, __) => const GstComplianceScreen()),
          // GoRoute(
          //     path: AppRoutes.gstr1Report,
          //     builder: (_, __) => const Gstr1ReportScreen()),
          // GoRoute(
          //     path: AppRoutes.hsnSummary,
          //     builder: (_, __) => const HsnSummaryScreen()),
          // GoRoute(
          //     path: AppRoutes.gstr3bSummary,
          //     builder: (_, __) => const Gstr3bSummaryScreen()),
          // ↑↑ [kept from before] end
          // GST reports: need Permission Settings → GST REPORTS → View
          GoRoute(
              path: AppRoutes.gstCompliance,
              builder: (_, __) => const RequireReportAccess(
                  reportKey: AppScreenKeys.reportsGst,
                  child: GstComplianceScreen())),
          GoRoute(
              path: AppRoutes.gstr1Report,
              builder: (_, __) => const RequireReportAccess(
                  reportKey: AppScreenKeys.reportsGst,
                  child: Gstr1ReportScreen())),
          GoRoute(
              path: AppRoutes.hsnSummary,
              builder: (_, __) => const RequireReportAccess(
                  reportKey: AppScreenKeys.reportsGst,
                  child: HsnSummaryScreen())),
          GoRoute(
              path: AppRoutes.gstr3bSummary,
              builder: (_, __) => const RequireReportAccess(
                  reportKey: AppScreenKeys.reportsGst,
                  child: Gstr3bSummaryScreen())),
          // Staff orders report: STAFF ORDERS REPORT → View
          GoRoute(
              path: AppRoutes.staffOrdersReport,
              builder: (_, __) => const RequireReportAccess(
                  reportKey: AppScreenKeys.reportsStaff,
                  child: StaffOrdersReportScreen())),
          //   GoRoute(
          //       path: AppRoutes.joinBusiness,
          //       builder: (_, __) => const JoinBusinessScreen()),
          GoRoute(
              path: AppRoutes.manageTeamMembers,
              builder: (_, __) => const TeamMembersScreen()),

          GoRoute(
              path: AppRoutes.payVendor,
              builder: (_, s) =>
                  RecordVendorPaymentScreen(vendor: s.extra as Vendor)),
          // GoRoute(
          //     path: AppRoutes.purchaseBillDetail,
          //     builder: (_, s) =>
          //         PurchaseBillDetailScreen(bill: s.extra as PurchaseBill)),

          GoRoute(
              path: AppRoutes.purchases,
              builder: (_, __) => const PurchaseBillsScreen(),
              routes: [
                GoRoute(
                    path: 'create',
                    builder: (_, __) => const CreatePurchaseBillScreen()),

                GoRoute(
                    path: 'detail',
                    builder: (_, s) => PurchaseBillDetailScreen(
                        billId: (s.extra as PurchaseBill).id)),
                GoRoute(
                    path: 'edit',
                    builder: (_, s) =>
                        CreatePurchaseBillScreen(billId: s.extra as String)),
                // GoRoute(
                //     path: 'detail',
                //     builder: (_, s) => PurchaseBillDetailScreen(
                //         bill: s.extra as PurchaseBill)),
              ]),
          // Purchase Orders (D-42) – guarded like the other screens (R-35)
          GoRoute(
              path: AppRoutes.purchaseOrders,
              builder: (_, __) => const RequirePermission(
                  screenKey: AppScreenKeys.purchaseOrders,
                  action: PermissionAction.view,
                  child: PurchaseOrdersScreen()),
              routes: [
                GoRoute(
                    path: 'edit',
                    builder: (_, s) => RequirePermission(
                        screenKey: AppScreenKeys.purchaseOrders,
                        // a new PO needs Create; an existing one opens with View
                        action: s.extra == null
                            ? PermissionAction.create
                            : PermissionAction.view,
                        child: PurchaseOrderScreen(poId: s.extra as String?))),
              ]),
          GoRoute(
              path: AppRoutes.goodsReceipts,
              builder: (_, __) => const RequirePermission(
                  screenKey: AppScreenKeys.goodsReceipts,
                  action: PermissionAction.view,
                  child: GoodsReceiptsScreen())),
          // Sales Orders tab (request 5)
          GoRoute(
              path: AppRoutes.salesOrders,
              builder: (_, __) => const RequirePermission(
                  screenKey: AppScreenKeys.salesOrders,
                  action: PermissionAction.view,
                  child: SalesOrdersScreen())),
          GoRoute(
              path: AppRoutes.glAccounts,
              builder: (_, __) => const GlAccountsScreen()),
          GoRoute(
            path: AppRoutes.vendorLedger,
            builder: (_, s) => VendorLedgerScreen(vendor: s.extra as Vendor),
          ),
          GoRoute(
            path: AppRoutes.paymentscreen,
            builder: (_, __) => const PaymentPage(),
          ),
          GoRoute(
              path: AppRoutes.termsAcceptance,
              builder: (_, __) => const TermsAcceptanceScreen()),
        ],
      ),
    ],
  );
}
