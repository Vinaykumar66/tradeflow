enum PermissionAction { view, create, edit, delete }

abstract class AppScreenKeys {
  static const String dashboard = 'dashboard';
  static const String inventory = 'inventory';
  static const String customers = 'customers';
  static const String vendors = 'vendors';
  static const String invoices = 'invoices';
  static const String payments = 'payments';
  static const String reports = 'reports';
  static const String admin = 'admin';
  static const String catalog = 'catalog';
  static const String purchases = 'purchases';
  // Hotels: Tables & KOT tab (own switch in Permission Settings)
  static const String kot = 'kot';
  static const String reportsGst = 'reports_gst'; // GSTR-1, HSN, GSTR-3B, ITC
  static const String reportsStaff = 'reports_staff';
  // Purchase Orders (PO, goods receipt, flip to bill) – D-42
  static const String purchaseOrders = 'purchase_orders';
  static const String salesOrders = 'sales_orders';
// PO reports, one switch each
  static const String reportsPoOpen = 'reports_po_open';
  static const String reportsPoPending = 'reports_po_pending';
  static const String reportsPoUnbilled = 'reports_po_unbilled';
  static const String reportsPoVendor = 'reports_po_vendor';
  static const String goodsReceipts = 'goods_receipts';
  // Sales order reports, one switch each (Reports → Sales)
  static const String reportsSoOpen = 'reports_so_open';
  static const String reportsSoPendingInvoice = 'reports_so_pending_invoice';
  static const String reportsSoPendingOrder = 'reports_so_pending_order';
  static const String reportsSoCustomer = 'reports_so_customer';
}

abstract class AppFieldKeys {
  static const String productCostPrice = 'product_cost_price';
  static const String productTaxRate = 'product_tax_rate';

  static const String customerCreditLimit = 'customer_credit_limit';
  static const String customerOutstanding = 'customer_outstanding';
  static const String invoiceDiscount = 'invoice_discount';
  static const String invoiceDelete = 'invoice_delete';
  static const String paymentDelete = 'payment_delete';
}
