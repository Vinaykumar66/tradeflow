import 'help_topic.dart';

/// Team, settings and printing.
/// To add a topic: copy one block, give it a new id and change the text.
const List<HelpTopic> adminHelpTopics = [
  HelpTopic(
    id: 'permissions_set',
    title: 'Decide what a role can see and do',
    about: ['permission', 'role'],
    ask: [
      'set permissions',
      'restrict user',
      'stop user from deleting invoice',
      'hide screen from staff',
      'allow staff to create invoice',
      'user access control',
      'view only access',
      'hide cost price',
      'limit access',
    ],
    answer: 'Go to Admin → Permission Settings. Every role has its own '
        'tab, with View, Create, Edit and Delete for each screen.',
    steps: [
      'Open the tab of the role.',
      'Tick what that role may do.',
      'Save. Cost price and credit limit have their own switches.',
    ],
    tip: 'Owner and admin always have full access, so they aren\'t '
        'listed there.',
    open: 'admin',
    next: ['role_create', 'no_access', 'report_access'],
  ),
  HelpTopic(
    id: 'no_access',
    title: '"No access" message',
    about: ['permission'],
    ask: [
      'no access message',
      'cannot open screen',
      'screen missing',
      'tab not showing',
      'button missing',
      'access denied',
      'permission denied',
      'option disabled',
    ],
    answer: 'That usually means your role doesn\'t have that right. Ask the '
        'owner or an admin to open Admin → Permission Settings and '
        'tick it for your role.',
    tip: 'Have you been added to more than one business? Check that '
        'you\'re in the right one. Your role can differ in each.',
    next: ['permissions_set', 'switch_business', 'business_type'],
  ),
  HelpTopic(
    id: 'role_create',
    title: 'Create a role',
    about: ['role'],
    ask: [
      'create role',
      'add new role',
      'cashier role',
      'store keeper',
      'salesperson role',
      'accountant role',
    ],
    answer: 'In Admin → Roles add the role, for example Cashier or Store '
        'keeper. Then set what it can do in Permission Settings. A new '
        'role starts with very little: it can see the dashboard and '
        'invoices and create invoices.',
    open: 'admin',
    next: ['permissions_set', 'invite_member'],
  ),
  HelpTopic(
    id: 'invite_member',
    title: 'Add a team member',
    about: ['user', 'invite'],
    ask: [
      'invite user',
      'add staff',
      'add employee',
      'join business',
      'invite code',
      'code expired',
      'new user login',
      'login for staff',
      'add someone to my team',
    ],
    answer: 'You send them a code and they join with it.',
    steps: [
      'Go to Admin → Team members and create an invite. Choose the '
          'role; the email is optional.',
      'Copy or share the 8-character code.',
      'They sign up, verify their email and enter the code.',
    ],
    tip: 'A code works for 7 days. If it has expired, just create a new '
        'one.',
    open: 'admin',
    next: ['role_create', 'permissions_set', 'remove_member'],
  ),
  HelpTopic(
    id: 'remove_member',
    title: 'Remove a team member',
    about: ['user', 'delete'],
    ask: [
      'remove user',
      'employee left',
      'deactivate staff',
      'block user',
      'stop access',
      'delete user',
    ],
    answer: 'Deactivate them under Admin → Team members. They lose access, '
        'and everything they entered stays with their name on it. '
        'That\'s why users aren\'t deleted.',
    open: 'admin',
    next: ['invite_member', 'change_log'],
  ),
  HelpTopic(
    id: 'change_role',
    title: 'Change someone\'s role',
    about: ['user', 'role'],
    ask: [
      'change role of user',
      'promote staff to admin',
      'make someone admin',
      'transfer ownership',
    ],
    answer: 'Owner and admin can change it under Admin → Team members. Be '
        'careful with the admin role: an admin can do everything the '
        'owner can.',
    open: 'admin',
    next: ['permissions_set', 'role_create'],
  ),
  HelpTopic(
    id: 'number_ranges',
    title: 'Change document numbers',
    about: ['numberrange'],
    ask: [
      'change invoice number format',
      'invoice prefix',
      'number range',
      'start invoice from number',
      'financial year in invoice number',
      'reset invoice number',
      'po number format',
      'numbering series',
    ],
    answer: 'All numbering is in Admin → Number Ranges.',
    steps: [
      'Open the Documents section and pick the document.',
      'Set the prefix and format, with or without the financial year.',
      'Choose when it starts again: each fiscal year, calendar '
          'year, month or never.',
      'Check the preview and save.',
    ],
    tip: 'GST invoice numbers can have at most 16 characters. The '
        'screen warns you if you go over.',
    open: 'admin',
    next: ['fiscal_year', 'invoice_missing_number', 'master_codes'],
  ),
  HelpTopic(
    id: 'fiscal_year',
    title: 'Set the financial year',
    about: ['fiscalyear', 'business'],
    ask: [
      'financial year start',
      'fiscal year april',
      'change financial year',
      'year end',
      'new financial year',
      'april to march',
    ],
    answer: 'Set the start month in Admin → Business settings. For India '
        'that\'s April. Numbers with a yearly reset then start again by '
        'themselves; there\'s nothing to close at year end.',
    open: 'admin',
    next: ['number_ranges', 'business_settings'],
  ),
  HelpTopic(
    id: 'business_settings',
    title: 'Change business details',
    about: ['business'],
    ask: [
      'change business name',
      'update address',
      'change gstin',
      'upload logo',
      'add logo on bill',
      'bank details on invoice',
      'business settings',
      'fssai number',
      'change state',
    ],
    answer: 'Owner and admin can change these in Admin → Business '
        'settings: name, state, GSTIN, logo, bank details, UPI ID and '
        'other IDs like FSSAI. New bills use the new details.',
    open: 'admin',
    next: ['design_change', 'fiscal_year', 'upi_qr'],
  ),
  HelpTopic(
    id: 'switch_business',
    title: 'Work with more than one business',
    about: ['business'],
    ask: [
      'multiple businesses',
      'switch business',
      'second shop',
      'add another business',
      'change company',
      'branch',
    ],
    answer: 'One login can belong to several businesses, each with its own '
        'data. In the sidebar layout, use the Switch Business account '
        'icon at the top.',
    tip: 'If you\'re using bottom tabs, change to the sidebar layout '
        'first. The icon isn\'t shown with bottom tabs.',
    next: ['navigation_layout', 'invite_member'],
  ),
  HelpTopic(
    id: 'change_log',
    title: 'See who changed what',
    about: ['changelog'],
    ask: [
      'who changed the invoice',
      'audit trail',
      'change log',
      'history of changes',
      'who deleted',
      'track staff activity',
      'activity log',
      'old value and new value',
    ],
    answer: 'Admin → Change log shows who created, changed or deleted '
        'something, with the old and the new value. You can filter it '
        'and download it to Excel.',
    tip: 'It\'s off until you switch it on, and it only records from '
        'then on. Entries are kept for one year. Only owner and admin '
        'can see it.',
    open: 'admin',
    next: ['permissions_set', 'restore_deleted', 'remove_member'],
  ),
  HelpTopic(
    id: 'printer_setup',
    title: 'Connect a printer',
    about: ['printer', 'print'],
    ask: [
      'connect printer',
      'bluetooth printer',
      'pair thermal printer',
      'setup printer',
      '58mm 80mm',
      'default printer',
      'add printer',
    ],
    answer: 'Printer setup is in Admin under Printing & templates.',
    steps: [
      'Switch on the printer and Bluetooth.',
      'Open the Printer tab and pair it.',
      'Choose the paper width and do a test print.',
    ],
    tip: 'Pairing belongs to the device, so do it once on every phone '
        'or computer that prints.',
    open: 'admin',
    next: ['printer_problem', 'kot_printer', 'design_change'],
  ),
  HelpTopic(
    id: 'printer_problem',
    title: 'Printer not printing',
    about: ['printer', 'print', 'problem'],
    ask: [
      'printer not working',
      'bill not printing',
      'printer not found',
      'blank print',
      'bluetooth not connecting',
      'print cut off',
      'text cut on receipt',
    ],
    answer: 'Let\'s go through the usual causes.',
    steps: [
      'Is the printer on, with paper, and close enough?',
      'Is Bluetooth on, and is the printer paired on this device?',
      'Is the paper width right? With 80 mm set on a 58 mm printer '
          'the text gets cut.',
      'Do a test print from the Printer tab.',
    ],
    tip: 'Still nothing? Switch the printer off and on and pair it '
        'again. Until then you can share the bill as a PDF.',
    open: 'admin',
    next: ['printer_setup', 'invoice_share'],
  ),
  HelpTopic(
    id: 'design_change',
    title: 'Change how the bill looks',
    about: ['design', 'print', 'invoice'],
    ask: [
      'change invoice design',
      'invoice template',
      'customise bill',
      'tally style invoice',
      'invoice format',
      'multiple designs',
      'save design',
    ],
    answer: 'Open Admin → Printing & templates → Design. Pick a layout, '
        'adjust it and check the preview. You can save several designs '
        'under their own names and make one the default.',
    open: 'admin',
    next: ['receipt_designer', 'print_message', 'printer_setup'],
  ),
  HelpTopic(
    id: 'receipt_designer',
    title: 'Design your own receipt',
    about: ['design', 'receipt'],
    ask: [
      'receipt designer',
      'design thermal receipt',
      'custom lines on receipt',
      'add line on bill',
      'google review qr on bill',
      'instagram qr',
      'move things on receipt',
    ],
    answer: 'The receipt designer is on the Design tab. You build the '
        'receipt from blocks: header, items, totals, GST summary, your '
        'own text, separators, blank lines, a payment QR and a QR with '
        'any link, for example your reviews page.',
    tip: 'Only the blocks you add are printed. If something is missing '
        'on the receipt, add its block.',
    open: 'admin',
    next: ['print_message', 'upi_qr', 'design_change'],
  ),
  HelpTopic(
    id: 'print_message',
    title: 'Print a message on the bill',
    about: ['message', 'print'],
    ask: [
      'festival greeting on bill',
      'thank you message',
      'put thank you on receipt',
      'no return policy on bill',
      'terms and conditions',
      'footer text',
      'happy diwali message',
    ],
    answer: 'Use the Messages tab in Printing & templates. A message can '
        'go at the top, with the terms or at the bottom, and you can '
        'give it dates, so a Diwali greeting appears and disappears by '
        'itself.',
    open: 'admin',
    next: ['receipt_designer', 'design_change'],
  ),
  HelpTopic(
    id: 'backup',
    title: 'Back up your data',
    about: ['backup', 'data'],
    ask: [
      'backup',
      'export all data',
      'download my data',
      'data safe',
      'lose my phone',
      'restore backup',
    ],
    answer: 'Your data is stored online, not on the phone, so you can lose '
        'the device and just log in on another one. There\'s also a '
        'backup export that saves a copy of your data as a JSON file.',
    next: ['csv_export', 'change_log'],
  ),
  HelpTopic(
    id: 'commission',
    title: 'Salesman commission',
    about: ['user', 'report', 'commission'],
    ask: [
      'salesman commission',
      'staff incentive',
      'commission calculation',
      'sales target',
      'sales by salesman',
    ],
    answer: 'Commission isn\'t calculated in TradeFlow. Restaurants can '
        'download the Staff orders report as CSV and work it out in '
        'Excel from the totals per person.',
    open: 'reports',
    next: ['staff_report', 'csv_export'],
    limited: true,
  ),
];
