import 'print_prefs.dart';

const kLayouts = ['a4_tax_invoice', 'receipt', 'text_grid'];

const kDocTitles = <String, String>{
  'proforma': 'Proforma Invoice',
  'estimate': 'Estimate',
  'quotation': 'Quotation',
  'credit_note': 'Credit Note',
  // G-49: a sales order is not a tax invoice – print its own title
  'sales_order': 'Sales Order',
  'kot': 'Kitchen Order (KOT)',
};

/// G-49: label of the number box on the A4 print, per document type
/// (tax invoices keep 'Invoice No.')
const kDocNumberLabels = <String, String>{
  'proforma': 'Proforma No.',
  'estimate': 'Estimate No.',
  'quotation': 'Quotation No.',
  'credit_note': 'Credit Note No.',
  'sales_order': 'Order No.',
  'kot': 'KOT No.',
};

const kExtraFieldLabels = <String, String>{
  'delivery_note': 'Delivery Note',
  'mode_of_payment': 'Mode/Terms of Payment',
  'reference_no': 'Reference No. & Date.',
  'other_references': 'Other References',
  'buyer_order_no': "Buyer's Order No.",
  'buyer_order_date': 'Dated',
  'dispatch_doc_no': 'Dispatch Doc No.',
  'delivery_note_date': 'Delivery Note Date',
  'dispatched_through': 'Dispatched through',
  'destination': 'Destination',
  'test': 'test',
  'terms_of_delivery': 'Terms of Delivery',
  'ship_to_name': 'Ship-to name',
  'ship_to_address': 'Ship-to address',
  'doctor': 'Doctor',
  'doctor_reg_no': 'Dr. Reg. No',
  'patient_age': 'Patient age',
  'patient_gender': 'Patient gender',
  'corp': 'Corp / scheme',
  'cashier': 'Cashier',
  'order_by': 'Order by',
  'order_mode': 'Order mode (e.g. Take Away)',
  'payment_mode': 'Payment mode',
};

const kBaseConfig = <String, dynamic>{
  'currency_prefix': 'Rs.',
  'date_format': 'dd-MMM-yy',
  'datetime_format': 'dd-MM-yyyy HH:mm:ss',
  'expiry_format': 'MM-yy',
  'qty_decimals': 0,
  'qty_with_unit': true,
  'amount_basis': 'taxable',
  'words_prefix': 'INR',
  'show_logo': true,
  'show_upi_qr': true,
  'title': '',
  'labels': <String, String>{},
  'footer_lines': <String>[],
  'footer_qrs': <Map<String, String>>[],
  'capture_fields': <String>[],
  'text_blocks': <Map<String,
      dynamic>>[], // the business's messages (copied in from print_prefs)
  'terms_in_header': false,
  'copy_labels': <String>[],
};

// ── A4 Vin-style (Emjay is the base) ──
const kVinA4 = <String, dynamic>{
  'layout': 'a4_tax_invoice',
  'title': 'Tax Invoice',
  'show_ship_to': false,
  'show_place_of_supply': false,
  'header_fields': [
    'delivery_note',
    'mode_of_payment',
    'reference_no',
    'other_references',
    'buyer_order_no',
    'buyer_order_date',
    'dispatch_doc_no',
    'delivery_note_date',
    'dispatched_through',
    'destination',
    'terms_of_delivery'
  ],
  'columns': [
    'sl',
    'name',
    'hsn',
    'qty',
    'rate_incl',
    'rate',
    'per',
    'disc',
    'amount'
  ],
  'tax_labels': {
    'cgst': 'Cgst @ {R}%',
    'sgst': 'Sgst @ {R}%',
    'igst': 'Igst @ {R}%',
    'ugst': 'Ugst @ {R}%',
    'other': 'Tax @ {R}%'
  },
  'round_off_label': 'Less : Round Off',
  'show_total_qty': false,
  'show_tax_in_words': true,
  'show_hsn_summary': true,
  'show_bank_details': true,
  'show_seal_box': false,
  'single_page_max_lines': 14,
  'declaration':
      'We declare that this invoice shows the actual price of the goods described '
          'and that all particulars are true and correct.',
  'footer': 'This is a Computer Generated Invoice',
};

