import 'help_topic.dart';

/// Vendors, purchase orders and bills.
/// To add a topic: copy one block, give it a new id and change the text.
const List<HelpTopic> purchaseHelpTopics = [
  HelpTopic(
    id: 'po_free_item',
    title: 'Get an item free on a purchase order',
    about: ['po', 'free', 'bundle'],
    ask: [
      'make an item free in po',
      'free item in purchase order',
      'vendor gives one item free',
      'zero price item in po',
      'scheme item from supplier',
      'buy one get one from vendor',
      'free goods from supplier',
      'free quantity in po',
      'vendor gave extra quantity free',
      'create free po line item',
      'po line with zero price',
    ],
    answer: 'There\'s no direct option to mark one item as free on a '
        'purchase order. There is a workaround though: put it in a '
        'bundle with the item you\'re paying for.',
    steps: [
      'In Catalog add a product and turn on the bundle switch.',
      'Open Bundle items and discount, then add the item you pay '
          'for and the free one.',
      'Tap the Free chip on the free item and save.',
      'Add this bundle to the purchase order.',
      'Check the price on the bundle line. It starts from the cost '
          'of all the items, the free one included, so set it to what '
          'your vendor really charges.',
    ],
    tip: 'When the goods arrive, check that the free item was received '
        'too, so its stock goes up.',
    open: 'catalog',
    next: ['bundle_create', 'po_discount', 'grn_create'],
    limited: true,
  ),
  HelpTopic(
    id: 'po_create',
    title: 'Create a purchase order',
    about: ['po'],
    ask: [
      'create purchase order',
      'order goods from vendor',
      'raise po',
      'new po',
      'order from supplier',
      'place an order with supplier',
      'add line item to po',
      'create po line item',
      'add products to purchase order',
      'purchase order without vendor',
    ],
    answer: 'Purchase orders have their own tab.',
    steps: [
      'Open Purchase Orders and start a new one.',
      'On the Header tab choose the vendor and dates.',
      'On Items add products with quantity, price and tax code.',
      'Use Costs for freight, loading and similar charges.',
      'Check the Summary, save, and Release it when it\'s final.',
    ],
    tip: 'Release locks the order so nobody changes it by accident. '
        'After that you can share the PDF with the vendor.',
    open: 'purchaseOrders',
    next: ['po_release', 'grn_create', 'po_to_bill'],
  ),
  HelpTopic(
    id: 'po_release',
    title: 'Release a purchase order',
    about: ['po', 'release'],
    ask: [
      'release po',
      'approve purchase order',
      'lock po',
      'cannot edit po',
      'po lines locked',
      'approval for purchase order',
      'edit released po',
    ],
    answer: 'Release means the order is final. Its lines are locked and '
        'you can share it with the vendor. That\'s also why you can\'t '
        'edit the lines of a released order.',
    tip: 'There\'s no approval chain with several people. If you want '
        'control, give the right to create or edit purchase orders '
        'only to the person who should release them.',
    open: 'purchaseOrders',
    next: ['po_pdf', 'permissions_set', 'po_delete'],
    limited: true,
  ),
  HelpTopic(
    id: 'po_discount',
    title: 'Discount on a purchase order',
    about: ['po', 'discount'],
    ask: [
      'discount in purchase order',
      'vendor discount',
      'line discount po',
      'cheaper price from supplier',
    ],
    answer: 'Every PO line has its own discount. Your stock cost is then '
        'worked out from the price after that discount.',
    open: 'purchaseOrders',
    next: ['po_free_item', 'cost_price', 'po_costs'],
  ),
  HelpTopic(
    id: 'po_costs',
    title: 'Add freight or other charges to a PO',
    about: ['po', 'cost', 'gl'],
    ask: [
      'add freight to po',
      'transport charges on purchase',
      'loading charges',
      'extra cost in purchase order',
      'assign cost to expense account',
    ],
    answer: 'Use the Costs tab on the purchase order. Each cost can have '
        'its own tax code and can go to stock, to a GL account or to a '
        'sales order.',
    tip: 'GL accounts are kept under Admin. Add a few simple ones '
        'first, such as Freight or Packing.',
    open: 'purchaseOrders',
    next: ['gl_accounts', 'po_create', 'itc_line'],
  ),
  HelpTopic(
    id: 'po_pdf',
    title: 'Send a purchase order to the vendor',
    about: ['po', 'pdf', 'share', 'print'],
    ask: [
      'print purchase order',
      'share po with vendor',
      'po pdf',
      'send po on whatsapp',
      'add note on po',
      'terms text on purchase order',
    ],
    answer: 'Open the order and tap PDF at the top. You see a preview and '
        'can print or share it from there.',
    tip: 'Header text and item text each have a switch that decides '
        'whether they\'re printed, so you can also keep internal notes.',
    open: 'purchaseOrders',
    next: ['po_release', 'po_create'],
  ),
  HelpTopic(
    id: 'po_delete',
    title: 'Delete a purchase order',
    about: ['po', 'delete'],
    ask: [
      'delete purchase order',
      'cancel po',
      'delete po after release',
      'remove po',
      'cannot delete purchase order',
    ],
    answer: 'A draft order is removed for good after a confirmation. Any '
        'other order moves to Deleted, where you can restore it.',
    tip: 'An order with receipts or bills can\'t be deleted. Reverse the '
        'receipts or delete the bills first.',
    open: 'purchaseOrders',
    next: ['grn_reverse', 'restore_deleted'],
  ),
  HelpTopic(
    id: 'po_bundle',
    title: 'Order a bundle on a purchase order',
    about: ['po', 'bundle'],
    ask: [
      'add bundle in po',
      'order combo from vendor',
      'bundle in purchase order',
      'kit purchase',
    ],
    answer: 'Add the bundle to the order like any other item. It\'s priced '
        'at cost, without the customer discount, because that discount '
        'is only for your sales.',
    tip: 'Stock goes to the items inside the bundle. The bundle itself '
        'never holds stock.',
    open: 'purchaseOrders',
    next: ['po_free_item', 'bundle_create', 'cost_price'],
  ),
  HelpTopic(
    id: 'grn_create',
    title: 'Receive goods against a PO',
    about: ['grn', 'po', 'stock'],
    ask: [
      'receive goods',
      'goods receipt',
      'material received',
      'receive goods without seeing prices',
      'goods came before the bill',
      'stock in from purchase order',
      'partial delivery',
      'accept service',
      'vendor delivered less quantity',
      'received only few items from vendor',
      'stock not increasing after purchase order',
      'service receipt',
    ],
    answer: 'Open Goods Receipts, pick the order and enter what actually '
        'arrived. Stock goes up as soon as you save.',
    steps: [
      'Open Goods Receipts.',
      'Choose the purchase order.',
      'Enter the received quantity for each line. It can be less '
          'than ordered.',
      'Save. The rest stays open for the next delivery.',
    ],
    tip: 'People who only receive goods don\'t need to see the order or '
        'its prices. Give them just the Goods Receipts permission.',
    open: 'goodsReceipts',
    next: ['grn_reverse', 'po_to_bill', 'po_reports'],
  ),
  HelpTopic(
    id: 'grn_reverse',
    title: 'Undo a goods receipt',
    about: ['grn', 'delete'],
    ask: [
      'reverse goods receipt',
      'wrong quantity received',
      'delete goods receipt',
      'undo receipt',
      'received by mistake',
      'return goods to vendor',
    ],
    answer: 'Reverse the receipt from Goods Receipts. The stock and the '
        'cost go back out, and the receipt is removed completely.',
    tip: 'If you typed a wrong quantity, enter it again. If the goods '
        'went back to the vendor and are already billed, correct the '
        'purchase bill too, so what you owe stays right.',
    open: 'goodsReceipts',
    next: ['grn_create', 'po_delete'],
  ),
  HelpTopic(
    id: 'po_to_bill',
    title: 'Bill a purchase order',
    about: ['po', 'pbill', 'convert'],
    ask: [
      'create bill from purchase order',
      'bill against po',
      'vendor invoice for po',
      'enter supplier bill for po',
      'flip po to bill',
      'post bill against order',
    ],
    answer: 'There are two ways. From the order itself use Create bill. If '
        'you don\'t have access to purchase orders, use Bill against PO '
        'on the Purchases screen and pick the open line.',
    tip: 'Stock isn\'t added a second time. It already went up when you '
        'received the goods.',
    open: 'purchases',
    next: ['grn_create', 'pbill_create', 'vendor_pay'],
  ),
  HelpTopic(
    id: 'pbill_create',
    title: 'Enter a purchase bill',
    about: ['pbill', 'vendor'],
    ask: [
      'add purchase bill',
      'enter vendor bill',
      'record purchase without po',
      'supplier invoice entry',
      'purchase entry',
      'bought goods',
      'supplier sent the bill',
    ],
    answer: 'Open Purchases and add a bill. Choose the vendor, type their '
        'bill number and add the items. Without a purchase order, '
        'saving the bill puts the items into stock.',
    tip: 'A vendor is always needed. Your own bill number is given '
        'automatically, next to the vendor\'s number.',
    open: 'purchases',
    next: ['vendor_add', 'vendor_pay', 'po_to_bill'],
  ),
  HelpTopic(
    id: 'pbill_delete',
    title: 'Delete a purchase bill',
    about: ['pbill', 'delete'],
    ask: [
      'delete purchase bill',
      'wrong purchase entry',
      'edit purchase bill',
      'remove vendor bill',
    ],
    answer: 'Open the bill to edit or delete it. A deleted bill moves to '
        'Deleted and can be restored. Stock and the vendor\'s balance '
        'are corrected either way.',
    open: 'purchases',
    next: ['restore_deleted', 'pbill_create'],
  ),
  HelpTopic(
    id: 'vendor_add',
    title: 'Add a vendor',
    about: ['vendor'],
    ask: [
      'add vendor',
      'new supplier',
      'create supplier',
      'vendor gstin',
    ],
    answer: 'Open Vendors and tap the add button. Fill in the name, GSTIN '
        'and state. While entering a purchase bill you can also jump '
        'there and come back.',
    open: 'vendors',
    next: ['vendor_pay', 'pbill_create', 'master_codes'],
  ),
  HelpTopic(
    id: 'vendor_pay',
    title: 'Pay a vendor and see what you owe',
    about: ['vendor', 'payment', 'outstanding'],
    ask: [
      'pay vendor',
      'record payment to supplier',
      'vendor outstanding',
      'how much do i owe',
      'payables',
      'vendor ledger',
      'supplier statement',
      'supplier balance',
    ],
    answer: 'Open the vendor. You\'ll see what you owe, the ledger with all '
        'bills and payments, and you can record a payment there. The '
        'dashboard has a card with your total payables.',
    open: 'vendors',
    next: ['pbill_create', 'po_reports'],
  ),
  HelpTopic(
    id: 'cost_price',
    title: 'How cost price is worked out',
    about: ['cost', 'product'],
    ask: [
      'cost price',
      'moving average',
      'how is cost calculated',
      'purchase price changed',
      'cost price wrong',
      'average cost',
      'profit margin on product',
    ],
    answer: 'Cost price is a moving average. Each time stock comes in, '
        'TradeFlow mixes the value of what you had with the value of '
        'what arrived. For example, 10 pieces at 100 plus 10 pieces at '
        '120 gives a cost of 110.',
    tip: 'Sales never change the cost. If you can\'t claim the GST, that '
        'GST is added to the cost. Not everyone can see cost price; it '
        'depends on the role.',
    open: 'catalog',
    next: ['itc_line', 'permissions_set', 'stock_adjust'],
  ),
  HelpTopic(
    id: 'itc_line',
    title: 'GST credit on purchases',
    about: ['itc', 'pbill', 'po'],
    ask: [
      'input tax credit on purchase',
      'can not claim gst on purchase',
      'blocked credit',
      'itc on po line',
      'non deductible gst',
      'deductible',
    ],
    answer: 'Each purchase order line can be marked as claimable or not '
        'claimable. GST you can\'t claim is added to the item\'s cost '
        'and left out of the ITC and GSTR-3B figures.',
    tip: 'Whether a purchase qualifies is a tax question, so check with '
        'your CA if you\'re not sure.',
    open: 'purchaseOrders',
    next: ['gstr3b', 'itc_business', 'cost_price'],
  ),
  HelpTopic(
    id: 'gl_accounts',
    title: 'GL accounts',
    about: ['gl'],
    ask: [
      'gl accounts',
      'expense accounts',
      'create ledger account',
      'chart of accounts',
    ],
    answer: 'GL accounts are under Admin. Each has a code, a name and a '
        'type. You use them on purchase orders for things that don\'t '
        'go into stock, like freight or repairs.',
    tip: 'This is a simple list for sorting purchases, not a full '
        'accounting ledger.',
    open: 'admin',
    next: ['po_costs'],
  ),
  HelpTopic(
    id: 'expenses',
    title: 'Record rent and other expenses',
    about: ['expense', 'pbill'],
    ask: [
      'record expenses',
      'rent',
      'electricity bill',
      'office expense',
      'salary',
      'petty cash',
    ],
    answer: 'There\'s no separate expense book. For rent, electricity or '
        'repairs you can add the payee as a vendor and enter a '
        'purchase bill with a service item. You then see what\'s due '
        'and what\'s paid.',
    tip: 'Salaries don\'t belong here. Keep those with your CA or in '
        'payroll software.',
    open: 'purchases',
    next: ['pbill_create', 'service_add', 'vendor_pay'],
    limited: true,
  ),
];
