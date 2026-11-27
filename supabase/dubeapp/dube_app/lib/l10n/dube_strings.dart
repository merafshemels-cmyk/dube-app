import '../theme/dube_formats.dart';
import 'dube_language.dart';

/// User-facing strings for the shopkeeper app, in every supported language.
///
/// Each language is a flat `key -> text` table surfaced through [tr]. Screens
/// read copy with `context.s.tr('someKey')` (or the convenience getters kept
/// for the auth flow). Callers that pass an English fallback can detect a miss
/// with `tr(key) == key`, exactly like the legacy `translate` callbacks.
abstract class DubeStrings {
  const DubeStrings();

  DubeLanguage get language;
  bool get isAmharic => language == DubeLanguage.amharic;

  static const DubeStrings english = _EnStrings();
  static const DubeStrings amharic = _AmStrings();

  static DubeStrings of(DubeLanguage language) =>
      language == DubeLanguage.amharic ? amharic : english;

  /// The full key → text table for this language.
  Map<String, String> get values;

  /// Localized text for [key], or [key] itself when it is not defined so
  /// callers with a fallback can detect a miss (`tr(k) == k`).
  String tr(String key) => values[key] ?? key;

  /// `Today` / `Yesterday` / Ethiopian date, localized.
  String relativeDate(DateTime value, {DateTime? now}) {
    final current = now ?? DateTime.now();
    final local = value.toLocal();
    final day = DateTime(current.year, current.month, current.day);
    final target = DateTime(local.year, local.month, local.day);
    final diff = day.difference(target).inDays;
    if (diff == 0) return tr('today');
    if (diff == 1) return tr('yesterday');
    return DubeFormat.date(local);
  }

  // ── Convenience getters (auth flow + greeting) ──────────────────────────
  String get languageLabel => tr('languageLabel');
  String get phoneNumber => tr('phoneNumber');
  String get phoneHint => tr('phoneHint');
  String get password => tr('password');
  String get passwordHint => tr('passwordHint');
  String get register => tr('register');
  String get signIn => tr('signIn');
  String get goodMorning => tr('goodMorning');
  String get goodAfternoon => tr('goodAfternoon');
  String get goodEvening => tr('goodEvening');

  String get loginTitle => tr('loginTitle');
  String get loginSubtitle => tr('loginSubtitle');
  String get loginPhoneHelp => tr('loginPhoneHelp');
  String get loginTagline => tr('loginTagline');
  String get splashTagline => tr('splashTagline');
  String get newToDube => tr('newToDube');
  String get errEnterPhone => tr('errEnterPhone');
  String get errPhoneOnly => tr('errPhoneOnly');
  String get errValidPhone => tr('errValidPhone');
  String get errEnterPassword => tr('errEnterPassword');
  String get errPasswordSixDigits => tr('errPasswordSixDigits');
  String get errSignInFailed => tr('errSignInFailed');

  String get registerTitle => tr('registerTitle');
  String get registerHeading => tr('registerHeading');
  String get yourName => tr('yourName');
  String get yourNameHint => tr('yourNameHint');
  String get errEnterName => tr('errEnterName');
  String get registerPhoneHelp => tr('registerPhoneHelp');
  String get choosePassword => tr('choosePassword');
  String get confirmPassword => tr('confirmPassword');
  String get errPasswordsMismatch => tr('errPasswordsMismatch');
  String get registerSignInNote => tr('registerSignInNote');
  String get registerCreatedPending => tr('registerCreatedPending');
  String get errCreateFailed => tr('errCreateFailed');

  String get forgotPassword => tr('forgotPassword');
  String get forgotPasswordTitle => tr('forgotPasswordTitle');
  String get forgotPasswordIntro => tr('forgotPasswordIntro');
  String get forgotPasswordTelegramNote => tr('forgotPasswordTelegramNote');
  String get openDubeBot => tr('openDubeBot');
  String get openDubeBotFailed => tr('openDubeBotFailed');
  String get sendResetCode => tr('sendResetCode');
  String get resetCode => tr('resetCode');
  String get resetCodeHint => tr('resetCodeHint');
  String get newPassword => tr('newPassword');
  String get confirmNewPassword => tr('confirmNewPassword');
  String get changePassword => tr('changePassword');
  String get resendCode => tr('resendCode');
  String get codeSentTo => tr('codeSentTo');
  String get resetPasswordDone => tr('resetPasswordDone');
  String get backToSignIn => tr('backToSignIn');
  String get resetErrNoAccount => tr('resetErrNoAccount');
  String get resetErrTelegramNotLinked => tr('resetErrTelegramNotLinked');
  String get resetErrTelegramNotConfigured =>
      tr('resetErrTelegramNotConfigured');
  String get resetErrCooldown => tr('resetErrCooldown');
  String get resetErrExpired => tr('resetErrExpired');
  String get resetErrInvalidCode => tr('resetErrInvalidCode');
  String get resetErrTooMany => tr('resetErrTooMany');
  String get resetErrOffline => tr('resetErrOffline');
  String get resetErrGeneric => tr('resetErrGeneric');
}

class _EnStrings extends DubeStrings {
  const _EnStrings();

  @override
  DubeLanguage get language => DubeLanguage.english;

  @override
  Map<String, String> get values => _en;

