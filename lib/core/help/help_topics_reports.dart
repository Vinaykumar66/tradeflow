import 'help_topic.dart';

/// Reports and GST.
/// To add a topic: copy one block, give it a new id and change the text.
const List<HelpTopic> reportHelpTopics = [
  HelpTopic(
    id: 'reports_overview',
    title: 'Which reports are there?',
    about: ['report'],
    ask: [
      'what reports are available',
      'see reports',
      'sales report',
      'business performance',
      'report list',
    ],
    answer: 'Reports is split into GST, Sales, Purchasing and, for '
        'restaurants, Staff. You see the ones your role has access to.',
    tip: 'Most reports can be downloaded as CSV and opened in Excel.',
    open: 'reports',
    next: ['gstr1', 'so_reports', 'po_reports'],
  ),
  HelpTopic(
    id: 'custom_report',
    title: 'Make your own report',
    about: ['report', 'custom'],
    ask: [
      'custom report',
      'build my own report',
      'report not available',
      'report by category',
      'profit report',
      'profit and loss',
      'sales by product',
    ],
    answer: 'There\'s no report builder. What works well is downloading the '
        'closest report as CSV and sorting or adding it up in Excel.',
    open: 'reports',
    next: ['csv_export', 'reports_overview'],
    limited: true,
  ),
  HelpTopic(
    id: 'gstr1',
    title: 'GSTR-1',
    about: ['gstr1', 'gst', 'report'],
    ask: [
      'gstr1',
      'gstr 1 report',
      'b2b b2c report',
      'gst return for sales',
      'cdnr cdnur',
      'file gst return',
    ],
    answer: 'Go to Reports → GST → GSTR-1. It splits your sales into B2B, '
        'B2C and credit notes for the period you pick, and you can '
        'export it as CSV.',
    tip: 'The CSV is for checking and for your CA. It isn\'t a file you '
        'upload to the GST portal.',
    open: 'gstReports',
    next: ['hsn', 'gstr3b', 'csv_export'],
  ),
  HelpTopic(
    id: 'gstr3b',
    title: 'GSTR-3B',
    about: ['gstr3b', 'gst', 'report'],
    ask: [
      'gstr3b',
      'gst payable',
      'how much gst to pay',
      'monthly gst summary',
      'net tax',
      'output tax minus input',
    ],
    answer: 'Reports → GST → GSTR-3B shows the GST on your sales, less '
        'credit notes and less the credit from purchases.',
    tip: 'Treat it as an estimate. Credit across IGST, CGST and SGST '
        'isn\'t set off automatically, so let your CA confirm before '
        'you file.',
    open: 'gstReports',
    next: ['itc_report', 'gstr1'],
  ),
  HelpTopic(
    id: 'itc_report',
    title: 'Input tax credit report',
    about: ['itc', 'gst', 'report'],
    ask: [
      'itc report',
      'input tax credit',
      'gst paid on purchases',
      'credit available',
    ],
    answer: 'Reports → GST → ITC adds up the GST on your purchase bills. '
        'Purchases marked as not claimable are left out.',
    tip: 'If it\'s all zero, your business is probably set to not '
        'eligible for ITC.',
    open: 'gstReports',
    next: ['itc_business', 'itc_line', 'gstr3b'],
  ),
  HelpTopic(
    id: 'itc_business',
    title: 'Business not eligible for ITC',
    about: ['itc', 'business'],
    ask: [
      'itc is zero',
      'no itc notice in gstr3b',
      'not eligible for input credit',
      'composition',
      'switch off itc',
    ],
    answer: 'Whether your business can claim input credit is a setting '
        'under Admin → Billing options. When it\'s off, GSTR-3B and ITC '
        'show zero credit and a notice.',
    open: 'admin',
    next: ['itc_report', 'restaurant_gst'],
  ),
  HelpTopic(
    id: 'hsn',
    title: 'HSN and SAC',
    about: ['hsn', 'gst', 'report'],
    ask: [
      'hsn summary',
      'hsn code',
      'sac code',
      'where to enter hsn',
      'hsn wise report',
    ],
    answer: 'Enter the HSN or SAC on the product and it\'s copied to every '
        'new invoice. The summary is under Reports → GST → HSN and '
        'already takes credit notes into account.',
    tip: 'Changing the HSN on a product doesn\'t change old invoices.',
    open: 'gstReports',
    next: ['gstr1', 'product_edit'],
  ),
  HelpTopic(
    id: 'gst_split',
    title: 'CGST, SGST or IGST?',
    about: ['gst', 'invoice'],
    ask: [
      'cgst sgst igst',
      'why igst',
      'wrong gst type on invoice',
      'ugst',
      'interstate sale',
      'same state gst',
      'difference between cgst and igst',
    ],
    answer: 'It depends on the states. Same state gives CGST and SGST, a '
        'different state gives IGST, and sellers in a union territory '
        'get CGST and UGST. TradeFlow decides this from your state and '
        'the customer\'s.',
    tip: 'Wrong split on a bill? Check the state on the customer and in '
        'Business settings.',
    open: 'customers',
    next: ['customer_add', 'business_settings', 'gstr1'],
  ),
  HelpTopic(
    id: 'report_mismatch',
    title: 'A report total looks wrong',
    about: ['report'],
    ask: [
      'report not matching',
      'sales total different',
      'invoice missing in report',
      'report total wrong',
      'report showing zero',
      'data missing in report',
    ],
    answer: 'First check the date range. After that, remember what\'s left '
        'out on purpose: cancelled and deleted invoices, quotations, '
        'sales orders and KOTs. Credit notes reduce the total.',
    open: 'reports',
    next: ['report_access', 'gstr1', 'restore_deleted'],
  ),
  HelpTopic(
    id: 'po_reports',
    title: 'Purchase reports',
    about: ['report', 'po'],
    ask: [
      'open purchase orders report',
      'pending deliveries',
      'received not billed',
      'purchase by vendor',
      'purchase report',
    ],
    answer: 'Reports → Purchasing has four: open orders, pending '
        'deliveries, received but not billed, and by vendor. Each one '
        'has its own permission.',
    open: 'reports',
    next: ['report_access', 'grn_create', 'csv_export'],
  ),
  HelpTopic(
    id: 'so_reports',
    title: 'Sales order reports',
    about: ['report', 'so_doc'],
    ask: [
      'open sales orders',
      'pending invoicing',
      'orders not yet billed',
      'sales order report',
      'sales by customer',
    ],
    answer: 'Reports → Sales shows open sales orders, orders waiting to be '
        'invoiced, items still to be ordered, and orders by customer. '
        'Values are without GST.',
    open: 'reports',
    next: ['so_invoice', 'report_access', 'csv_export'],
  ),
  HelpTopic(
    id: 'csv_export',
    title: 'Download a report to Excel',
    about: ['csv', 'report', 'export'],
    ask: [
      'export to excel',
      'download csv',
      'download report',
      'save report',
      'where is the downloaded file',
      'csv file location',
      'share report',
    ],
    answer: 'Use Download CSV on the report. In a browser it goes to your '
        'downloads. On phones and desktop you choose the folder.',
    tip: 'If you see "Not saved (cancelled)", the save window was '
        'closed before you picked a folder. Just try again.',
    open: 'reports',
    next: ['reports_overview', 'gstr1'],
  ),
  HelpTopic(
    id: 'report_access',
    title: 'Give someone access to a report',
    about: ['report', 'permission'],
    ask: [
      'cannot see gst reports',
      'report permission',
      'allow accountant to see reports',
      'report missing for user',
      'hide reports from staff',
    ],
    answer: 'Reports need two switches: Reports itself, which opens the '
        'tab, and one for the report or group, such as GST reports or '
        'Staff orders. Both are in Admin → Permission Settings.',
    open: 'admin',
    next: ['permissions_set', 'reports_overview'],
  ),
  HelpTopic(
    id: 'einvoice',
    title: 'E-invoice and IRN',
    about: ['einvoice'],
    ask: [
      'e invoice',
      'irn',
      'generate irn',
      'einvoicing',
      'government invoice portal',
      'qr code from irp',
    ],
    answer: 'E-invoicing isn\'t live in TradeFlow yet, so please don\'t rely '
        'on it for a real IRN. If you need one now, create it on the '
        'government portal and keep the IRN with your invoice.',
    tip: 'E-invoicing applies to B2B sales above a turnover limit. Your '
        'CA can tell you whether it applies to you.',
    next: ['eway', 'invoice_reference', 'gstr1'],
    limited: true,
  ),
  HelpTopic(
    id: 'eway',
    title: 'E-way bill',
    about: ['eway'],
    ask: [
      'eway bill',
      'generate e way bill',
      'transport document',
      'moving goods',
    ],
    answer: 'Real e-way bills can\'t be generated from TradeFlow yet. '
        'Create it on the e-way bill portal and note the number in the '
        'reference fields of the invoice, so it\'s printed with the '
        'bill.',
    open: 'invoices',
    next: ['invoice_reference', 'einvoice'],
    limited: true,
  ),
  HelpTopic(
    id: 'sales_today',
    title: 'See your sales',
    about: ['report', 'dashboard'],
    ask: [
      'todays sales',
      'sales this month',
      'total sales',
      'revenue',
      'turnover',
    ],
    answer: 'The dashboard shows how your sales are doing, less any credit '
        'notes. For the exact figures of a period, open Reports and '
        'set the dates.',
    open: 'dashboard',
    next: ['reports_overview', 'dashboard_edit', 'csv_export'],
  ),
];
