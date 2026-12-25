import 'help_topic.dart';

/// Products, bundles and stock.
/// To add a topic: copy one block, give it a new id and change the text.
const List<HelpTopic> catalogHelpTopics = [
  HelpTopic(
    id: 'product_add',
    title: 'Add a product',
    about: ['product'],
    ask: [
      'add product',
      'new item',
      'create item in catalog',
      'add dish',
      'add menu item',
      'product price',
      'add goods',
    ],
    answer: 'Products live in the Catalog.',
    steps: [
      'Open Catalog and tap the add button.',
      'Enter the name and selling price.',
      'Choose Goods or Service.',
      'Add the HSN/SAC and tax code if you know them, plus '
          'barcode, short code or photo.',
      'Save.',
    ],
    tip: 'Tax code and SKU are optional. You can still set the tax '
        'while billing.',
    open: 'catalog',
    next: ['service_add', 'tax_inclusive', 'bundle_create'],
  ),
  HelpTopic(
    id: 'service_add',
    title: 'Sell a service',
    about: ['service', 'product'],
    ask: [
      'add service',
      'bill for service',
      'item without stock',
      'labour charge',
      'repair charge',
      'consultation',
      'do not track stock for item',
      'sell without stock',
    ],
    answer: 'Add it in Catalog and choose Service instead of Goods. '
        'Services never hold stock, so you can sell them without any '
        'quantity in hand. For goods you don\'t want to count, switch '
        'off inventory tracking on the product.',
    open: 'catalog',
    next: ['product_add', 'stock_adjust'],
  ),
  HelpTopic(
    id: 'product_edit',
    title: 'Change or remove a product',
    about: ['product'],
    ask: [
      'edit product',
      'change price of product',
      'increase price',
      'update selling price',
      'delete product',
      'archive item',
      'discontinue item',
    ],
    answer: 'Open the product in Catalog and edit it. A new price applies '
        'to new bills only; old invoices keep the price they were made '
        'with.',
    tip: 'The product code can\'t be changed once it\'s saved. Everything '
        'else can.',
    open: 'catalog',
    next: ['product_add', 'tax_inclusive'],
  ),
  HelpTopic(
    id: 'product_search',
    title: 'Find a product quickly',
    about: ['product', 'search'],
    ask: [
      'search product',
      'find item',
      'filter catalog',
      'category filter',
      'cannot find product',
      'product not showing',
    ],
    answer: 'Search works on name, code, short code, SKU and barcode. In '
        'Catalog you can also filter by Goods, Services or category.',
    tip: 'Not in Inventory? Services, bundles and untracked items are '
        'hidden there on purpose. Look in Catalog.',
    open: 'catalog',
    next: ['short_code', 'barcode_scan'],
  ),
  HelpTopic(
    id: 'short_code',
    title: 'Use short codes',
    about: ['shortcode', 'product'],
    ask: [
      'short code',
      'quick code for item',
      'fast billing',
      'item code for menu',
      'type number to add dish',
    ],
    answer: 'Give a product a short code, like 12 or CT, and type that in '
        'the item search while billing. It\'s much faster than typing '
        'names, especially with a long menu.',
    open: 'catalog',
    next: ['product_search', 'kot_create'],
  ),
  HelpTopic(
    id: 'master_codes',
    title: 'Customer, vendor and product codes',
    about: ['code', 'customer', 'vendor', 'product'],
    ask: [
      'customer code',
      'product code',
      'vendor code',
      'sku',
      'change product code',
      'automatic code',
      'manual code',
      'difference between sku and code',
      'duplicate sku',
    ],
    answer: 'Every customer, vendor and product has its own code, up to 15 '
        'characters, like CUST00042. You choose automatic or manual '
        'codes in Admin → Number Ranges.',
    tip: 'A saved code can\'t be changed, and automatic or manual is '
        'fixed after the first one is saved. SKU is separate: it\'s '
        'optional and may repeat.',
    open: 'admin',
    next: ['number_ranges', 'product_add'],
  ),
  HelpTopic(
    id: 'tax_inclusive',
    title: 'Price including GST',
    about: ['price', 'gst', 'product'],
    ask: [
      'price including tax',
      'tax inclusive price',
      'mrp with gst',
      'exclusive of gst',
      'price already has gst',
    ],
    answer: 'Turn on the tax-inclusive switch on the product. The price '
        'you type is then the final price, and TradeFlow works the GST '
        'out backwards. At 18%, a price of 118 is 100 plus 18 GST.',
    tip: 'You can also ask me to work one out, for example: GST on 1180 '
        'at 18% inclusive.',
    open: 'catalog',
    next: ['gst_split', 'product_add'],
  ),
  HelpTopic(
    id: 'tax_code',
    title: 'Tax codes and GST rates',
    about: ['taxcode', 'gst', 'product'],
    ask: [
      'tax code',
      'set gst rate',
      'change tax rate',
      'tax configuration',
      'product without tax',
      'gst percentage of item',
      'item taxable at 5 percent',
      'items with different gst rates on one bill',
    ],
    answer: 'Tax codes are kept in Admin under tax configuration, and you '
        'pick one on each product. It\'s optional: leave it blank and '
        'set the tax while billing.',
    tip: 'The rate is one combined figure, such as 18%. The split into '
        'CGST and SGST or IGST is done for you.',
    open: 'admin',
    next: ['gst_split', 'hsn', 'product_add'],
  ),
  HelpTopic(
    id: 'product_photo',
    title: 'Add a product photo',
    about: ['photo', 'product'],
    ask: [
      'product image',
      'upload photo',
      'add picture',
      'image not uploading',
      'storage full',
    ],
    answer: 'Edit the product and add the photo there. If the upload is '
        'refused, your business has probably used up its storage.',
    open: 'catalog',
    next: ['product_add'],
  ),
  HelpTopic(
    id: 'bundle_create',
    title: 'Create a bundle or combo',
    about: ['bundle', 'product'],
    ask: [
      'create bundle',
      'make combo',
      'combo offer',
      'meal deal',
      'kit of products',
      'sell items together',
      'package of items',
      'thali',
      'gift hamper',
      'recipe or bill of material',
    ],
    answer: 'A bundle is one product made of several items, sold at one price.',
    steps: [
      'In Catalog add a product and turn on the bundle switch.',
      'Open Bundle items and discount.',
      'Add the items with their quantities. Tap Free on anything '
          'you give away.',
      'Set a discount % if the combo is cheaper than its parts.',
      'Choose the GST method and save.',
    ],
    tip: 'The bundle has no stock of its own. Selling it reduces the '
        'stock of the items inside.',
    open: 'catalog',
    next: ['bundle_gst', 'bogo', 'bundle_hide_items'],
  ),
  HelpTopic(
    id: 'bogo',
    title: 'Run a buy one get one offer',
    about: ['bundle', 'free'],
    ask: [
      'buy one get one',
      'bogo offer',
      'buy 2 get 1 free',
      '1+1 offer',
      'festival offer',
      'promotional offer',
    ],
    answer: 'Make it a bundle with both items, mark one as Free and choose '
        'the Buy one get one method under GST on this bundle. For buy '
        '2 get 1, put quantity 2 on the paid item.',
    tip: 'The full price is taxed at the rate of the item you charge '
        'for. Ask your CA to confirm it for your offer.',
    open: 'catalog',
    next: ['bundle_create', 'bundle_gst', 'invoice_free_item'],
  ),
  HelpTopic(
    id: 'bundle_gst',
    title: 'GST on a bundle',
    about: ['bundle', 'gst'],
    ask: [
      'gst on combo',
      'tax on bundle',
      'bundle items with different tax rates',
      'composite supply',
      'mixed supply',
      'which gst rate for combo',
    ],
    answer: 'You choose the method on each bundle: the main item\'s rate, '
        'the highest rate in the combo, buy one get one, or your own '
        'rate and HSN. The screen shows a preview of the bill line.',
    tip: 'Which method is right depends on what you\'re selling, so have '
        'your CA confirm it.',
    open: 'catalog',
    next: ['bundle_create', 'bogo', 'tax_code'],
  ),
  HelpTopic(
    id: 'bundle_hide_items',
    title: 'Hide bundle items on the bill',
    about: ['bundle', 'print'],
    ask: [
      'hide items inside combo on bill',
      'do not print bundle items',
      'show only combo name',
      'zero value lines on invoice',
      'items showing zero on bill',
    ],
    answer: 'In the print settings, on the Printer tab, switch off Show '
        'bundle items on the bill. Only the bundle line is printed '
        'then.',
    tip: 'Zero next to the items isn\'t a mistake. The whole price is on '
        'the bundle line.',
    open: 'admin',
    next: ['design_change', 'bundle_create'],
  ),
  HelpTopic(
    id: 'bundle_qty',
    title: 'Sell more than one bundle',
    about: ['bundle', 'quantity'],
    ask: [
      'sell two combos',
      'change bundle quantity',
      'bundle quantity wrong',
      'increase combo quantity',
    ],
    answer: 'Add the bundle again for each one you sell. If you only '
        'change the quantity on the bundle line, the items below it '
        'don\'t follow, and your stock would be off.',
    open: 'invoices',
    next: ['bundle_create', 'stock_adjust'],
    limited: true,
  ),
  HelpTopic(
    id: 'stock_adjust',
    title: 'Add or correct stock',
    about: ['stock', 'product'],
    ask: [
      'add stock',
      'update stock',
      'adjust inventory',
      'opening stock',
      'stock is wrong',
      'damaged goods',
      'stock correction',
      'physical count',
      'reduce stock',
      'wastage',
    ],
    answer: 'Open Inventory, tap the product and update the stock there. '
        'You can add or reduce, and decimals like 0.5 are fine.',
    tip: 'Goods you buy are better entered as a purchase bill or goods '
        'receipt, so the cost price stays right as well.',
    open: 'inventory',
    next: ['stock_decimal', 'stock_low', 'cost_price'],
  ),
  HelpTopic(
    id: 'stock_low',
    title: 'Low stock alerts',
    about: ['stock', 'alert'],
    ask: [
      'low stock alert',
      'out of stock',
      'reorder level',
      'when to buy again',
      'which items are finished',
    ],
    answer: 'Inventory marks products that are low or out of stock, and '
        'the dashboard shows them too, so you can see what to reorder.',
    open: 'inventory',
    next: ['po_create', 'stock_adjust'],
  ),
  HelpTopic(
    id: 'stock_decimal',
    title: 'Sell in decimals or by weight',
    about: ['stock', 'quantity', 'unit'],
    ask: [
      'sell half kg',
      'decimal quantity',
      'sell by weight',
      '0.5 kg',
      'loose items',
      'sell in litres',
      'sell in grams',
    ],
    answer: 'Decimals work in both billing and stock, up to three places. '
        'For 250 grams of something priced per kg, enter 0.25.',
    open: 'invoices',
    next: ['stock_adjust', 'product_add'],
  ),
  HelpTopic(
    id: 'stock_service_blocked',
    title: 'Why an item has no stock',
    about: ['stock', 'service', 'bundle'],
    ask: [
      'cannot update stock',
      'stock always zero',
      'item not in inventory',
      'stock update refused',
      'service stock zero',
      'bundle stock zero',
    ],
    answer: 'Services, bundles and products with tracking switched off '
        'never hold stock, so they\'re hidden in Inventory and their '
        'stock stays at zero. If it should be counted, make it Goods '
        'and switch tracking on.',
    open: 'catalog',
    next: ['service_add', 'bundle_create', 'stock_adjust'],
  ),
  HelpTopic(
    id: 'stock_negative',
    title: 'Stock and sales orders or quotations',
    about: ['stock'],
    ask: [
      'stock not reduced',
      'when does stock go down',
      'stock movement',
      'does quotation reduce stock',
      'stock after invoice',
      'stock not updated after sale',
      'reserve stock',
    ],
    answer: 'Stock goes down when you save a tax invoice, and up with a '
        'purchase bill, a goods receipt or a sales return. Quotations, '
        'sales orders and KOTs don\'t move stock.',
    open: 'inventory',
    next: ['stock_adjust', 'credit_note', 'grn_create'],
  ),
  HelpTopic(
    id: 'variants',
    title: 'Sizes, colours or half and full plate',
    about: ['product'],
    ask: [
      'half plate full plate',
      'product sizes',
      'size and colour',
      'small medium large',
      'product variants',
      'different price for same item',
    ],
    answer: 'Products don\'t have variants. Add one product for each size, '
        'for example Biryani Half and Biryani Full, each with its own '
        'price.',
    tip: 'Give them short codes that belong together, like BH and BF, '
        'so billing stays fast.',
    open: 'catalog',
    next: ['short_code', 'product_add'],
    limited: true,
  ),
  HelpTopic(
    id: 'batch_expiry',
    title: 'Batch and expiry date',
    about: ['product', 'stock'],
    ask: [
      'expiry date',
      'batch number',
      'medicine expiry',
      'manufacturing date',
      'serial number',
      'imei number',
    ],
    answer: 'There\'s no batch, serial number or expiry tracking. If it '
        'matters for only a few items, add a separate product per '
        'batch with the batch in the name, so each has its own stock.',
    tip: 'For many batches this gets hard to manage, so keep a separate '
        'list for expiry dates.',
    open: 'catalog',
    next: ['product_add', 'stock_adjust'],
    limited: true,
  ),
  HelpTopic(
    id: 'branch_stock',
    title: 'Several branches or warehouses',
    about: ['stock', 'business'],
    ask: [
      'transfer stock between branches',
      'warehouse',
      'godown',
      'multiple locations',
      'branch transfer',
      'stock at two places',
    ],
    answer: 'Stock isn\'t kept per location, and there\'s no transfer '
        'between branches. If the branches are really separate, set up '
        'each one as its own business and switch between them.',
    tip: 'To move goods between two businesses, reduce the stock in one '
        'and add it in the other. Ask your CA first if the branches '
        'have different GSTINs, as a transfer can need an invoice.',
    open: 'inventory',
    next: ['switch_business', 'stock_adjust'],
    limited: true,
  ),
  HelpTopic(
    id: 'barcode_label',
    title: 'Print barcode labels',
    about: ['barcode', 'print'],
    ask: [
      'barcode label',
      'print barcode stickers',
      'generate barcode',
      'price tag',
    ],
    answer: 'Printing barcode labels isn\'t available. Make the labels with '
        'any label tool and save the same number as the barcode on the '
        'product. Scanning then finds it as usual.',
    open: 'catalog',
    next: ['barcode_scan', 'product_add'],
    limited: true,
  ),
];