final Map<String, dynamic> kPresetVinUpi = {
  ...kVinA4,
  'show_logo': false,
  'show_upi_qr': true
};

final Map<String, dynamic> kPresetVinLogo = {
  ...kVinA4,
  'show_logo': true,
  'show_upi_qr': false,
  'show_ship_to': true,
  'show_place_of_supply': true,
  'qty_decimals': 2,
  'words_prefix': 'Indian Rupees',
  'show_total_qty': true,
  'show_seal_box': true,
  'columns': [
    'sl',
    'name',
    'hsn',
    'gst_rate',
    'qty',
    'rate',
    'per',
    'disc',
    'amount'
  ],
  'tax_labels': {
    'cgst': 'CGST Output Tax {R}%',
    'sgst': 'SGST Output Tax {R}%',
    'igst': 'IGST Output Tax {R}%',
    'ugst': 'UGST Output Tax {R}%',
    'other': 'Tax {R}%'
  },
  'round_off_label': 'Rounded Off',
  'footer': 'SUBJECT TO BENGALURU JURISDICTION'
};

// ── 80mm receipt──
const kReceiptRetail = <String, dynamic>{
  'layout': 'receipt',
  'paper_mm': 80,
  'amount_basis': 'line_total',
  'qty_with_unit': false,
  'header_align': 'center',
  'header_ids': true,
  'gstin_label': 'GSTIN',
  'sections': [
    'header',
    'rule',
    'meta',
    'items',
    'rule',
    'totals',
    'rule',
    'footer',
    'qr'
  ],
  'capture_fields': ['order_by', 'order_mode', 'payment_mode'],
  'meta_lines': [
    [
      {'k': 'datetime', 'w': 0},
      {'k': 'order_by', 'w': 22, 'a': 'r', 'f': 'Order By: {v}'}
    ],
    [
      {'k': 'payment_mode', 'w': 0, 'a': 'c', 'f': 'Payment By : {v}'}
    ],
    [
      {'k': 'invoice_no', 'w': 0, 'f': 'Invoice:{v}'},
      {'k': 'order_mode', 'w': 12, 'a': 'r'}
    ],
  ],
  'item_header': true,
  'item_lines': [
    [
      {'k': 'name', 'w': 0, 'h': 'Item'},
      {'k': 'qty', 'w': 4, 'a': 'r', 'h': 'Qty'},
      {'k': 'rate_incl', 'w': 9, 'a': 'r', 'h': 'Rate'},
      {'k': 'amount', 'w': 9, 'a': 'r', 'h': 'Amount'}
    ],
    [
      {'k': 'hsn', 'w': 0, 'f': 'HSN..:{v}'}
    ],
  ],
  'totals': [
    'counts',
    'rule',
    'subtotal',
    'tax_lines',
    'round_off',
    'total',
    'tendered',
    'change'
  ],
  'labels': {
    'subtotal': 'SUBTOTAL',
    'total': 'TOTAL',
    'tendered': 'CASH',
    'change': 'CHANGE'
  },
  'big_keys': ['total'],
  // 'footer_lines': ['Thank you for choosing us !', 'Please visit again'],
};

