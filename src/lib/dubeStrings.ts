export type DubeLang = 'en' | 'am';

type Copy = {
  languageLabel: string;
  onboardingSkip: string;
  onboardingNext: string;
  onboardingBack: string;
  onboardingGetStarted: string;
  onboardingPrivacyTitle: string;
  onboardingPrivacyBody: string;
  onboardingItemOne: string;
  onboardingItemTwo: string;
  onboardingItemThree: string;
  onboardingPaidLabel: string;
  onboardingAfterLabel: string;
  totalPrice: string;
  creditSales: string;
  paymentsReceived: string;
  reportsTitle: string;
  outstandingBalance: string;
  customersOwing: string;
  loginTagline: string;
  loginTitle: string;
  loginSubtitle: string;
  loginPhoneHelp: string;
  phoneNumber: string;
  phoneHint: string;
  password: string;
  passwordHint: string;
  forgotPassword: string;
  signIn: string;
  newToDube: string;
  register: string;
  registerTitle: string;
  registerHeading: string;
  yourName: string;
  yourNameHint: string;
  choosePassword: string;
  confirmPassword: string;
  registerSignInNote: string;
  errEnterPhone: string;
  errValidPhone: string;
  errEnterPassword: string;
  errPasswordSixDigits: string;
  errInvalidCredentials: string;
  errSignInFailed: string;
  errEnterName: string;
  errPasswordsMismatch: string;
  errCreateFailed: string;
  errAlreadyRegistered: string;
  signingIn: string;
};

const en: Copy = {
  languageLabel: 'English',
  onboardingSkip: 'Skip',
  onboardingNext: 'Next',
  onboardingBack: 'Back',
  onboardingGetStarted: 'Get started',
  onboardingPrivacyTitle: 'Your privacy',
  onboardingPrivacyBody:
    'Dube saves your shop, customers, sales and payments on this device so the app opens offline. ' +
    'We use your phone number to link your credit records and to send sale and payment messages. ' +
    'We never sell your data; you can delete your account in Settings.',
  onboardingItemOne: 'Sugar 1 kg',
  onboardingItemTwo: 'Oil 5 liter',
  onboardingItemThree: 'Rice 5 kg',
  onboardingPaidLabel: 'Payment received',
  onboardingAfterLabel: 'After payment',
  totalPrice: 'Total',
  creditSales: 'Credit sales',
  paymentsReceived: 'Payments',
  reportsTitle: 'Reports',
  outstandingBalance: 'Outstanding balance',
  customersOwing: 'Customers owing',
  loginTagline: 'Buy now, pay later — the honest way.',
  loginTitle: 'Welcome back',
  loginSubtitle: 'Sign in to your dube shop account with your phone number',
  loginPhoneHelp: 'Use the number you registered with (09…, 07… or +251…).',
  phoneNumber: 'Phone number',
  phoneHint: '09 11 23 45 67',
  password: 'Password',
  passwordHint: '6 digits',
  forgotPassword: 'Forgot password?',
  signIn: 'Sign in',
  newToDube: 'New to dube?',
  register: 'Register',
  registerTitle: 'Shopkeeper sign-up',
  registerHeading: 'Set up your shop account',
  yourName: 'Your name',
  yourNameHint: 'e.g. Meraf',
  choosePassword: 'Choose a 6-digit password.',
  confirmPassword: 'Confirm password',
  registerSignInNote: 'You sign in with your phone number and 6-digit password.',
  errEnterPhone: 'Enter your phone number.',
  errValidPhone: 'Enter a valid Ethiopian phone number, e.g. 0912345678.',
  errEnterPassword: 'Enter your 6-digit password.',
  errPasswordSixDigits: 'Password must be exactly 6 digits.',
  errInvalidCredentials: 'Incorrect phone number or password.',
  errSignInFailed: 'Unable to sign in. Please check your connection.',
  errEnterName: 'Enter your name.',
  errPasswordsMismatch: 'Passwords do not match.',
  errCreateFailed: 'Unable to create your account. Please try again.',
  errAlreadyRegistered:
    'This phone number is already registered. Please sign in instead.',
  signingIn: 'Signing in…',
};

