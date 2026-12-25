import 'help_topic.dart';

/// Everything else.
/// To add a topic: copy one block, give it a new id and change the text.
const List<HelpTopic> generalHelpTopics = [
  HelpTopic(
    id: 'dashboard_edit',
    title: 'Change the dashboard',
    about: ['dashboard'],
    ask: [
      'customise dashboard',
      'add tile',
      'move cards on dashboard',
      'dashboard shortcuts',
      'remove card from dashboard',
      'dashboard sections',
    ],
    answer: 'Edit the dashboard to add, move or remove tiles and to group '
        'them in sections with your own names. Everyone has their own '
        'layout, so you won\'t change it for others.',
    open: 'dashboard',
    next: ['reports_overview', 'navigation_layout'],
  ),
  HelpTopic(
    id: 'navigation_layout',
    title: 'Switch between bottom tabs and sidebar',
    about: ['navigation', 'layout'],
    ask: [
      'bottom tabs',
      'side menu',
      'change menu layout',
      'sidebar',
      'move menu',
      'navigation',
    ],
    answer: 'You can use bottom tabs or a sidebar on any device. The '
        'switch is in the menu. The choice isn\'t remembered after a '
        'restart yet, so you may have to set it again.',
    next: ['dashboard_edit', 'switch_business'],
    limited: true,
  ),
  HelpTopic(
    id: 'move_button',
    title: 'Move the floating button',
    about: ['button', 'layout'],
    ask: [
      'add button covers text',
      'floating button in the way',
      'move plus button',
      'drag button',
    ],
    answer: 'Just drag it. Hold the round add button and move it where you '
        'like; it settles at the nearest side.',
    next: ['navigation_layout'],
  ),
  HelpTopic(
    id: 'password',
    title: 'Password and login',
    about: ['password', 'login'],
    ask: [
      'forgot password',
      'change password',
      'cannot login',
      'reset password',
      'verification email not received',
      'login problem',
    ],
    answer: 'Check first that you\'ve opened the link in the verification '
        'email, and look in spam too. Without that you can\'t log in. I '
        'can\'t see or change your password from here.',
    tip: 'Still locked out? Ask the owner of your business to contact '
        'TradeFlow support.',
    next: ['profile', 'invite_member'],
    limited: true,
  ),
  HelpTopic(
    id: 'profile',
    title: 'Change your name or phone',
    about: ['profile', 'user'],
    ask: [
      'change my name',
      'update phone number',
      'my profile',
      'edit profile',
      'logout',
      'sign out',
    ],
    answer: 'Open your profile to change your name and phone number, or to '
        'sign out.',
    next: ['password', 'business_settings'],
  ),
  HelpTopic(
    id: 'offline',
    title: 'Work without internet',
    about: ['offline'],
    ask: [
      'work offline',
      'no internet',
      'internet not working',
      'billing without network',
      'connection lost',
    ],
    answer: 'TradeFlow needs a connection to save. Without internet, note '
        'the sale on paper and enter it once you\'re back online. A '
        'mobile hotspot is usually the fastest way to keep billing.',
    next: ['invoice_draft', 'backup'],
    limited: true,
  ),
  HelpTopic(
    id: 'devices',
    title: 'Which devices does it run on?',
    about: ['device'],
    ask: [
      'use on computer',
      'windows version',
      'iphone app',
      'android app',
      'use on laptop',
      'mac',
      'web version',
      'multiple devices',
    ],
    answer: 'TradeFlow runs in the browser and on Android, iPhone, '
        'Windows, Mac and Linux. Use the same login everywhere. Camera '
        'scanning and pairing depend on the device.',
    next: ['printer_setup', 'offline'],
  ),
  HelpTopic(
    id: 'language',
    title: 'Use another language',
    about: ['language'],
    ask: [
      'change language',
      'hindi',
      'tamil',
      'kannada',
      'telugu',
      'regional language',
      'local language',
    ],
    answer: 'The app is in English for now. You can type your own text in '
        'the bill messages and custom lines, though some Indian '
        'scripts may not print correctly yet, so do a test print '
        'first.',
    next: ['print_message'],
    limited: true,
  ),
  HelpTopic(
    id: 'country',
    title: 'Use it outside India',
    about: ['country', 'currency'],
    ask: [
      'other country',
      'use in uae',
      'foreign currency',
      'dollar invoice',
      'invoice for export abroad',
      'vat',
      'change currency',
    ],
    answer: 'Right now TradeFlow is made for India and GST. Other '
        'countries are planned for later.',
    next: ['business_settings', 'gst_split'],
    limited: true,
  ),
  HelpTopic(
    id: 'lakh_format',
    title: 'Number format and currency symbol',
    about: ['currency', 'business'],
    ask: [
      'lakh crore format',
      'comma format in numbers',
      'currency symbol',
      'rupee symbol',
    ],
    answer: 'Amounts follow your business settings, including the currency '
        'symbol and the lakh format, like 1,00,000.',
    open: 'admin',
    next: ['business_settings', 'round_off'],
  ),
  HelpTopic(
    id: 'subscription',
    title: 'Plans and prices',
    about: ['subscription'],
    ask: [
      'subscription price',
      'upgrade plan',
      'cost of tradeflow',
      'free plan',
      'free trial',
      'pay for app',
    ],
    answer: 'I don\'t have plan or price details here. TradeFlow support '
        'can tell you what applies to your business.',
    next: ['reports_overview'],
    limited: true,
  ),
  HelpTopic(
    id: 'support',
    title: 'Contact support',
    about: ['support'],
    ask: [
      'contact support',
      'customer care',
      'talk to human',
      'call someone',
      'report a bug',
      'app crashed',
      'speak to a person',
    ],
    answer: 'I can\'t pass you to a person from this chat. If something is '
        'broken, note which screen you were on, what you tapped and '
        'the exact message, or take a screenshot. That makes it much '
        'faster for support to help.',
    next: ['no_access', 'printer_problem'],
    limited: true,
  ),
  HelpTopic(
    id: 'first_steps',
    title: 'Getting started',
    about: ['start'],
    ask: [
      'getting started',
      'how to start',
      'first time setup',
      'what should i do first',
      'new to tradeflow',
      'setup my shop',
      'how to use this app',
    ],
    answer: 'Here\'s a good order for the first day.',
    steps: [
      'Fill in Business settings: state, GSTIN, logo and financial '
          'year.',
      'Check the invoice number format in Number Ranges.',
      'Add a few products in Catalog.',
      'Pair your printer and do a test print.',
      'Make a test invoice and save it as a draft.',
    ],
    tip: 'Run a restaurant? Set the business type and your tables '
        'before that.',
    open: 'admin',
    next: ['business_settings', 'product_add', 'invoice_create'],
  ),
];