// ── 80mm pharmacy receipt (Apollo) ──
final Map<String, dynamic> kReceiptPharmacy = {
  ...kReceiptRetail,
  'header_align': 'left',
  'gstin_label': 'GST IN',
  'title': 'Retail Invoice',
  'expiry_format': 'dd-MMM-yyyy',
  'sections': [
    'header',
    'rule',
    'title',
    'rule',
    'meta',
    'rule',
    'items',
    'rule',
    'totals',
    'footer',
    'qr'
  ],
  'capture_fields': ['doctor', 'corp', 'cashier', 'payment_mode'],
  'meta_lines': [
    [
      {'k': 'customer_name', 'w': 0, 'f': 'Customer Name : {v}'}
    ],
    [
      {'k': 'customer_phone', 'w': 0, 'f': 'Contact No    : {v}'}
    ],
    [
      {'k': 'invoice_no', 'w': 0, 'f': 'Invoice No : {v}'}
    ],
    [
      {'k': 'datetime', 'w': 0, 'f': 'Date       : {v}'}
    ],
    [
      {'k': 'doctor', 'w': 0, 'f': 'Doctor     : {v}'}
    ],
    [
      {'k': 'corp', 'w': 0, 'f': 'Corp       : {v}'}
    ],
    [
      {'k': 'cashier', 'w': 0, 'f': 'Cashier    : {v}'}
    ],
  ],
  'item_header': false,
  'item_header_lines': [
    'SL QTY Product',
    '   Sch  HSN       MFRS     Batch',
    '   Expiry        MRP      Amt   GST%'
  ],
  'item_lines': [
    [
      {'k': 'sl', 'w': 3, 'f': '{v}.'},
      {'k': 'qty', 'w': 4, 'a': 'r'},
      {'k': 'name', 'w': 0}
    ],
    [
      {'lit': '', 'w': 3},
      {'k': 'schedule', 'w': 4},
      {'k': 'hsn', 'w': 9},
      {'k': 'mfr', 'w': 8},
      {'k': 'batch', 'w': 0}
    ],
    [
      {'lit': '', 'w': 3},
      {'k': 'expiry', 'w': 11},
      {'k': 'mrp', 'w': 9, 'a': 'r'},
      {'k': 'amount', 'w': 9, 'a': 'r'},
      {'k': 'gst_rate', 'w': 7, 'a': 'r'}
    ],
  ],
  'totals': [
    'rule',
    'taxable',
    'mrp_value',
    'savings',
    'total',
    'rule',
    'amount_words',
    'rule',
    'tax_compact',
    'rule',
    'payment_mode'
  ],
  'labels': {
    'taxable': 'Taxable Value',
    'mrp_value': 'MRP Value',
    'savings': 'Savings',
    'total': 'Invoice Value'
  },
  'big_keys': <String>[],
  'footer_lines': [
    'MRPs in this bill are as per the revised GST rates.',
    'Thank You! Please Visit Again!'
  ],
};

// ── Dot matrix pharmacy (MedPlus): 132 columns of plain text ──
const kGridRetail = <String, dynamic>{
  'layout': 'text_grid',
  'grid_chars': 132,
  'grid_page_in': [9.5, 11.0],
  'amount_basis': 'line_total',
  'qty_with_unit': false,
  'header_align': 'center',
  'header_ids': true,
  'title': 'Tax Invoice / Retail Invoice',
  'footer_align': 'left',
  'sections': [
    'header',
    'title',
    'rule',
    'meta',
    'rule',
    'items',
    'rule',
    'totals',
    'rule',
    'footer'
  ],
  'capture_fields': [
    'patient_age',
    'patient_gender',
    'doctor',
    'doctor_reg_no',
    'payment_mode'
  ],
  'meta_lines': [
    [
      {'k': 'invoice_no', 'w': 0, 'f': 'Serial Invoice No: {v}'},
      {'k': 'datetime', 'w': 30, 'a': 'r', 'f': 'Date: {v}'}
    ],
    [
      {'k': 'customer_name', 'w': 0, 'f': 'Patient Name: {v}'},
      {'k': 'patient_age', 'w': 10, 'f': 'Age: {v}'},
      {'k': 'patient_gender', 'w': 12, 'f': 'Gender: {v}'}
    ],
    [
      {'k': 'doctor', 'w': 0, 'f': 'Dr. Name: {v}'},
      {'k': 'doctor_reg_no', 'w': 30, 'f': 'Dr. Reg No: {v}'}
    ],
  ],
  'item_header': true,
  'item_lines': [
    [
      {'k': 'sl', 'w': 3, 'h': '#'},
      {'k': 'name', 'w': 0, 'h': 'Description of Goods'},
      {'k': 'schedule', 'w': 3, 'h': 'Sch'},
      {'k': 'batch', 'w': 12, 'h': 'Batch'},
      {'k': 'expiry', 'w': 5, 'h': 'Exp'},
      {'k': 'hsn', 'w': 8, 'h': 'HSN'},
      {'k': 'mrp', 'w': 9, 'a': 'r', 'h': 'MRP/Unit'},
      {'k': 'qty', 'w': 5, 'a': 'r', 'h': 'Qty'},
      {'k': 'amount', 'w': 10, 'a': 'r', 'h': 'Value'},
      {'k': 'taxable', 'w': 10, 'a': 'r', 'h': 'TaxValue'},
      {'k': 'cgst_rate', 'w': 6, 'a': 'r', 'h': 'CGST%'},
      {'k': 'cgst_amt', 'w': 8, 'a': 'r', 'h': 'Amt'},
      {'k': 'sgst_rate', 'w': 6, 'a': 'r', 'h': 'SGST%'},
      {'k': 'sgst_amt', 'w': 8, 'a': 'r', 'h': 'Amt'},
    ]
  ],
  'totals': [
    'mrp_value',
    'savings',
    'exact_total',
    'total',
    'amount_words',
    'rule',
    'payment_mode'
  ],
  'labels': {
    'mrp_value': 'Total MRP Value',
    'savings': 'Total Savings',
    'exact_total': 'Total Invoice Value (in figure)',
    'total': 'Total Invoice Value (rounded off)'
  },
  'footer_lines': [
    'Note: 1. Reverse Tax Mechanism on services / products is not applicable.',
    '2. Exchange NOT accepted after 72 hrs of purchase. Bill is required for exchange.',
    '3. Fridge items will not be taken back.',
    '4. The MRPs in this invoice are as per revised GST rates. GST benefit has been fully passed on to the customer.',
    'Signature of the Regd. Pharmacist',
  ],
};