  static const Map<String, String> _en = {
    // ── Auth / shared ─────────────────────────────────────────────────────
    'languageLabel': 'English',
    'phoneNumber': 'Phone number',
    'phoneHint': '09 11 23 45 67',
    'password': 'Password',
    'passwordHint': '6 digits',
    'register': 'Register',
    'signIn': 'Sign in',
    'goodMorning': 'Good morning',
    'goodAfternoon': 'Good afternoon',
    'goodEvening': 'Good evening',
    'loginTitle': 'Welcome back',
    'loginSubtitle':
        'Sign in to your dube shop account with your phone number',
    'loginPhoneHelp':
        'Use the number you registered with (09…, 07… or +251…).',
    'loginTagline': 'Buy now, pay later — the honest way.',
    'splashTagline': 'Shopkeepers and customers,\nconnected by trust.',
    'newToDube': 'New to dube?',
    'errEnterPhone': 'Enter your phone number.',
    'errPhoneOnly':
        'Phone numbers only — enter your number, e.g. 09…, 07… or +251…',
    'errValidPhone':
        'Enter a valid Ethiopian phone number, e.g. 0912345678.',
    'errEnterPassword': 'Enter your 6-digit password.',
    'errPasswordSixDigits': 'Password must be exactly 6 digits.',
    'errSignInFailed': 'Unable to sign in. Please check your connection.',
    'errInvalidCredentials': 'Incorrect phone number or password.',
    'errAlreadyRegistered':
        'This phone number is already registered. Please sign in instead.',
    'errNotConfirmed': 'Please confirm your account before signing in.',
    'errTooManyAttempts': 'Too many attempts. Please wait and try again.',
    'registerTitle': 'Shopkeeper sign-up',
    'registerHeading': 'Set up your shop account',
    'yourName': 'Your name',
    'yourNameHint': 'e.g. Meraf',
    'errEnterName': 'Enter your name.',
    'registerPhoneHelp':
        'This is your sign-in number. Use 09…, 07… or +251….',
    'choosePassword': 'Choose a 6-digit password.',
    'confirmPassword': 'Confirm password',
    'errPasswordsMismatch': 'Passwords do not match.',
    'registerSignInNote':
        'You sign in with your phone number and 6-digit password.',
    'registerCreatedPending':
        'Account created. Confirm it, then sign in with your phone number.',
    'errCreateFailed': 'Unable to create your account. Please try again.',

    // ── Forgot password (Telegram code) ───────────────────────────────────
    'forgotPassword': 'Forgot password?',
    'forgotPasswordTitle': 'Reset your password',
    'forgotPasswordIntro':
        'Enter your registered phone number. We will send a 6-digit code to '
        'the Telegram chat linked to your number.',
    'forgotPasswordTelegramNote':
        'If your number is not linked yet, tap below, press START in '
        'Telegram, then share your phone number.',
    'openDubeBot': 'Open @Dubeapp_bot in Telegram',
    'openDubeBotFailed':
        'Could not open Telegram. Search for @Dubeapp_bot instead.',
    'sendResetCode': 'Send code',
    'resetCode': 'Reset code',
    'resetCodeHint': '6 digits from Telegram',
    'newPassword': 'New password',
    'confirmNewPassword': 'Confirm new password',
    'changePassword': 'Change password',
    'resendCode': 'Send a new code',
    'codeSentTo': 'Code sent to {phone}. It expires in 5 minutes.',
    'resetPasswordDone':
        'Password changed. Sign in with your new 6-digit password.',
    'backToSignIn': 'Back to sign in',
    'resetErrNoAccount': 'No account is registered with this phone number.',
    'resetErrTelegramNotLinked':
        'Open @Dubeapp_bot in Telegram, press /start and share your phone '
        'number first.',
    'resetErrTelegramNotConfigured':
        'The Telegram bot is not configured yet. Please try again later.',
    'resetErrCooldown':
        'Please wait a minute before asking for another code.',
    'resetErrExpired': 'The code expired. Please request a new one.',
    'resetErrInvalidCode': 'That code is incorrect. Please try again.',
    'resetErrTooMany':
        'Too many wrong codes. Please request a new one and try again.',
    'resetErrOffline':
        'No internet connection. Connect to the internet and try again.',
    'resetErrGeneric': 'Could not change the password. Please try again.',

    // ── Shared widgets ────────────────────────────────────────────────────
    'today': 'Today',
    'yesterday': 'Yesterday',
    'noPhone': 'No phone',
    'myShop': 'My Shop',
    'settled': 'Settled',
    'owesAmount': 'Owes {amount}',
    'loading': 'Loading…',
    'couldntLoad': "Couldn't load",
    'tryAgain': 'Try again',
    'pending': 'Pending',
    'offlineMessage': "You're offline — you can still record sales.",
    'pendingChangeOne': '{count} pending change waiting for the internet',
    'pendingChangeMany': '{count} pending changes waiting for the internet',

    // ── Shell ─────────────────────────────────────────────────────────────
    'loadingShop': 'Loading your shop…',
    'couldntLoadShop': "We couldn't load your shop.",
    'noShopYet': 'No shop yet',
    'noShopMessage':
        "We couldn't find a shop linked to your account. Please contact support.",
    'navHome': 'Home',
    'navCustomers': 'Customers',
    'navTransactions': 'Transactions',
    'navReports': 'Reports',
    'navProfile': 'Profile',

    // ── Dashboard ─────────────────────────────────────────────────────────
    'couldntLoadDashboard': "We couldn't load your dashboard.",
    'viewAll': 'View all',
    'recentActivity': 'Recent activity',
    'allSettled': 'All settled',
    'noOutstanding': 'No customer has an outstanding balance right now.',
    'noActivityTitle': 'No activity yet',
    'noActivityMessage': 'Give credit or record a payment to see it here.',
    'paymentReceived': 'Payment received',
    'outstandingCredit': 'Outstanding credit',
    'acrossCustomersOne': 'Across {count} customer with open balances',
    'acrossCustomersMany': 'Across {count} customers with open balances',
    'showAmounts': 'Show amounts',
    'hideAmounts': 'Hide amounts',
    'todaysSales': "Today's sales",
    'receivedToday': 'Received today',
    'openDebts': 'Open debts',
    'giveCredit': 'Give credit',
    'recordPayment': 'Record payment',

    // ── Customers ─────────────────────────────────────────────────────────
    'customersTitle': 'Customers',
    'searchCustomers': 'Search customers by name or phone',
    'noMatches': 'No matches',
    'noMatchesQuery':
        'No customer matches "{query}". Try a different name or phone.',
    'noCustomersYet': 'No customers yet',
    'noCustomersMessage':
        'When you give credit for the first time, that customer will appear here automatically.',
    'couldntLoadCustomers': "We couldn't load your customers.",

    // ── Transactions ──────────────────────────────────────────────────────
    'transactionsTitle': 'Transactions',
    'searchTransactions': 'Search by product or customer…',
    'allTab': 'All',
    'credit': 'Credit',
    'payments': 'Payments',
    'couldntLoadTransactions': "Couldn't load transactions.",
    'noMatchingSales': 'No matching sales',
    'noCreditSalesYet': 'No credit sales yet',
    'tryDifferentSearch': 'Try a different search.',
    'giveCreditToStart': 'Give credit to start your ledger.',
    'noMatchingPayments': 'No matching payments',
    'noPaymentsYet': 'No payments yet',
    'paymentsAppearHere': 'Payments you collect appear here.',
    'nothingHereYet': 'Nothing here yet',
    'creditAndPaymentsAppear': 'Credit sales and payments will appear here.',
    'noResultsFor': 'No results for “{query}”',
    'deleteThisSale': 'Delete this sale?',
    'deleteSaleBody':
        'Delete sale {product} for {customer} ({amount}) permanently? This cannot be undone.',
    'cancel': 'Cancel',
    'delete': 'Delete',
    'saleDeleted': 'Sale deleted',
    'couldntDeleteSale': "Couldn't delete this sale.",
    'deleteThisSaleTooltip': 'Delete this sale',
    'paid': 'Paid',
    'unpaid': 'Unpaid',
    'cash': 'Cash',
    'other': 'Other',

    // ── Give credit ───────────────────────────────────────────────────────
    'giveCreditTitle': 'Give credit',
    'saleTotal': 'Sale total',
    'autoCalculated': 'Auto-calculated from quantity × unit price',
    'customerName': 'Customer name',
    'customerPhone': 'Customer phone',
    'product': 'Product',
    'quantity': 'Quantity',
    'unitPriceEtb': 'Unit price (ETB)',
    'dueDateOptional': 'Due date (optional)',
    'dueDate': 'Due date',
    'notesOptional': 'Notes (optional)',
    'recordCreditSale': 'Record credit sale',
    'giveCreditFooter':
        'The customer gets a notification once this syncs, and their balance updates instantly.',
    'errEnterCustomerName': 'Enter the customer name.',
    'errWhatDidTheyBuy': 'What did they buy?',
    'errQty': 'Qty',
    'errPrice': 'Price',
    'savedLocally': 'Saved on this device — will sync when you are online.',
    'creditRecordedFor': 'Credit recorded for {name}.',
    'couldntRecordCredit': "Couldn't record the credit sale.",

    // ── Record payment ────────────────────────────────────────────────────
    'recordPaymentTitle': 'Record payment',
    'chooseCustomer': 'Choose customer',
    'recordFirstCredit':
        'Record your first credit sale to build your customer list.',
    'collectingFrom': 'Collecting from',
    'noCustomerSelected': 'No customer selected',
    'phoneOptional': 'Phone optional',
    'choose': 'Choose',
    'openBalance': 'Open balance',
    'amountEtb': 'Amount (ETB)',
    'errEnterAmount': 'Enter the amount received.',
    'paymentFooter':
        'A payment records as a separate ledger entry and never edits the original sale.',
    'couldntRecordPayment': "Couldn't record the payment.",
    'paymentRecorded': 'Payment recorded',
    'paymentFrom': '{amount} from {customer}',
    'viewReceipt': 'View receipt',
    'done': 'Done',

    // ── Customer details ──────────────────────────────────────────────────
    'customerTitle': 'Customer',
    'clearCredit': 'Clear credit',
    'outstandingBalance': 'Outstanding balance',
    'openBalanceToCollect': 'Open balance to collect',
    'noOpenBalance': 'This customer has no open balance',
    'totalSales': 'Total sales',
    'totalPaid': 'Total paid',
    'sendToCustomer': 'Send to customer',
    'sales': 'Sales',
    'hasAccount': 'Has account',
    'yes': 'Yes',
    'no': 'No',
    'ledger': 'Ledger',
    'noRecordsYet': 'No records yet',
    'noRecordsMessage':
        'Credit sales and payments for this customer will appear here.',
    'deleteCustomerTooltip': 'Delete customer',
    'creditSale': 'Credit sale',
    'balanceShort': 'bal {amount}',
    'deleteCustomerTitle': 'Delete this customer?',
    'deleteCustomerBody':
        'This removes every sale and payment for this customer at your shop. This cannot be undone.',
    'couldntDeleteCustomer': "Couldn't delete this customer.",
    'clearCreditTitle': 'Clear outstanding credit?',
    'clearCreditBody':
        'Marks {count} open credit sale(s) as paid so {name} is fully settled. No payment is recorded.',
    'noOpenCredit': 'This customer has no open credit to clear.',
    'creditCleared': 'Credit cleared ({count} sale(s)).',
    'couldntClearSome': "Couldn't clear {failed} of {cleared} sale(s).",
    'couldntClearCredit': "Couldn't clear the credit.",
    'markedAsUnpaid': 'Marked as unpaid.',
    'markedAsPaid': 'Marked as paid. A payment was not recorded.',
    'markAsPaid': 'Mark as paid',
    'markAsUnpaid': 'Mark as unpaid',
    'markPaidSub': 'Flags this sale paid without recording a payment.',
    'markUnpaidSub': 'Strikes the payment_status flag only.',
    'editSale': 'Edit sale',
    'editSaleSub': 'Product, quantity and unit price',
    'deleteSale': 'Delete sale',
    'deleteSaleSub': 'Removes this credit sale permanently',
    'errEnterProductName': 'Enter the product name.',
    'errEnterQuantity': 'Enter a quantity',
    'errEnterPrice': 'Enter a price',
    'saveChanges': 'Save changes',
    'couldntUpdateSale': "Couldn't update the sale.",
    'balanceSummary': 'Balance Summary',
    'balanceSummarySub': 'Total credit, payments and the outstanding balance',
    'fullStatement': 'Full Statement',
    'fullStatementSub': 'Every sale and payment, line by line',
    'reviewStatement': 'Review statement',
    'longSmsWarning':
        'This message is longer than a standard SMS and may be split into multiple messages when sent.',
    'toRecipient': 'To: {recipient}',
    'sendViaSms': 'Send via SMS',
    'noValidPhone':
        'This customer has no valid phone number to send a message to.',
    'couldntOpenMessaging':
        "Couldn't open your messaging app. Please try again.",

    // ── Profile ───────────────────────────────────────────────────────────
    'profile': 'Profile',
    'noPhoneLinked': 'No phone linked',
    'shopkeeper': 'Shopkeeper',
    'customerRole': 'Customer',
    'synced': 'Synced',
    'offline': 'Offline',
    'recordsPendingOne': '{count} record pending · tap to sync',
    'recordsPendingMany': '{count} records pending · tap to sync',
    'allBackedUp': 'All records are backed up',
    'sync': 'Sync',
    'notifications': 'Notifications',
    'syncNow': 'Sync now',
    'pendingCountLabel': '{count} pending',
    'signOut': 'Sign out',
    'deleteAccount': 'Delete account',
    'signOutQuestion': 'Sign out?',
    'signOutBody':
        'Any records already saved on this device will stay here until you sign in again.',
    'deleteAccountQuestion': 'Delete account?',
    'deleteAccountBody':
        'This permanently deletes your account and all of your data. This cannot be undone.',
    'deletingAccount': 'Deleting your account…',
    'couldntDeleteAccount': "We couldn't delete your account right now.",

    // ── Notifications ─────────────────────────────────────────────────────
    'markAllRead': 'Mark all as read',
    'noNotifications': 'No notifications yet',
    'noNotificationsSubtitle': 'New credits and payments will show up here.',
    'paymentReceivedTitle': 'Payment received — {shop}',
    'newCreditTitle': 'New credit — {shop}',

    // ── Receipt ───────────────────────────────────────────────────────────
    'appName': 'DUBE',
    'payment': 'Payment',
    'qtyLabel': 'Qty',
    'unitPrice': 'Unit price',
    'unitLabel': 'Unit',
    'totalPrice': 'Total',
    'outstanding': 'Outstanding',
    'paymentMethodLabel': 'Payment method',
    'reference': 'Reference',
    'remainingBalance': 'Remaining balance',
    'receiptCopied': 'Receipt copied',
    'receiptShareFailed': 'Could not share the receipt. Try again.',
    'receipt': 'Receipt',
    'copyReceipt': 'Copy receipt',
    'shareReceipt': 'Share receipt',
    'shopName': 'Shop',
    'dateTime': 'Date/Time',
    'paymentAmount': 'Payment amount',
    'transactionType': 'Transaction type',
    'pendingSynchronization': 'Pending synchronization',
    'productName': 'Product',

    // ── Reports ───────────────────────────────────────────────────────────
    'reportsTitle': 'Reports',
    'retry': 'Retry',
    'last7Days': 'Last 7 days',
    'thisMonth': 'This month',
    'creditSales': 'Credit sales',
    'salesCount': '{count} sales',
    'paymentsReceived': 'Payments',
    'paymentsCount': '{count} payments',
    'outstandingLabel': 'Outstanding credit',
    'allTime': 'All time',
    'customersOwing': 'Customers owing',
    'customersOwingSub': 'with a balance',
    'pendingInPeriod': '{count} entries in this period are still waiting to sync.',
    'couldNotLoadReports': 'Could not load reports.',

    // ── Onboarding ─────────────────────────────────────────────────────────
    'onboardingSkip': 'Skip',
    'onboardingNext': 'Next',
    'onboardingBack': 'Back',
    'onboardingGetStarted': 'Get started',
    'onboardingReplay': 'Replay introduction',
    'onboardingWelcomeTitle': 'Welcome to dube',
    'onboardingWelcomeBody':
        'Give credit with confidence. Record every payment and keep your shop’s books in sync — all in one place.',
    'onboardingCreditTitle': 'Give credit in seconds',
    'onboardingCreditBody':
        'Add a customer, list the items and see the total instantly. No paperwork, no guesswork.',
    'onboardingPaymentTitle': 'Record payments clearly',
    'onboardingPaymentBody':
        'One tap logs a payment, updates the balance and sends a receipt — just by name, no phone number needed.',
    'onboardingDashboardTitle': 'Your shop, at a glance',
    'onboardingDashboardBody':
        'See who owes you, track totals and watch your numbers grow with live charts.',
    'onboardingPrivacyTitle': 'Your privacy',
    'onboardingPrivacyBody':
        'Dube saves your shop, customers, sales and payments on this device so the app opens offline. '
        'We use your phone number to link your credit records and to send sale and payment messages. '
        'We never sell your data; you can delete your account in Settings.',
    'onboardingItemOne': 'Sugar 1 kg',
    'onboardingItemTwo': 'Oil 5 liter',
    'onboardingItemThree': 'Rice 5 kg',
    'onboardingPaidLabel': 'Payment received',
    'onboardingAfterLabel': 'After payment',
  };
}