const am: Copy = {
  languageLabel: 'አማርኛ',
  onboardingSkip: 'ዝለል',
  onboardingNext: 'ቀጣይ',
  onboardingBack: 'ተመለስ',
  onboardingGetStarted: 'ጀምር',
  onboardingPrivacyTitle: 'የእርስዎ ግላዊነት',
  onboardingPrivacyBody:
    'ዱቤ የሱቅዎን፣ ደንበኞችዎን፣ ሽያጮችዎንና ክፍያዎችዎን በዚህ መሣሪያ ላይ ያከማቻል፣ መተግበሪያው ከመስመር ውጭም በፍጥነት እንዲከፈት። ' +
    'የዱቤ መዝገቦችዎን ለማያያዝ እና የሽያጭና የክፍያ መልዕክቶችን ለመላክ የስልክ ቁጥርዎን እንጠቀማለን። ' +
    'መረጃዎን አንሸጥም፤ በቅንብሮች ውስጥ መለያዎን መሰረዝ ይችላሉ።',
  onboardingItemOne: 'ስኳር 1 ኪግ',
  onboardingItemTwo: 'ዘይት 5 ሊትር',
  onboardingItemThree: 'ሩዝ 5 ኪግ',
  onboardingPaidLabel: 'ክፍያ ደርሷል',
  onboardingAfterLabel: 'ከክፍያ በኋላ',
  totalPrice: 'ጠቅላላ',
  creditSales: 'የዱቤ ሽያጮች',
  paymentsReceived: 'ክፍያዎች',
  reportsTitle: 'ሪፖርቶች',
  outstandingBalance: 'ያልተከፈለ ቀሪ',
  customersOwing: 'ዕዳ ያለባቸው ደንበኞች',
  loginTagline: 'አሁን ግዛ፣ በኋላ ክፈል — በታማኝነት።',
  loginTitle: 'እንኳን ደህና ተመለሱ',
  loginSubtitle: 'በስልክ ቁጥርዎ ወደ ዱቤ ሱቅ መለያዎ ይግቡ',
  loginPhoneHelp: 'የተመዘገቡበትን ቁጥር ይጠቀሙ (09…፣ 07… ወይም +251…)።',
  phoneNumber: 'የስልክ ቁጥር',
  phoneHint: '09 11 23 45 67',
  password: 'የይለፍ ቃል',
  passwordHint: '6 አሃዝ',
  forgotPassword: 'የይለፍ ቃል ረስተሃል?',
  signIn: 'ግባ',
  newToDube: 'ዱቤን አዲስ ነዎት?',
  register: 'ተመዝገብ',
  registerTitle: 'የሱቅ ባለቤት ምዝገባ',
  registerHeading: 'የሱቅ መለያዎን ያዘጋጁ',
  yourName: 'ስምዎ',
  yourNameHint: 'ለምሳሌ መራፍ',
  choosePassword: '6 አሃዝ የይለፍ ቃል ይምረጡ።',
  confirmPassword: 'የይለፍ ቃል ያረጋግጡ',
  registerSignInNote: 'በስልክ ቁጥርዎ እና በ6 አሃዝ የይለፍ ቃልዎ ይገባሉ።',
  errEnterPhone: 'የስልክ ቁጥርዎን ያስገቡ።',
  errValidPhone: 'ትክክለኛ የኢትዮጵያ ስልክ ቁጥር ያስገቡ፣ ለምሳሌ 0912345678።',
  errEnterPassword: '6 አሃዝ የይለፍ ቃልዎን ያስገቡ።',
  errPasswordSixDigits: 'የይለፍ ቃል በትክክል 6 አሃዝ መሆን አለበት።',
  errInvalidCredentials: 'የተሳሳተ የስልክ ቁጥር ወይም የይለፍ ቃል።',
  errSignInFailed: 'መግባት አልተቻለም። እባክዎ ግንኙነትዎን ያረጋግጡ።',
  errEnterName: 'ስምዎን ያስገቡ።',
  errPasswordsMismatch: 'የይለፍ ቃላት አይመሳሰሉም።',
  errCreateFailed: 'መለያዎን መፍጠር አልተቻለም። እባክዎ እንደገና ይሞክሩ።',
  errAlreadyRegistered: 'ይህ የስልክ ቁጥር አስቀድሞ ተመዝግቧል። እባክዎ ይግቡ።',
  signingIn: 'በመግባት ላይ…',
};

export const dubeStrings: Record<DubeLang, Copy> = { en, am };

export const onboardingCopy: Record<DubeLang, { titles: string[]; bodies: string[] }> = {
  en: {
    titles: [
      'Welcome to dube',
      'Give credit in seconds',
      'Record payments clearly',
      'Your shop, at a glance',
    ],
    bodies: [
      'Give credit with confidence. Record every payment and keep your shop’s books in sync — all in one place.',
      'Add a customer, list the items and see the total instantly. No paperwork, no guesswork.',
      'One tap logs a payment, updates the balance and sends a receipt — just by name, no phone number needed.',
      'See who owes you, track totals and watch your numbers grow with live charts.',
    ],
  },
  am: {
    titles: [
      'እንኳን ወደ ዱቤ በደህና መጡ',
      'ዱቤን በሴኮንዶች ውስጥ ስጥ',
      'ክፍያዎችን በግልጽ መዝግብ',
      'ሱቅዎ በአንድ እይታ',
    ],
    bodies: [
      'የስቱ ክፍያዎች በግልጽ የሚመዘግቡ። እያንዳንዱን ክፍያ መዝግብ እና የሱቅዎን ሒሳብ በአንድ ቦታ ያመሳስሉ።',
      'ደንበኛ ጨምር፣ እቃዎቹን ዘርዝር እና ጠቅላላውን ወዲያውኑ ይመልከቱ። ወረቀትም ሆነ ግምት የለም።',
      'አንድ መንካት ክፍያን ይመዘግባል፣ ቀሪውን ያዘምናል እና ደረሰኝ ይልካል — በስም ብቻ፣ የስልክ ቁጥር አያስፈልግም።',
      'ማን እዳ እንዳለበት ይመልከቱ፣ ድምሮችን ይከታተሉ እና ቁጥሮችዎን በሕያው ገበቶች ይመልከቱ።',
    ],
  },
};

export const ONBOARDING_KEY = 'dube_onboarding_completed_v1';
/** Matches DubeLocaleController._prefsKey in the Flutter app. */
export const LANGUAGE_KEY = 'dube_language';
/** Previously used by the web port; read as a fallback during migration. */
export const LEGACY_LANGUAGE_KEY = 'dube_language_v1';
/** Flutter web's SharedPreferences prefix for the same preference. */
export const FLUTTER_LANGUAGE_KEY = `flutter.${LANGUAGE_KEY}`;