// ── 80mm restaurant receipt, built with the designer blocks ──
// Same look as the sample bill: own header lines, TAX INVOICE, bill details,
// items, totals, GST summary table, app/website line and QR.
final Map<String, dynamic> kReceiptRestaurant = {
  ...kReceiptRetail,
  'title': 'TAX INVOICE',
  'rule_char': '-',
  'show_gst_summary': true,
  'sections': [
    'lines:top',
    'rule',
    'lines:title',
    'rule',
    'lines:details',
    'rule',
    'items',
    'rule',
    'totals',
    'gst_summary',
    'lines:bottom',
    // 'qr',  (old: all QRs together)
    'blank',
    'qr:pay', // payment QR with its own text
  ],
  // QR blocks (designer → QR code): add a "QR with a link" for reviews
  'qr_blocks': {
    'pay': {'kind': 'upi', 'caption': r'Scan to pay $total$', 'size': 'm'},
  },
  'line_blocks': {
    'top': [
      {'t': r'$seller_name$', 'a': 'c', 'b': true},
      {'t': r'$address_1$', 'a': 'c'},
      {'t': r'$address_2$', 'a': 'c'},
      {'t': r'$address_3$', 'a': 'c'},
      {'t': r'$city$ $pincode$', 'a': 'c'},
      {'t': r'Mobile: $seller_phone$', 'a': 'c'},
      {'t': r'GSTIN $seller_gstin$', 'a': 'c'},
      {'t': r'CIN No $cin$', 'a': 'c'},
      {'t': r'FSSAI $fssai$', 'a': 'c'},
    ],
    'title': [
      {'t': r'$doc_title$', 'a': 'c', 'b': true},
    ],
    'details': [
      {'t': r'Invoice No: $invoice_no$'},
      {'t': r'Date: $date$', 'r': r'Time: $time$'},
      {'t': r'Cashier: $cashier$', 'r': r'Table: $table_no$'},
      {'t': r'Waiter: $waiter$', 'r': r'KOT: $kot_refs$'},
    ],
    'bottom': [
      {'t': 'Order Online Using OUR APP', 'a': 'c'},
    ],
  },
  'item_header': true,
  'item_lines': [
    [
      {'k': 'name', 'w': 0, 'h': 'Item'},
      {'k': 'qty', 'w': 6, 'a': 'r', 'h': 'Qty'},
      {'k': 'rate_incl', 'w': 9, 'a': 'r', 'h': 'Rate'},
      {'k': 'line_total', 'w': 10, 'a': 'r', 'h': 'Amount'}
    ],
  ],
  'totals': ['subtotal', 'round_off', 'total', 'payment_mode'],
  'labels': {'subtotal': 'Sub Total :', 'total': 'Net Bill Amount:'},
  'big_keys': ['total'],
  'footer_lines': <String>[],
};