class _AmStrings extends DubeStrings {
  const _AmStrings();

  @override
  DubeLanguage get language => DubeLanguage.amharic;

  @override
  Map<String, String> get values => _am;

  static const Map<String, String> _am = {
    // ── Auth / shared ─────────────────────────────────────────────────────
    'languageLabel': 'አማርኛ',
    'phoneNumber': 'የስልክ ቁጥር',
    'phoneHint': '09 11 23 45 67',
    'password': 'የይለፍ ቃል',
    'passwordHint': '6 አሃዝ',
    'register': 'ተመዝገብ',
    'signIn': 'ግባ',
    'goodMorning': 'እንደምን አደሩ',
    'goodAfternoon': 'እንደምን ዋሉ',
    'goodEvening': 'እንደምን አመሹ',
    'loginTitle': 'እንኳን ደህና ተመለሱ',
    'loginSubtitle': 'በስልክ ቁጥርዎ ወደ ዱቤ ሱቅ መለያዎ ይግቡ',
    'loginPhoneHelp': 'የተመዘገቡበትን ቁጥር ይጠቀሙ (09…፣ 07… ወይም +251…)።',
    'loginTagline': 'አሁን ግዛ፣ በኋላ ክፈል — በታማኝነት።',
    'splashTagline': 'ሱቅ ባለቤቶችና ደንበኞች፣\nበእምነት የተሳሰሩ።',
    'newToDube': 'ዱቤን አዲስ ነዎት?',
    'errEnterPhone': 'የስልክ ቁጥርዎን ያስገቡ።',
    'errPhoneOnly': 'የስልክ ቁጥሮች ብቻ — ቁጥርዎን ያስገቡ፣ ለምሳሌ 09…፣ 07… ወይም +251…',
    'errValidPhone': 'ትክክለኛ የኢትዮጵያ ስልክ ቁጥር ያስገቡ፣ ለምሳሌ 0912345678።',
    'errEnterPassword': '6 አሃዝ የይለፍ ቃልዎን ያስገቡ።',
    'errPasswordSixDigits': 'የይለፍ ቃል በትክክል 6 አሃዝ መሆን አለበት።',
    'errSignInFailed': 'መግባት አልተቻለም። እባክዎ ግንኙነትዎን ያረጋግጡ።',
    'errInvalidCredentials': 'የተሳሳተ የስልክ ቁጥር ወይም የይለፍ ቃል።',
    'errAlreadyRegistered': 'ይህ የስልክ ቁጥር አስቀድሞ ተመዝግቧል። እባክዎ ይግቡ።',
    'errNotConfirmed': 'ከመግባትዎ በፊት መለያዎን ያረጋግጡ።',
    'errTooManyAttempts': 'ብዙ ሙከራዎች። እባክዎ ቆይተው እንደገና ይሞክሩ።',
    'registerTitle': 'የሱቅ ባለቤት ምዝገባ',
    'registerHeading': 'የሱቅ መለያዎን ያዘጋጁ',
    'yourName': 'ስምዎ',
    'yourNameHint': 'ለምሳሌ መራፍ',
    'errEnterName': 'ስምዎን ያስገቡ።',
    'registerPhoneHelp': 'ይህ የመግቢያ ቁጥርዎ ነው። 09…፣ 07… ወይም +251… ይጠቀሙ።',
    'choosePassword': '6 አሃዝ የይለፍ ቃል ይምረጡ።',
    'confirmPassword': 'የይለፍ ቃል ያረጋግጡ',
    'errPasswordsMismatch': 'የይለፍ ቃላት አይመሳሰሉም።',
    'registerSignInNote': 'በስልክ ቁጥርዎ እና በ6 አሃዝ የይለፍ ቃልዎ ይገባሉ።',
    'registerCreatedPending': 'መለያ ተፈጥሯል። አረጋግጡት፣ ከዚያ በስልክ ቁጥርዎ ይግቡ።',
    'errCreateFailed': 'መለያዎን መፍጠር አልተቻለም። እባክዎ እንደገና ይሞክሩ።',

    // ── Forgot password (Telegram code) ───────────────────────────────────
    'forgotPassword': 'የይለፍ ቃል ረስተሃል?',
    'forgotPasswordTitle': 'የይለፍ ቃልዎን ይቀይሩ',
    'forgotPasswordIntro':
        'የተመዘገቡበትን የስልክ ቁጥር ያስገቡ። የ6 አሃዝ ኮድ ከቁጥርዎ ጋር '
        'የተገናኘው የቴሌግራም ውይይት ይልካለን።',
    'forgotPasswordTelegramNote':
        'ቁጥርዎ ገና ካልተገናኘ፣ ከታች ይጫኑ፣ በቴሌግራም START ይጫኑ፣ '
        'ከዚያ ስልክ ቁጥርዎን ያጋሩ።',
    'openDubeBot': '@Dubeapp_botን በቴሌግራም ክፈት',
    'openDubeBotFailed':
        'ቴሌግራምን መክፈት አልተቻለም። @Dubeapp_botን ፈልገው ይክፈቱ።',
    'sendResetCode': 'ኮድ ላክ',
    'resetCode': 'የማስተካከያ ኮድ',
    'resetCodeHint': 'ከቴሌግራም የመጣ 6 አሃዝ',
    'newPassword': 'አዲስ የይለፍ ቃል',
    'confirmNewPassword': 'አዲሱን የይለፍ ቃል ያረጋግጡ',
    'changePassword': 'የይለፍ ቃል ይቀይሩ',
    'resendCode': 'አዲስ ኮድ ላክ',
    'codeSentTo': 'ኮድ ወደ {phone} ተልኳል። በ5 ደቂቃዎች ውስጥ ያበቃል።',
    'resetPasswordDone':
        'የይለፍ ቃል ተቀይሯል። በአዲሱ 6 አሃዝ የይለፍ ቃል ይግቡ።',
    'backToSignIn': 'ወደ መግቢያ ተመለስ',
    'resetErrNoAccount': 'በዚህ የስልክ ቁጥር የተመዘገበ መለያ የለም።',
    'resetErrTelegramNotLinked':
        'መጀመሪያ @Dubeapp_botን በቴሌግራም ክፈቱ፣ /start ይጫኑና '
        'ስልክ ቁጥርዎን ያጋሩ።',
    'resetErrTelegramNotConfigured':
        'የቴሌግራም ቦት ገና አልተዋቀረም። እባክዎ ቆይተው እንደገና ይሞክሩ።',
    'resetErrCooldown': 'ሌላ ኮድ ከመጠየቅዎ በፊት አንድ ደቂቃ ይጠብቁ።',
    'resetErrExpired': 'ኮዱ ጊዜው አልፎበታል። እባክዎ አዲስ ይጠይቁ።',
    'resetErrInvalidCode': 'ያ ኮድ ትክክል አይደለም። እባክዎ እንደገና ይሞክሩ።',
    'resetErrTooMany':
        'ብዙ የተሳሳቱ ኮዶች። እባክዎ አዲስ ኮድ ይጠይቁ።',
    'resetErrOffline':
        'የኢንተርኔት ግንኙነት የለም። እባክዎ ከመስመር ጋር ተገናኝተው እንደገና ይሞክሩ።',
    'resetErrGeneric': 'የይለፍ ቃል መቀየር አልተቻለም። እባክዎ እንደገና ይሞክሩ።',

    // ── Shared widgets ────────────────────────────────────────────────────
    'today': 'ዛሬ',
    'yesterday': 'ትናንት',
    'noPhone': 'ስልክ የለም',
    'myShop': 'የእኔ ሱቅ',
    'settled': 'ንጹህ',
    'owesAmount': 'ዕዳ {amount}',
    'loading': 'በመጫን ላይ…',
    'couldntLoad': 'መጫን አልተቻለም',
    'tryAgain': 'እንደገና ሞክር',
    'pending': 'በመጠባበቅ',
    'offlineMessage': 'ከመስመር ውጭ ነዎት — አሁንም ሽያጮችን መመዝገብ ይችላሉ።',
    'pendingChangeOne': '{count} ለውጥ በይነመረብ በመጠበቅ ላይ',
    'pendingChangeMany': '{count} ለውጦች በይነመረብ በመጠበቅ ላይ',

    // ── Shell ─────────────────────────────────────────────────────────────
    'loadingShop': 'ሱቅዎን በመጫን ላይ…',
    'couldntLoadShop': 'ሱቅዎን መጫን አልተቻለም።',
    'noShopYet': 'እስካሁን ሱቅ የለም',
    'noShopMessage':
        'ከመለያዎ ጋር የተያያዘ ሱቅ ማግኘት አልተቻለም። እባክዎ ድጋፍ ያግኙ።',
    'navHome': 'መነሻ',
    'navCustomers': 'ደንበኞች',
    'navTransactions': 'ግብይቶች',
    'navReports': 'ሪፖርቶች',
    'navProfile': 'መገለጫ',

    // ── Dashboard ─────────────────────────────────────────────────────────
    'couldntLoadDashboard': 'ዳሽቦርድዎን መጫን አልተቻለም።',
    'viewAll': 'ሁሉንም ይመልከቱ',
    'recentActivity': 'የቅርብ ጊዜ እንቅስቃሴ',
    'allSettled': 'ሁሉም ተከፍሏል',
    'noOutstanding': 'አሁን ዕዳ ያለበት ደንበኛ የለም።',
    'noActivityTitle': 'እስካሁን እንቅስቃሴ የለም',
    'noActivityMessage': 'እዚህ ለማየት ዱቤ ይስጡ ወይም ክፍያ ይመዝግቡ።',
    'paymentReceived': 'ክፍያ ተቀብሏል',
    'outstandingCredit': 'ያልተከፈለ ዱቤ',
    'acrossCustomersOne': 'በ{count} ደንበኛ ላይ ክፍት ዕዳ',
    'acrossCustomersMany': 'በ{count} ደንበኞች ላይ ክፍት ዕዳ',
    'showAmounts': 'መጠኖችን አሳይ',
    'hideAmounts': 'መጠኖችን ደብቅ',
    'todaysSales': 'የዛሬ ሽያጮች',
    'receivedToday': 'ዛሬ የተቀበሉ',
    'openDebts': 'ክፍት ዕዳዎች',
    'giveCredit': 'ዱቤ ስጥ',
    'recordPayment': 'ክፍያ መዝግብ',

    // ── Customers ─────────────────────────────────────────────────────────
    'customersTitle': 'ደንበኞች',
    'searchCustomers': 'ደንበኞችን በስም ወይም በስልክ ይፈልጉ',
    'noMatches': 'ተመሳሳይ የለም',
    'noMatchesQuery':
        '"{query}" የሚመሳሰል ደንበኛ የለም። ሌላ ስም ወይም ስልክ ይሞክሩ።',
    'noCustomersYet': 'እስካሁን ደንበኞች የሉም',
    'noCustomersMessage':
        'ለመጀመሪያ ጊዜ ዱቤ ሲሰጡ፣ ያ ደንበኛ በራስ-ሰር እዚህ ይታያል።',
    'couldntLoadCustomers': 'ደንበኞችዎን መጫን አልተቻለም።',

    // ── Transactions ──────────────────────────────────────────────────────
    'transactionsTitle': 'ግብይቶች',
    'searchTransactions': 'በምርት ወይም በደንበኛ ይፈልጉ…',
    'allTab': 'ሁሉም',
    'credit': 'ዱቤ',
    'payments': 'ክፍያዎች',
    'couldntLoadTransactions': 'ግብይቶችን መጫን አልተቻለም።',
    'noMatchingSales': 'ተመሳሳይ ሽያጭ የለም',
    'noCreditSalesYet': 'እስካሁን የዱቤ ሽያጭ የለም',
    'tryDifferentSearch': 'ሌላ ፍለጋ ይሞክሩ።',
    'giveCreditToStart': 'መዝገብዎን ለመጀመር ዱቤ ይስጡ።',
    'noMatchingPayments': 'ተመሳሳይ ክፍያ የለም',
    'noPaymentsYet': 'እስካሁን ክፍያ የለም',
    'paymentsAppearHere': 'የሚሰበስቡት ክፍያ እዚህ ይታያል።',
    'nothingHereYet': 'እስካሁን እዚህ ምንም የለም',
    'creditAndPaymentsAppear': 'የዱቤ ሽያጮች እና ክፍያዎች እዚህ ይታያሉ።',
    'noResultsFor': 'ለ"{query}" ውጤት የለም',
    'deleteThisSale': 'ይህን ሽያጭ ይሰርዙ?',
    'deleteSaleBody':
        '{customer} የተሸጠውን {product} ({amount}) ለዘላለም ይሰርዙ? ይህ መቀልበስ አይቻልም።',
    'cancel': 'ተወው',
    'delete': 'ሰርዝ',
    'saleDeleted': 'ሽያጭ ተሰርዟል',
    'couldntDeleteSale': 'ይህን ሽያጭ መሰረዝ አልተቻለም።',
    'deleteThisSaleTooltip': 'ይህን ሽያጭ ሰርዝ',
    'paid': 'ተከፍሏል',
    'unpaid': 'ያልተከፈለ',
    'cash': 'ጥሬ ገንዘብ',
    'other': 'ሌላ',

    // ── Give credit ───────────────────────────────────────────────────────
    'giveCreditTitle': 'ዱቤ ስጥ',
    'saleTotal': 'የሽያጭ ጠቅላላ',
    'autoCalculated': 'ከመጠን × የአሃድ ዋጋ በራስ-ሰር ይሰላል',
    'customerName': 'የደንበኛ ስም',
    'customerPhone': 'የደንበኛ ስልክ',
    'product': 'ምርት',
    'quantity': 'መጠን',
    'unitPriceEtb': 'የአሃድ ዋጋ (ብር)',
    'dueDateOptional': 'የመክፈያ ቀን (አማራጭ)',
    'dueDate': 'የመክፈያ ቀን',
    'notesOptional': 'ማስታወሻ (አማራጭ)',
    'recordCreditSale': 'የዱቤ ሽያጭ መዝግብ',
    'giveCreditFooter':
        'ይህ ከተመሳሰለ በኋላ ደንበኛው ማሳወቂያ ያገኛል፣ ቀሪ ሒሳቡም ወዲያውኑ ይዘመናል።',
    'errEnterCustomerName': 'የደንበኛውን ስም ያስገቡ።',
    'errWhatDidTheyBuy': 'ምን ገዙ?',
    'errQty': 'መጠን',
    'errPrice': 'ዋጋ',
    'savedLocally': 'በዚህ መሣሪያ ተቀምጧል — መስመር ላይ ሲሆኑ ይመሳሰላል።',
    'creditRecordedFor': 'ዱቤ ለ{name} ተመዝግቧል።',
    'couldntRecordCredit': 'የዱቤ ሽያጩን መመዝገብ አልተቻለም።',

    // ── Record payment ────────────────────────────────────────────────────
    'recordPaymentTitle': 'ክፍያ መዝግብ',
    'chooseCustomer': 'ደንበኛ ይምረጡ',
    'recordFirstCredit':
        'የደንበኛ ዝርዝርዎን ለመገንባት የመጀመሪያ የዱቤ ሽያጭዎን ይመዝግቡ።',
    'collectingFrom': 'የሚሰበሰብበት',
    'noCustomerSelected': 'ደንበኛ አልተመረጠም',
    'phoneOptional': 'ስልክ አማራጭ',
    'choose': 'ምረጥ',
    'openBalance': 'ክፍት ቀሪ',
    'amountEtb': 'መጠን (ብር)',
    'errEnterAmount': 'የተቀበሉትን መጠን ያስገቡ።',
    'paymentFooter':
        'ክፍያ እንደ የተለየ የመዝገብ ረድፍ ይመዘገባል እና ዋናውን ሽያጭ በጭራሽ አያስተካክልም።',
    'couldntRecordPayment': 'ክፍያውን መመዝገብ አልተቻለም።',
    'paymentRecorded': 'ክፍያ ተመዝግቧል',
    'paymentFrom': '{amount} ከ{customer}',
    'viewReceipt': 'ደረሰኝ ይመልከቱ',
    'done': 'ተከናውኗል',

    // ── Customer details ──────────────────────────────────────────────────
    'customerTitle': 'ደንበኛ',
    'clearCredit': 'ዱቤ አጽዳ',
    'outstandingBalance': 'ያልተከፈለ ቀሪ',
    'openBalanceToCollect': 'ሊሰበሰብ የሚገባ ክፍት ቀሪ',
    'noOpenBalance': 'ይህ ደንበኛ ክፍት ቀሪ የለውም',
    'totalSales': 'ጠቅላላ ሽያጭ',
    'totalPaid': 'ጠቅላላ የተከፈለ',
    'sendToCustomer': 'ለደንበኛ ላክ',
    'sales': 'ሽያጮች',
    'hasAccount': 'መለያ አለው',
    'yes': 'አዎ',
    'no': 'አይ',
    'ledger': 'መዝገብ',
    'noRecordsYet': 'እስካሁን መዝገብ የለም',
    'noRecordsMessage': 'የዚህ ደንበኛ የዱቤ ሽያጮች እና ክፍያዎች እዚህ ይታያሉ።',
    'deleteCustomerTooltip': 'ደንበኛ ሰርዝ',
    'creditSale': 'የዱቤ ሽያጭ',
    'balanceShort': 'ቀሪ {amount}',
    'deleteCustomerTitle': 'ይህን ደንበኛ ይሰርዙ?',
    'deleteCustomerBody':
        'ይህ በሱቅዎ ላለው ደንበኛ ሁሉንም ሽያጭ እና ክፍያ ያስወግዳል። ይህ መቀልበስ አይቻልም።',
    'couldntDeleteCustomer': 'ይህን ደንበኛ መሰረዝ አልተቻለም።',
    'clearCreditTitle': 'ያልተከፈለ ዱቤ ይጽዳ?',
    'clearCreditBody':
        'የ{name}ን ሙሉ ቀሪ ለማጽዳት {count} ክፍት የዱቤ ሽያጭ(ዎች) እንደተከፈሉ ይመዘግባል። ክፍያ አይመዘገብም።',
    'noOpenCredit': 'ይህ ደንበኛ የሚጸዳ ክፍት ዱቤ የለውም።',
    'creditCleared': 'ዱቤ ተጸድቷል ({count} ሽያጭ)።',
    'couldntClearSome': 'ከ{cleared} ሽያጭ {failed} ማጽዳት አልተቻለም።',
    'couldntClearCredit': 'ዱቤውን ማጽዳት አልተቻለም።',
    'markedAsUnpaid': 'ያልተከፈለ ተብሎ ተመዝግቧል።',
    'markedAsPaid': 'ተከፍሏል ተብሎ ተመዝግቧል። ክፍያ አልተመዘገበም።',
    'markAsPaid': 'ተከፍሏል ብለህ መዝግብ',
    'markAsUnpaid': 'ያልተከፈለ ብለህ መዝግብ',
    'markPaidSub': 'ይህን ሽያጭ ክፍያ ሳይመዘገብ እንደተከፈለ ያመለክታል።',
    'markUnpaidSub': 'የክፍያ ሁኔታ ምልክቱን ብቻ ይሰርዛል።',
    'editSale': 'ሽያጭ አስተካክል',
    'editSaleSub': 'ምርት፣ መጠን እና የአሃድ ዋጋ',
    'deleteSale': 'ሽያጭ ሰርዝ',
    'deleteSaleSub': 'ይህን የዱቤ ሽያጭ ለዘላለም ያስወግዳል',
    'errEnterProductName': 'የምርቱን ስም ያስገቡ።',
    'errEnterQuantity': 'መጠን ያስገቡ',
    'errEnterPrice': 'ዋጋ ያስገቡ',
    'saveChanges': 'ለውጦችን አስቀምጥ',
    'couldntUpdateSale': 'ሽያጩን ማዘመን አልተቻለም።',
    'balanceSummary': 'የቀሪ ሒሳብ ማጠቃለያ',
    'balanceSummarySub': 'ጠቅላላ ዱቤ፣ ክፍያዎች እና ያልተከፈለ ቀሪ',
    'fullStatement': 'ሙሉ መግለጫ',
    'fullStatementSub': 'እያንዳንዱ ሽያጭ እና ክፍያ፣ በየመስመሩ',
    'reviewStatement': 'መግለጫ ይገምግሙ',
    'longSmsWarning':
        'ይህ መልእክት ከመደበኛ ኤስኤምኤስ ይረዝማል እና ሲላክ ወደ ብዙ መልእክቶች ሊከፈል ይችላል።',
    'toRecipient': 'ለ: {recipient}',
    'sendViaSms': 'በኤስኤምኤስ ላክ',
    'noValidPhone': 'ይህ ደንበኛ መልእክት ለመላክ የሚሆን ትክክለኛ ስልክ ቁጥር የለውም።',
    'couldntOpenMessaging': 'የመልእክት መተግበሪያዎን መክፈት አልተቻለም። እባክዎ እንደገና ይሞክሩ።',

    // ── Profile ───────────────────────────────────────────────────────────
    'profile': 'መገለጫ',
    'noPhoneLinked': 'ስልክ አልተያዘም',
    'shopkeeper': 'ሱቅ ባለቤት',
    'customerRole': 'ደንበኛ',
    'synced': 'ተመሳስሏል',
    'offline': 'ከመስመር ውጭ',
    'recordsPendingOne': '{count} መዝገብ በመጠባበቅ · ለማመሳሰል ይንኩ',
    'recordsPendingMany': '{count} መዝገቦች በመጠባበቅ · ለማመሳሰል ይንኩ',
    'allBackedUp': 'ሁሉም መዝገቦች ተቀምጠዋል',
    'sync': 'አመሳስል',
    'notifications': 'ማሳወቂያዎች',
    'syncNow': 'አሁን አመሳስል',
    'pendingCountLabel': '{count} በመጠባበቅ',
    'signOut': 'ውጣ',
    'deleteAccount': 'መለያ ሰርዝ',
    'signOutQuestion': 'መውጣት?',
    'signOutBody':
        'በዚህ መሣሪያ ላይ ተቀምጠው ያሉ መዝገቦች እንደገና እስኪገቡ ድረስ እዚህ ይቆያሉ።',
    'deleteAccountQuestion': 'መለያ ይሰረዝ?',
    'deleteAccountBody':
        'ይህ መለያዎን እና ሁሉንም መረጃዎን ለዘላለም ይሰርዛል። ይህ መቀልበስ አይቻልም።',
    'deletingAccount': 'መለያዎን በመሰረዝ ላይ…',
    'couldntDeleteAccount': 'አሁን መለያዎን መሰረዝ አልተቻለም።',

    // ── Notifications ─────────────────────────────────────────────────────
    'markAllRead': 'ሁሉንም እንደተነበበ ምልክት አድርግ',
    'noNotifications': 'እስካሁን ማሳወቂያ የለም',
    'noNotificationsSubtitle': 'አዲስ ዱቤዎች እና ክፍያዎች እዚህ ይታያሉ።',
    'paymentReceivedTitle': 'ክፍያ ተቀብሏል — {shop}',
    'newCreditTitle': 'አዲስ ዱቤ — {shop}',

    // ── Receipt ───────────────────────────────────────────────────────────
    'appName': 'DUBE',
    'payment': 'ክፍያ',
    'qtyLabel': 'ብዛት',
    'unitPrice': 'የአሃድ ዋጋ',
    'unitLabel': 'አሃድ',
    'totalPrice': 'ጠቅላላ',
    'outstanding': 'ያልተከፈለ',
    'paymentMethodLabel': 'የክፍያ ዘዴ',
    'reference': 'ማጣቀሻ',
    'remainingBalance': 'ቀሪ ሂሳብ',
    'receiptCopied': 'ደረሰኝ ተቀድቷል',
    'receiptShareFailed': 'ደረሰኙን ማጋራት አልተቻለም። እንደገና ይሞክሩ።',
    'receipt': 'ደረሰኝ',
    'copyReceipt': 'ደረሰኝ ቅዳ',
    'shareReceipt': 'ደረሰኝ አጋራ',
    'shopName': 'ሱቅ',
    'dateTime': 'ቀን/ሰዓት',
    'paymentAmount': 'የክፍያ መጠን',
    'transactionType': 'የግብይት ዓይነት',
    'pendingSynchronization': 'በማመሳሰል ላይ',
    'productName': 'ምርት',

    // ── Reports ───────────────────────────────────────────────────────────
    'reportsTitle': 'ሪፖርቶች',
    'retry': 'እንደገና ሞክር',
    'last7Days': 'ያለፉት 7 ቀናት',
    'thisMonth': 'በዚህ ወር',
    'creditSales': 'የዱቤ ሽያጮች',
    'salesCount': '{count} ሽያጮች',
    'paymentsReceived': 'ክፍያዎች',
    'paymentsCount': '{count} ክፍያዎች',
    'outstandingLabel': 'ያልተከፈለ ዱቤ',
    'allTime': 'የሁሉም ጊዜ',
    'customersOwing': 'ዕዳ ያለባቸው ደንበኞች',
    'customersOwingSub': 'ቀሪ ያላቸው',
    'pendingInPeriod': 'በዚህ ጊዜ ውስጥ {count} ግቤቶች አሁንም ለመመሳሰል በመጠባበቅ ላይ ናቸው።',
    'couldNotLoadReports': 'ሪፖርቶችን መጫን አልተቻለም።',

    // ── Onboarding ─────────────────────────────────────────────────────────
    'onboardingSkip': 'ዝለል',
    'onboardingNext': 'ቀጣይ',
    'onboardingBack': 'ተመለስ',
    'onboardingGetStarted': 'ጀምር',
    'onboardingReplay': 'መግቢያን እንደገና አሳይ',
    'onboardingWelcomeTitle': 'ወደ ዱቤ እንኳን ደህና መጡ',
    'onboardingWelcomeBody':
        'በመተማመን ዱቤ ስጥ። እያንዳንዱን ክፍያ መዝግብ እና የሱቅዎን ሒሳብ በአንድ ቦታ ያመሳስሉ።',
    'onboardingCreditTitle': 'ዱቤን በሴኮንዶች ውስጥ ስጥ',
    'onboardingCreditBody':
        'ደንበኛ ጨምር፣ እቃዎቹን ዘርዝር እና ጠቅላላውን ወዲያውኑ ይመልከቱ። ወረቀትም ሆነ ግምት የለም።',
    'onboardingPaymentTitle': 'ክፍያዎችን በግልጽ መዝግብ',
    'onboardingPaymentBody':
        'አንድ መንካት ክፍያን ይመዘግባል፣ ቀሪውን ያዘምናል እና ደረሰኝ ይልካል — በስም ብቻ፣ የስልክ ቁጥር አያስፈልግም።',
    'onboardingDashboardTitle': 'ሱቅዎ በአንድ እይታ',
    'onboardingDashboardBody':
        'ማን እዳ እንዳለበት ይመልከቱ፣ ድምሮችን ይከታተሉ እና ቁጥሮችዎን በሕያው ገበቶች ይመልከቱ።',
    'onboardingPrivacyTitle': 'የእርስዎ ግላዊነት',
    'onboardingPrivacyBody':
        'ዱቤ የሱቅዎን፣ ደንበኞችዎን፣ ሽያጮችዎንና ክፍያዎችዎን በዚህ መሣሪያ ላይ ያከማቻል፣ መተግበሪያው ከመስመር ውጭም በፍጥነት እንዲከፈት። '
        'የዱቤ መዝገቦችዎን ለማያያዝ እና የሽያጭና የክፍያ መልዕክቶችን ለመላክ የስልክ ቁጥርዎን እንጠቀማለን። '
        'መረጃዎን አንሸጥም፤ በቅንብሮች ውስጥ መለያዎን መሰረዝ ይችላሉ።',
    'onboardingItemOne': 'ስኳር 1 ኪግ',
    'onboardingItemTwo': 'ዘይት 5 ሊትር',
    'onboardingItemThree': 'ሩዝ 5 ኪግ',
    'onboardingPaidLabel': 'ክፍያ ደርሷል',
    'onboardingAfterLabel': 'ከክፍያ በኋላ',
  };
}
