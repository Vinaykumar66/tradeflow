import 'help_topic.dart';

/// Tables, KOT and waiters.
/// To add a topic: copy one block, give it a new id and change the text.
const List<HelpTopic> restaurantHelpTopics = [
  HelpTopic(
    id: 'kot_create',
    title: 'Take an order (KOT)',
    about: ['kot', 'table', 'waiter'],
    ask: [
      'create kot',
      'take table order',
      'kitchen order ticket',
      'send order to kitchen',
      'waiter takes order',
      'new order for table',
    ],
    answer: 'Open Tables & KOT, tap the table, choose the waiter and add '
        'the dishes. Save, and the order prints in the kitchen.',
    tip: 'You can send as many KOTs as you like for one table. They all '
        'end up on one bill. Tables & KOT appears only when the '
        'business type is restaurant.',
    open: 'kot',
    next: ['kot_bill', 'kot_printer', 'waiter_code'],
  ),
  HelpTopic(
    id: 'kot_bill',
    title: 'Bill a table',
    about: ['kot', 'table', 'invoice'],
    ask: [
      'make bill for table',
      'close table',
      'bill the table',
      'merge kots',
      'combine orders into one bill',
      'table payment',
      'convert kot to invoice',
    ],
    answer: 'In Tables & KOT open the running table and tap Make bill. All '
        'its open KOTs become one tax invoice, with the table and '
        'waiter on it.',
    open: 'kot',
    next: ['tips', 'payment_part', 'kot_cancel'],
  ),
  HelpTopic(
    id: 'kot_split',
    title: 'Split a table bill',
    about: ['kot', 'table', 'split'],
    ask: [
      'split bill',
      'separate bills for one table',
      'share bill between friends',
      'two bills for same table',
      'guests want to pay separately',
    ],
    answer: 'There\'s no split bill button. Two things work: if the guests '
        'just want to share the total, make one bill and record a part '
        'payment for each person. If they need separate bills, make '
        'separate invoices with each person\'s dishes.',
    tip: 'If you make separate invoices, cancel the KOTs for those '
        'dishes so they aren\'t billed twice.',
    open: 'kot',
    next: ['payment_part', 'kot_bill'],
    limited: true,
  ),
  HelpTopic(
    id: 'kot_cancel',
    title: 'Cancel a KOT',
    about: ['kot', 'cancel'],
    ask: [
      'cancel kot',
      'wrong order sent to kitchen',
      'remove dish from order',
      'customer cancelled order',
      'change table order',
    ],
    answer: 'Cancel the KOT in Tables & KOT and send a new one with the '
        'right dishes. Cancelled KOTs aren\'t billed, but the staff '
        'report shows them separately.',
    open: 'kot',
    next: ['kot_create', 'staff_report'],
  ),
  HelpTopic(
    id: 'kot_number',
    title: 'KOT numbers',
    about: ['kot', 'numberrange'],
    ask: [
      'kot number reset',
      'start kot from 1 every day',
      'kot number monthly',
      'kot numbering',
    ],
    answer: 'How often KOT numbers start again is set by the owner or '
        'admin under Billing options.',
    open: 'admin',
    next: ['kot_create', 'number_ranges'],
  ),
  HelpTopic(
    id: 'kot_printer',
    title: 'Set up the kitchen printer',
    about: ['kot', 'printer'],
    ask: [
      'kitchen printer',
      'kot not printing',
      'print order in kitchen',
      'separate printer for kitchen',
      'kot paper size',
    ],
    answer: 'The kitchen has its own printer, separate from the billing one.',
    steps: [
      'Open Admin and go to Printing & templates.',
      'On the Printer tab pair the kitchen printer.',
      'Choose the kitchen paper width, 58 or 80 mm.',
    ],
    tip: 'Pairing is stored on the device. If you take orders on three '
        'phones, pair the printer on each of them.',
    open: 'admin',
    next: ['printer_setup', 'printer_problem', 'kot_create'],
  ),
  HelpTopic(
    id: 'tables_setup',
    title: 'Set up tables',
    about: ['table'],
    ask: [
      'add table',
      'create restaurant tables',
      'table number',
      'delete table',
      'tables not showing',
    ],
    answer: 'Go to Admin → Tables and add your table numbers. If you don\'t '
        'see it, set the business type to restaurant in Billing '
        'options first.',
    open: 'admin',
    next: ['business_type', 'kot_create'],
  ),
  HelpTopic(
    id: 'waiter_code',
    title: 'Add waiters',
    about: ['waiter', 'user', 'role'],
    ask: [
      'add waiter',
      'waiter code',
      'steward login',
      'assign waiter',
      'waiter not in list',
      'staff code',
    ],
    answer: 'Create a role for waiters, invite the person and give them a '
        'waiter code like W01 under Team members. The code is what '
        'puts them on the KOT waiter list.',
    tip: 'With a code, they\'re already selected when they log in and '
        'take an order. Someone else can still be chosen.',
    open: 'admin',
    next: ['invite_member', 'permissions_set', 'kot_create'],
  ),
  HelpTopic(
    id: 'tips',
    title: 'Tips',
    about: ['tip', 'kot'],
    ask: [
      'add tip',
      'tip on bill',
      'enable tips',
      'gst on tip',
      'who gets the tip',
    ],
    answer: 'Switch tips on in Billing options. The tip is entered when '
        'you bill the table and added to the total, without GST.',
    tip: 'In the staff report the tip goes to the waiter of the first '
        'KOT on that bill. Please check the GST treatment of tips with '
        'your CA.',
    open: 'admin',
    next: ['kot_bill', 'staff_report'],
  ),
  HelpTopic(
    id: 'restaurant_gst',
    title: 'GST for restaurants',
    about: ['gst', 'table', 'itc'],
    ask: [
      'restaurant gst rate',
      'hotel gst 5 percent',
      '5% without itc',
      'restaurant 18 percent',
      'gst on food',
    ],
    answer: 'Choose your restaurant GST option under Admin → Billing '
        'options. If you\'re on the rate without input credit, also '
        'mark the business as not eligible for ITC, so GSTR-3B doesn\'t '
        'take any.',
    tip: 'Your CA can tell you which option applies to you.',
    open: 'admin',
    next: ['itc_business', 'gstr3b'],
  ),
  HelpTopic(
    id: 'menu_import',
    title: 'Load a large menu',
    about: ['product', 'import'],
    ask: [
      'import products',
      'upload menu from excel',
      'bulk add items',
      'add 200 dishes at once',
      'import from csv',
      'add many menu items quickly',
      'excel upload',
    ],
    answer: 'There\'s no upload screen for that in the app right now. You '
        'can add the items in Catalog one by one, and short codes make '
        'the menu quick to use afterwards.',
    tip: 'With a very long list, ask TradeFlow support. A menu can be '
        'loaded for you in one go.',
    open: 'catalog',
    next: ['product_add', 'short_code'],
    limited: true,
  ),
  HelpTopic(
    id: 'staff_report',
    title: 'Staff orders report',
    about: ['report', 'waiter'],
    ask: [
      'waiter performance',
      'staff orders report',
      'sales by waiter',
      'orders per table',
      'tip report',
      'which waiter sold most',
    ],
    answer: 'Go to Reports → Staff. You can see orders by staff member, by '
        'table and by day, filter by date, and download it as CSV.',
    tip: 'It needs its own permission, so not everyone with Reports can '
        'open it.',
    open: 'staffReport',
    next: ['report_access', 'tips'],
  ),
  HelpTopic(
    id: 'business_type',
    title: 'Change the business type',
    about: ['business', 'table', 'kot'],
    ask: [
      'change business type',
      'switch to restaurant',
      'tables and kot missing',
      'enable restaurant features',
      'kot tab not showing',
    ],
    answer: 'Go to Admin → Billing options and set the business type to '
        'restaurant. Tables, KOT, waiters and the staff report appear '
        'after that.',
    tip: 'If the type is already right and you still don\'t see the tab, '
        'your role probably doesn\'t have the Tables & KOT permission.',
    open: 'admin',
    next: ['tables_setup', 'kot_create', 'permissions_set'],
  ),
  HelpTopic(
    id: 'customer_app',
    title: 'Let customers order themselves',
    about: ['customer', 'table', 'order'],
    ask: [
      'customer ordering app',
      'customers order from phone',
      'online order',
      'qr menu',
      'menu display',
      'swiggy zomato',
      'self ordering',
    ],
    answer: 'Customers can\'t order by themselves yet. For now your staff '
        'take the order in Tables & KOT, which also works on a phone '
        'at the table.',
    open: 'kot',
    next: ['kot_create', 'waiter_code'],
    limited: true,
  ),
];