// Variables the designer offers as chips ($key$ in a custom line)
const kDesignerVariables = <String, String>{
  'seller_name': 'Business name',
  'address_1': 'Address line 1',
  'address_2': 'Address line 2',
  'address_3': 'Address line 3',
  'city': 'City',
  'pincode': 'PIN code',
  'state': 'State',
  'seller_phone': 'Phone',
  'seller_email': 'Email',
  'seller_gstin': 'GSTIN',
  'fssai': 'FSSAI (from Details tab)',
  'cin': 'CIN (from Details tab)',
  'doc_title': 'Bill title',
  'invoice_no': 'Invoice number',
  'date': 'Date',
  'time': 'Time',
  'datetime': 'Date and time',
  'cashier': 'Cashier',
  'customer_name': 'Customer name',
  'customer_phone': 'Customer phone',
  'customer_gstin': 'Customer GSTIN',
  'table_no': 'Table number',
  'waiter': 'Waiter (code + name)',
  'kot_refs': 'KOT numbers',
  'subtotal': 'Sub total',
  'tax_total': 'Total GST',
  'cgst_total': 'CGST total',
  'sgst_total': 'SGST total',
  'igst_total': 'IGST total',
  'round_off': 'Round off',
  'tip': 'Tip',
  'total': 'Net amount',
  'paid': 'Amount paid',
  'balance': 'Balance due',
  'payment_mode': 'Payment mode',
  'amount_words': 'Amount in words',
  'item_count': 'Number of items',
  'qty_total': 'Total quantity',
  'notes': 'Notes',
};

final Map<String, Map<String, dynamic>> kLayoutDefaults = {
  'a4_tax_invoice': kVinA4,
  'receipt': kReceiptRetail,
  'text_grid': kGridRetail
};
final Map<String, Map<String, dynamic>> kPresets = {
  'tally_a4_logo': kPresetVinLogo,
  'tally_a4_upi': kPresetVinUpi,
  'receipt_retail': kReceiptRetail,
  'receipt_pharmacy': kReceiptPharmacy,
  'receipt_restaurant': kReceiptRestaurant,
  'grid_pharmacy': kGridRetail
};

class TemplateConfig {
  final Map<String, dynamic> _m;
  TemplateConfig._(this._m);
  // Defaults first, then the business's overrides. toJson() returns the merged result,
  // so a snapshot never changes when you later change an app default.
  factory TemplateConfig(String layout,
          [Map<String, dynamic> overrides = const {}]) =>
      TemplateConfig._({
        ...kBaseConfig,
        ...?kLayoutDefaults[layout],
        ...overrides,
        'layout': layout
      });

  bool flag(String k) => _m[k] == true;
  String str(String k) => '${_m[k] ?? ''}';
  int integer(String k) => (_m[k] as num?)?.toInt() ?? 0;
  List<String> strings(String k) =>
      [for (final e in (_m[k] as List? ?? const [])) '$e'];
  List<double> nums(String k) =>
      [for (final e in (_m[k] as List? ?? const [])) (e as num).toDouble()];
  Map<String, String> map(String k) => {
        for (final e in ((_m[k] as Map?) ?? const {}).entries)
          '${e.key}': '${e.value}'
      };
  List<Map<String, dynamic>> specs(String k) => [
        for (final e in (_m[k] as List? ?? const []))
          Map<String, dynamic>.from(e as Map)
      ];
  List<List<Map<String, dynamic>>> specLines(String k) => [
        for (final l in (_m[k] as List? ?? const []))
          [for (final e in l as List) Map<String, dynamic>.from(e as Map)]
      ];
  Map<String, dynamic> toJson() => Map<String, dynamic>.from(_m);
  List<PrintTextBlock> textBlocks() => [
        for (final e in (_m['text_blocks'] as List? ?? const []))
          PrintTextBlock.fromJson(Map<String, dynamic>.from(e as Map))
      ];
}
