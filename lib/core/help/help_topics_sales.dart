import 'help_topic.dart';

/// Sales, customers and payments.
/// To add a topic: copy one block, give it a new id and change the text.
const List<HelpTopic> salesHelpTopics = [
  HelpTopic(
    id: 'invoice_create',
    title: 'Create an invoice',
    about: ['invoice'],
    ask: [
      'how do i create an invoice',
      'make a new bill',
      'bill a customer',
      'new sale',
      'sell something',
      'start billing',
      'raise tax invoice',
    ],
    answer: 'You make invoices from the Invoices tab.',
    steps: [
      'Open Invoices and start a new invoice.',
      'Pick the customer, or leave it as a walk-in sale.',
      'Add items by name, code, short code or barcode.',
      'Check quantity, price, discount and tax.',
      'Tap SAVE, or SAVE & RECORD PAYMENT if the customer is '
          'paying now.',
    ],
    tip: 'On phones the second button reads SAVE & PAY.',
    open: 'invoices',
    next: ['payment_part', 'invoice_draft', 'invoice_print'],
  ),
  HelpTopic(
    id: 'invoice_walkin',
    title: 'Bill a walk-in customer',
    about: ['invoice', 'customer'],
    ask: [
      'walk in customer',
      'cash sale without customer',
      'bill without customer name',
      'customer has no gstin',
      'unregistered customer',
      'customer state blank',
    ],
    answer: 'You don\'t need a saved customer. Leave the customer as '
        'walk-in and carry on. If no state is given, TradeFlow uses '
        'your own state, so the bill gets CGST and SGST.',
    open: 'invoices',
    next: ['invoice_create', 'gst_split', 'customer_add'],
  ),
  HelpTopic(
    id: 'invoice_draft',
    title: 'Save an invoice as a draft',
    about: ['invoice', 'draft'],
    ask: [
      'save invoice as draft',
      'draft invoice number',
      'finish the bill later',
      'finalise draft invoice',
      'convert draft to final invoice',
      'edit a draft invoice',
    ],
    answer: 'A draft gets a temporary DRAFT number, so it never uses up '
        'one of your real invoice numbers.',
    steps: [
      'Open the draft from Invoices and change whatever you need.',
      'SAVE DRAFT keeps it as a draft.',
      'SAVE AS INVOICE (FINAL on phones) or SAVE & PAY gives it '
          'the real invoice number.',
    ],
    tip: 'Drafts can be deleted for good. Issued invoices can\'t.',
    open: 'invoices',
    next: ['invoice_delete', 'invoice_edit', 'number_ranges'],
  ),
  HelpTopic(
    id: 'invoice_edit',
    title: 'Correct an issued invoice',
    about: ['invoice'],
    ask: [
      'edit invoice after saving',
      'change a final invoice',
      'wrong amount on invoice',
      'mistake in bill',
      'modify issued invoice',
      'wrong customer on invoice',
      'change date of invoice',
      'fix wrong invoice',
    ],
    answer: 'An issued invoice isn\'t meant to be changed, because its '
        'number is part of your GST record. The clean way to fix it is '
        'a credit note.',
    steps: [
      'Open the wrong invoice.',
      'Create a credit note for the wrong items or for the full '
          'amount.',
      'Make a new invoice with the right details.',
    ],
    tip: 'Next time you\'re unsure about a bill, save it as a draft '
        'first. Drafts can be edited freely.',
    open: 'invoices',
    next: ['credit_note', 'invoice_draft', 'invoice_cancel'],
    limited: true,
  ),
  HelpTopic(
    id: 'invoice_delete',
    title: 'Delete an invoice',
    about: ['invoice', 'delete'],
    ask: [
      'delete invoice',
      'remove a bill',
      'delete draft invoice',
      'get rid of an invoice',
    ],
    answer: 'It depends on whether it\'s still a draft. A draft is removed '
        'for good after a confirmation. An issued invoice moves to the '
        'Deleted tab, and you can restore it from there.',
    steps: [
      'Open Invoices.',
      'Tap the ⋮ menu on the invoice.',
      'Choose Delete and confirm.',
    ],
    tip: 'Invoices that have payments or credit notes can\'t be deleted, '
        'and neither can documents that were already converted. '
        'Deleting gives the stock back.',
    open: 'invoices',
    next: ['restore_deleted', 'invoice_cancel', 'credit_note'],
  ),
  HelpTopic(
    id: 'restore_deleted',
    title: 'Restore something deleted',
    about: ['delete', 'restore'],
    ask: [
      'restore deleted invoice',
      'undo delete',
      'i deleted by mistake',
      'recover deleted document',
      'where are deleted documents',
      'deleted tab',
      'bring back deleted bill',
      'get back deleted order',
    ],
    answer: 'Nothing to worry about. Deleted invoices, orders and purchase '
        'bills are kept in a Deleted section on the same screen.',
    steps: [
      'Open the screen the document belongs to.',
      'Switch to Deleted.',
      'Open the ⋮ menu or the document and choose Restore.',
    ],
    tip: 'The exception is a draft: that one is removed for good, so '
        'you\'d have to enter it again. Restoring also puts stock and '
        'balances back the way they were.',
    next: ['invoice_delete', 'po_delete', 'pbill_delete'],
  ),
  HelpTopic(
    id: 'invoice_cancel',
    title: 'Cancel an invoice',
    about: ['invoice', 'cancel'],
    ask: [
      'cancel invoice',
      'void a bill',
      'difference between cancel and delete invoice',
      'stock after cancelling invoice',
    ],
    answer: 'Cancelling keeps the invoice and its number but takes it out '
        'of your reports. It does not put the stock back.',
    tip: 'If the goods came back, use a credit note with the reason '
        'Sales return. That one does return the stock.',
    open: 'invoices',
    next: ['credit_note', 'invoice_delete', 'stock_adjust'],
    limited: true,
  ),
  HelpTopic(
    id: 'credit_note',
    title: 'Make a credit note',
    about: ['creditnote', 'invoice', 'return'],
    ask: [
      'create credit note',
      'customer returned goods',
      'sales return',
      'refund a customer',
      'give money back',
      'partial return',
      'return an item',
      'reverse an invoice',
    ],
    answer: 'Use a credit note. It\'s linked to the original invoice, '
        'reduces what the customer owes and is included in your GST '
        'reports.',
    steps: [
      'Open the invoice the customer is returning against.',
      'Choose credit note and set the quantity for each returned item.',
      'Pick the reason and save.',
    ],
    tip: 'Stock goes back up only when the reason is Sales return. For '
        'a price correction or a discount, stock stays as it is.',
    open: 'invoices',
    next: ['invoice_edit', 'customer_outstanding', 'gstr1'],
  ),
  HelpTopic(
    id: 'payment_record',
    title: 'Record a payment',
    about: ['payment', 'invoice'],
    ask: [
      'record payment',
      'customer paid',
      'receive money',
      'mark invoice as paid',
      'add receipt',
      'payment collected',
      'payment by cheque card bank transfer',
    ],
    answer: 'You can record it from the invoice or from the customer.',
    steps: [
      'Open the customer and tap Payment, then pick the unpaid '
          'invoice. Or open the invoice directly.',
      'Enter the amount and choose cash, UPI, bank, card or cheque.',
      'Save. The customer\'s balance updates by itself.',
    ],
    open: 'customers',
    next: ['payment_part', 'upi_qr', 'customer_outstanding'],
  ),
  HelpTopic(
    id: 'payment_part',
    title: 'Take a part payment',
    about: ['payment', 'invoice', 'partial'],
    ask: [
      'part payment',
      'partial payment',
      'customer paid half',
      'advance against invoice',
      'take advance from customer',
      'customer gave half the money',
      'pay in instalments',
      'remaining balance later',
      'split payment cash and upi',
    ],
    answer: 'Yes, part payments are fine. Type the amount you actually '
        'received and the rest stays as outstanding.',
    steps: [
      'On the invoice screen tap SAVE & RECORD PAYMENT (SAVE & PAY '
          'on phones).',
      'Change the amount to what the customer is paying now.',
      'Choose the method and save.',
    ],
    tip: 'For half cash and half UPI, record two payments, one for each '
        'method.',
    open: 'invoices',
    next: ['upi_qr', 'payment_record', 'customer_outstanding'],
  ),
  HelpTopic(
    id: 'upi_qr',
    title: 'Collect by UPI QR',
    about: ['upi', 'payment', 'qr'],
    ask: [
      'upi qr code',
      'show qr for payment',
      'google pay phonepe paytm',
      'scan and pay',
      'qr on invoice',
      'payment received automatically upi',
      'set upi id',
    ],
    answer: 'TradeFlow shows a UPI QR for exactly the amount typed on the '
        'Record Payment screen, and it can print one on the bill for '
        'the balance due. Your UPI ID has to be filled in under '
        'Business settings first.',
    tip: 'The app can\'t see whether the money arrived. Check your UPI '
        'app or bank, then save the payment.',
    open: 'invoices',
    next: ['payment_record', 'receipt_designer', 'business_settings'],
  ),
  HelpTopic(
    id: 'invoice_discount',
    title: 'Give a discount',
    about: ['invoice', 'discount'],
    ask: [
      'give discount on bill',
      'discount per item',
      'reduce price',
      'percentage off',
      'special price for customer',
      'offer price',
    ],
    answer: 'Each invoice line has its own discount field, and you can '
        'also change the price on the line. The tax is worked out '
        'again for you.',
    tip: 'If you always sell some items together at a lower price, make '
        'them a bundle with a discount %. You then add one item and '
        'the discount is already in.',
    open: 'invoices',
    next: ['bundle_create', 'invoice_free_item', 'bogo'],
  ),
  HelpTopic(
    id: 'invoice_free_item',
    title: 'Give an item free on an invoice',
    about: ['invoice', 'free', 'bundle'],
    ask: [
      'give free item to customer',
      'free item in invoice',
      'free gift with purchase',
      'zero price item on bill',
      'make product price zero',
      'free gift on big orders',
      'complimentary item',
      'sample item free',
      'make product free',
    ],
    answer: 'The neat way is a bundle. Put the item you charge for and the '
        'free one in the same bundle, and mark the second one as Free.',
    steps: [
      'In Catalog add a product and turn on the bundle switch.',
      'Open Bundle items and discount and add both items.',
      'Tap the Free chip on the free item.',
      'Under GST on this bundle choose Buy one get one, then add '
          'the bundle to the invoice.',
    ],
    tip: 'The free item goes on the bill at zero value and its stock '
        'still goes down, so your inventory stays right.',
    open: 'catalog',
    next: ['bogo', 'bundle_gst', 'bundle_hide_items'],
  ),
  HelpTopic(
    id: 'quotation',
    title: 'Make a quotation, proforma or estimate',
    about: ['quotation'],
    ask: [
      'create quotation',
      'make a quote',
      'send estimate',
      'proforma invoice',
      'price quote for customer',
      'difference between quotation proforma estimate',
    ],
    answer: 'They work like an invoice, you just choose a different '
        'document type. They don\'t touch stock, balances or GST '
        'reports.',
    steps: [
      'Open Invoices and start a new document.',
      'Choose quotation, proforma or estimate as the type.',
      'Add the customer and items, then save and share it.',
    ],
    open: 'invoices',
    next: ['quotation_convert', 'invoice_share', 'so_create'],
  ),
  HelpTopic(
    id: 'quotation_convert',
    title: 'Turn a quotation into an invoice',
    about: ['quotation', 'invoice', 'convert'],
    ask: [
      'convert quotation to invoice',
      'customer accepted quote',
      'convert estimate to bill',
      'proforma to tax invoice',
      'quote to invoice',
      'customer said yes to the quotation',
      'make proforma final',
    ],
    answer: 'Once the customer agrees, you don\'t have to type it again.',
    steps: [
      'In Invoices tap ⋮ on the quotation and choose Convert to '
          'invoice. The same button is on the detail screen.',
      'Choose Draft invoice if you still want to change something, '
          'or Invoice to give it a real number now.',
    ],
    tip: 'The original quotation stays where it is and is linked to the '
        'new invoice.',
    open: 'invoices',
    next: ['invoice_draft', 'quotation', 'so_invoice'],
  ),
  HelpTopic(
    id: 'invoice_share',
    title: 'Send an invoice to a customer',
    about: ['invoice', 'share'],
    ask: [
      'send invoice on whatsapp',
      'share bill pdf',
      'email invoice to customer',
      'download invoice pdf',
    ],
    answer: 'Open the invoice and use share. It creates the PDF there and '
        'then, and you can send it through WhatsApp, email or any '
        'other app on your device.',
    open: 'invoices',
    next: ['invoice_print', 'payment_reminder', 'design_change'],
  ),
  HelpTopic(
    id: 'invoice_print',
    title: 'Print an invoice',
    about: ['invoice', 'print'],
    ask: [
      'print invoice',
      'print bill on thermal printer',
      'a4 print',
      'dot matrix print',
      'reprint old invoice',
    ],
    answer: 'Open the invoice and tap print. TradeFlow supports A4 '
        '(laser), 58 and 80 mm thermal receipts and dot matrix.',
    tip: 'Your default format is set in Admin. Old invoices keep the '
        'design they were made with, even if you change the design '
        'later.',
    open: 'invoices',
    next: ['printer_setup', 'design_change', 'invoice_share'],
  ),
  HelpTopic(
    id: 'barcode_scan',
    title: 'Scan a barcode',
    about: ['barcode', 'product'],
    ask: [
      'scan barcode',
      'barcode billing',
      'use camera to add items',
      'barcode not scanning',
      'scan mode',
    ],
    answer: 'On phones and tablets you can scan items straight into an '
        'invoice with the camera. The barcode has to be saved on the '
        'product first.',
    tip: 'Camera scanning isn\'t available on desktop. There you can '
        'search by name, code or short code.',
    open: 'catalog',
    next: ['product_add', 'short_code', 'product_search'],
  ),
  HelpTopic(
    id: 'round_off',
    title: 'Round off the bill',
    about: ['invoice', 'roundoff'],
    ask: [
      'round off total',
      'round bill to nearest rupee',
      'remove paise',
      'decimal in total',
      'rounding setting',
    ],
    answer: 'Round-off is a setting for the whole business. You can switch '
        'it off or round to 10 paise, 50 paise or 1 rupee, and the '
        'difference shows as its own line on the bill.',
    open: 'admin',
    next: ['business_settings', 'invoice_print'],
  ),
  HelpTopic(
    id: 'invoice_missing_number',
    title: 'Gap in invoice numbers',
    about: ['invoice', 'numberrange'],
    ask: [
      'invoice number skipped',
      'missing invoice number',
      'gap in numbering',
      'why invoice number jumped',
      'same invoice number twice',
    ],
    answer: 'Issued numbers are never reused, so a deleted or cancelled '
        'invoice still keeps its number. That\'s on purpose, since GST '
        'needs a continuous record. Drafts use their own DRAFT numbers '
        'and don\'t leave gaps.',
    tip: 'Look in the Deleted tab and among the cancelled invoices. The '
        'missing number is usually there.',
    open: 'invoices',
    next: ['number_ranges', 'invoice_draft', 'restore_deleted'],
  ),
  HelpTopic(
    id: 'so_create',
    title: 'Create a sales order',
    about: ['so_doc'],
    ask: [
      'create sales order',
      'customer order',
      'confirmed order',
      'advance order',
      'order to deliver later',
    ],
    answer: 'Use a sales order when the customer has confirmed but you\'ll '
        'deliver or bill later. It doesn\'t touch stock or GST until '
        'you invoice it.',
    steps: [
      'Open Sales Orders and start a new one.',
      'Pick the customer and add the items.',
      'Save. The order stays open until everything is invoiced.',
    ],
    open: 'salesOrders',
    next: ['so_invoice', 'so_to_po', 'so_reports'],
  ),
  HelpTopic(
    id: 'so_invoice',
    title: 'Invoice a sales order',
    about: ['so_doc', 'invoice', 'convert'],
    ask: [
      'convert sales order to invoice',
      'bill part of a sales order',
      'partial invoicing',
      'deliver in parts',
      'invoice against sales order',
    ],
    answer: 'Open the sales order and create the invoice from it. You can '
        'bill only part of the quantity; each line shows how much was '
        'ordered and how much is already invoiced.',
    tip: 'If you cancel an invoice made from a sales order, the '
        'quantity doesn\'t go back to the order by itself.',
    open: 'salesOrders',
    next: ['so_create', 'so_reports', 'invoice_cancel'],
  ),
  HelpTopic(
    id: 'so_to_po',
    title: 'Order goods for a sales order',
    about: ['so_doc', 'po'],
    ask: [
      'purchase order from sales order',
      'buy items for a customer order',
      'link sales order and purchase order',
      'order stock for customer order',
    ],
    answer: 'You can go either way: make a purchase order from the sales '
        'order, or open a purchase order and add lines from a sales '
        'order. The line stays linked, so you can see what was bought '
        'for whom.',
    open: 'salesOrders',
    next: ['po_create', 'grn_create', 'so_invoice'],
  ),
  HelpTopic(
    id: 'so_delete',
    title: 'Delete a sales order',
    about: ['so_doc', 'delete'],
    ask: [
      'delete sales order',
      'remove customer order',
      'cancel sales order',
    ],
    answer: 'Tap ⋮ on the sales order and choose Delete. It moves to the '
        'Deleted section and can be restored.',
    tip: 'An order that\'s already invoiced, or already on a purchase '
        'order, can\'t be deleted.',
    open: 'salesOrders',
    next: ['restore_deleted', 'so_create'],
  ),
  HelpTopic(
    id: 'customer_add',
    title: 'Add a customer',
    about: ['customer'],
    ask: [
      'add customer',
      'new customer',
      'save client details',
      'create party',
      'save customer phone number',
    ],
    answer: 'Open Customers and tap the add button. Name is the main '
        'thing; phone, GSTIN, state and credit limit can be filled in '
        'now or later.',
    tip: 'Get the state right. It decides whether the bill has CGST and '
        'SGST or IGST. The customer code is given automatically unless '
        'you chose manual codes.',
    open: 'customers',
    next: ['customer_credit', 'master_codes', 'customer_ledger'],
  ),
  HelpTopic(
    id: 'customer_credit',
    title: 'Set a credit limit',
    about: ['customer', 'credit'],
    ask: [
      'customer credit limit',
      'limit how much customer can owe',
      'available credit',
      'udhaar limit',
      'block customer on credit',
    ],
    answer: 'Edit the customer and fill in the credit limit. Their page '
        'then shows the limit, what they owe and how much credit is '
        'left.',
    tip: 'Not everyone can see this field. The owner decides which '
        'roles see or change credit limits.',
    open: 'customers',
    next: ['customer_outstanding', 'permissions_set', 'customer_ledger'],
  ),
  HelpTopic(
    id: 'customer_outstanding',
    title: 'See what a customer owes',
    about: ['customer', 'outstanding'],
    ask: [
      'customer balance',
      'outstanding amount',
      'how much customer owes',
      'pending payment from customer',
      'who has not paid',
      'overdue customers',
      'udhaar list',
      'receivables',
      'outstanding looks wrong',
    ],
    answer: 'Open the customer to see the outstanding amount. It\'s the '
        'total of their unpaid invoices less credit notes, and it\'s '
        'updated every time you save an invoice or payment.',
    tip: 'Quotations, sales orders, KOTs and cancelled bills are never '
        'counted.',
    open: 'customers',
    next: ['payment_reminder', 'customer_ledger', 'payment_record'],
  ),
  HelpTopic(
    id: 'customer_ledger',
    title: 'Customer ledger',
    about: ['customer', 'ledger'],
    ask: [
      'customer ledger',
      'customer statement',
      'account statement',
      'customer transaction history',
      'old bills of a customer',
    ],
    answer: 'Open the customer and go to the ledger. It lists tax '
        'invoices, credit notes and payments in order, so you can go '
        'through it with the customer.',
    open: 'customers',
    next: ['customer_outstanding', 'payment_reminder'],
  ),
  HelpTopic(
    id: 'payment_reminder',
    title: 'Remind a customer to pay',
    about: ['reminder', 'payment', 'customer'],
    ask: [
      'send payment reminder',
      'whatsapp reminder',
      'remind customer about due',
      'automatic reminder',
      'email reminder',
      'follow up for payment',
    ],
    answer: 'Open the customer and share a reminder on WhatsApp. TradeFlow '
        'writes the message; you press send. Automatic reminders by '
        'email aren\'t available yet.',
    tip: 'Sort out the largest balances first. The overdue list on the '
        'dashboard is a quick place to start.',
    open: 'customers',
    next: ['customer_outstanding', 'customer_ledger', 'upi_qr'],
    limited: true,
  ),
  HelpTopic(
    id: 'customer_delete',
    title: 'Remove a customer or vendor',
    about: ['customer', 'vendor', 'delete'],
    ask: [
      'delete customer',
      'remove vendor',
      'delete supplier',
      'archive customer',
      'duplicate customer',
    ],
    answer: 'If your role allows it, the option is on the customer or '
        'vendor itself. Someone who already has invoices or bills '
        'should stay, because those documents still point to them.',
    tip: 'For a duplicate, keep the one with the history and use only '
        'that from now on.',
    open: 'customers',
    next: ['customer_add', 'vendor_add', 'permissions_set'],
  ),
  HelpTopic(
    id: 'invoice_reference',
    title: 'Add PO number, transport or delivery details',
    about: ['invoice', 'reference'],
    ask: [
      'add buyer order number on invoice',
      'delivery note number',
      'dispatch details',
      'vehicle or transport details',
      'terms of delivery',
      'reference number on bill',
      'extra fields on invoice',
    ],
    answer: 'Invoices have reference fields for that: delivery note, '
        'buyer\'s order number and date, dispatch document, dispatched '
        'through, destination, terms of delivery and mode of payment. '
        'Fill in what you need and it prints on the bill.',
    open: 'invoices',
    next: ['invoice_print', 'design_change'],
  ),
  HelpTopic(
    id: 'payment_wrong',
    title: 'Correct a payment',
    about: ['payment', 'change'],
    ask: [
      'undo payment',
      'delete payment',
      'wrong payment amount',
      'payment entered twice',
      'edit payment',
      'payment on wrong invoice',
    ],
    answer: 'I don\'t have steps for changing a payment that\'s already '
        'saved. Please don\'t enter a second one to balance it out, '
        'because the customer\'s ledger gets confusing.',
    tip: 'Note the invoice number, what was entered and what it should '
        'be, and ask your owner, admin or TradeFlow support to correct '
        'it.',
    open: 'invoices',
    next: ['payment_record', 'customer_ledger'],
    limited: true,
  ),
];
