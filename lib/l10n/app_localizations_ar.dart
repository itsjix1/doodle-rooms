// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get appTitle => 'غرف الرسم';

  @override
  String homeGreeting(String name) {
    return 'أهلاً، $name';
  }

  @override
  String get homeSubtitle => 'ماذا سنرسم اليوم؟';

  @override
  String profileAvatarLabel(String name) {
    return 'الصورة الشخصية لـ$name';
  }

  @override
  String get notificationsLabel => 'الإشعارات';

  @override
  String notificationsUnreadLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'الإشعارات، $count إشعار جديد',
      many: 'الإشعارات، $count إشعارًا جديدًا',
      few: 'الإشعارات، $count إشعارات جديدة',
      two: 'الإشعارات، إشعاران جديدان',
      one: 'الإشعارات، إشعار جديد',
    );
    return '$_temp0';
  }

  @override
  String get createBoardTitle => 'إنشاء لوحة جديدة';

  @override
  String get createBoardTag => 'ابدأ من جديد';

  @override
  String get createBoardButtonLabel => 'إنشاء لوحة جديدة';

  @override
  String get joinByCodeTitle => 'انضمام بكود';

  @override
  String get joinByCodeSubtitle => 'كود أو رابط دعوة';

  @override
  String get joinRandomTitle => 'انضمام عشوائي';

  @override
  String get joinRandomSubtitle => 'غرفة عامة متاحة';

  @override
  String get activeBoardsTitle => 'لوحاتي النشطة';

  @override
  String boardMembers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count عضو',
      many: '$count عضوًا',
      few: '$count أعضاء',
      two: 'عضوان',
      one: 'عضو واحد',
      zero: 'لا يوجد أعضاء',
    );
    return '$_temp0';
  }

  @override
  String get navHome => 'الرئيسية';

  @override
  String get navCommunity => 'المجتمع';

  @override
  String get navCreate => 'إنشاء';

  @override
  String get navProfile => 'حسابي';

  @override
  String get createScreenTitle => 'لوحة جديدة';

  @override
  String get joinScreenTitle => 'الانضمام إلى غرفة';

  @override
  String get communityScreenTitle => 'المجتمع';

  @override
  String get profileScreenTitle => 'الملف الشخصي';

  @override
  String get backLabel => 'رجوع';

  @override
  String get languageTitle => 'اللغة';

  @override
  String get languageArabic => 'العربية';

  @override
  String get languageEnglish => 'English';

  @override
  String get homeGreetingNoName => 'أهلاً!';

  @override
  String get welcomeTagline => 'ارسم مع أصدقائك معًا في غرف مشتركة.';

  @override
  String get welcomeCreateAccount => 'إنشاء حساب';

  @override
  String get welcomeSignIn => 'تسجيل الدخول';

  @override
  String get signUpTitle => 'أنشئ حسابك';

  @override
  String get signUpSubtitle => 'لن يستغرق الأمر سوى دقيقة.';

  @override
  String get signUpSubmit => 'إنشاء الحساب';

  @override
  String get haveAccountPrompt => 'لديك حساب بالفعل؟';

  @override
  String get displayNameLabel => 'الاسم الظاهر';

  @override
  String get displayNameHelper => 'الاسم الذي سيراه أصدقاؤك';

  @override
  String get usernameLabel => 'اسم المستخدم';

  @override
  String get usernameHelper => 'من 3 إلى 20 حرفًا: ⁦a–z⁩ و ⁦0–9⁩ و _';

  @override
  String get usernameChecking => 'جارٍ التحقق من التوفر…';

  @override
  String get usernameAvailable => 'اسم المستخدم هذا متاح';

  @override
  String get usernameTaken => 'اسم المستخدم هذا محجوز. جرّب اسمًا آخر.';

  @override
  String get usernameCheckFailed => 'تعذّر التحقق من التوفر الآن.';

  @override
  String get emailLabel => 'البريد الإلكتروني';

  @override
  String get passwordLabel => 'كلمة المرور';

  @override
  String passwordHelper(int min) {
    return '$min أحرف على الأقل';
  }

  @override
  String get showPassword => 'إظهار كلمة المرور';

  @override
  String get hidePassword => 'إخفاء كلمة المرور';

  @override
  String get birthDateLabel => 'تاريخ الميلاد';

  @override
  String get birthDateHint => 'اختر تاريخ ميلادك';

  @override
  String get birthDateHelper => 'يُستخدم فقط للتحقق من عمرك، ولن يظهر لأي أحد.';

  @override
  String get errorDisplayNameEmpty => 'أدخل الاسم الظاهر.';

  @override
  String errorDisplayNameTooLong(int max) {
    return 'يجب ألا يتجاوز الاسم الظاهر $max حرفًا.';
  }

  @override
  String get errorUsernameEmpty => 'اختر اسم مستخدم.';

  @override
  String errorUsernameTooShort(int min) {
    return 'يجب أن يتكوّن اسم المستخدم من $min أحرف على الأقل.';
  }

  @override
  String errorUsernameTooLong(int max) {
    return 'يجب ألا يتجاوز اسم المستخدم $max حرفًا.';
  }

  @override
  String get errorUsernameInvalid =>
      'استخدم أحرفًا إنجليزية صغيرة وأرقامًا والشرطة السفلية (_) فقط.';

  @override
  String get errorEmailEmpty => 'أدخل بريدك الإلكتروني.';

  @override
  String get errorEmailInvalid => 'أدخل عنوان بريد إلكتروني صحيحًا.';

  @override
  String get errorPasswordEmpty => 'أدخل كلمة المرور.';

  @override
  String errorPasswordTooShort(int min) {
    return 'يجب أن تتكوّن كلمة المرور من $min أحرف على الأقل.';
  }

  @override
  String get errorPasswordsDontMatch => 'كلمتا المرور غير متطابقتين.';

  @override
  String get errorBirthDateMissing => 'اختر تاريخ ميلادك.';

  @override
  String get errorBirthDateInFuture =>
      'لا يمكن أن يكون تاريخ الميلاد في المستقبل.';

  @override
  String errorTooYoung(int age) {
    return 'عذرًا، يجب أن يكون عمرك $age عامًا على الأقل للانضمام. يسعدنا انضمامك إلينا عندما تكبر!';
  }

  @override
  String get errorOtpInvalid => 'أدخل الرمز المكوّن من 6 أرقام.';

  @override
  String get verifyEmailTitle => 'تحقّق من بريدك الإلكتروني';

  @override
  String get verifyEmailMessage =>
      'أدخل الرمز المكوّن من 6 أرقام الذي أرسلناه إلى:';

  @override
  String get codeFieldLabel => 'رمز التحقق';

  @override
  String get verifyButton => 'تحقّق';

  @override
  String get resendCode => 'إعادة إرسال الرمز';

  @override
  String resendCodeIn(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: 'إعادة الإرسال بعد $seconds ثانية',
      many: 'إعادة الإرسال بعد $seconds ثانية',
      few: 'إعادة الإرسال بعد $seconds ثوانٍ',
      two: 'إعادة الإرسال بعد ثانيتين',
      one: 'إعادة الإرسال بعد ثانية واحدة',
    );
    return '$_temp0';
  }

  @override
  String get codeResent => 'أرسلنا إليك رمزًا جديدًا.';

  @override
  String get signInTitle => 'مرحبًا بعودتك';

  @override
  String get signInSubtitle => 'سجّل الدخول لتواصل الرسم.';

  @override
  String get signInSubmit => 'تسجيل الدخول';

  @override
  String get forgotPasswordLink => 'نسيت كلمة المرور؟';

  @override
  String get noAccountPrompt => 'ليس لديك حساب؟';

  @override
  String get emailNotConfirmedCodeSent =>
      'لم يُؤكَّد بريدك الإلكتروني بعد. أدخل الرمز الذي أرسلناه إليك.';

  @override
  String get forgotPasswordTitle => 'إعادة تعيين كلمة المرور';

  @override
  String get forgotPasswordEmailMessage =>
      'أدخل البريد الإلكتروني لحسابك وسنرسل إليك رمزًا مكوّنًا من 6 أرقام.';

  @override
  String get sendCodeButton => 'إرسال الرمز';

  @override
  String get forgotPasswordCodeMessage =>
      'إذا كان هناك حساب بهذا البريد، فقد أرسلنا رمزًا مكوّنًا من 6 أرقام إلى:';

  @override
  String get useDifferentEmail => 'استخدام بريد إلكتروني آخر';

  @override
  String get newPasswordTitle => 'اختر كلمة مرور جديدة';

  @override
  String get newPasswordLabel => 'كلمة المرور الجديدة';

  @override
  String get confirmPasswordLabel => 'تأكيد كلمة المرور';

  @override
  String get savePasswordButton => 'حفظ كلمة المرور';

  @override
  String get passwordUpdated => 'تم تحديث كلمة المرور.';

  @override
  String get signOut => 'تسجيل الخروج';

  @override
  String get deleteAccount => 'حذف الحساب';

  @override
  String get deleteAccountIntro => 'لا يمكن التراجع عن هذه الخطوة.';

  @override
  String get deleteAccountGoneTitle => 'ما سيُحذف';

  @override
  String get deleteAccountGoneAccount =>
      'حسابك: البريد الإلكتروني والاسم واسم المستخدم وتاريخ الميلاد';

  @override
  String get deleteAccountGoneBoards =>
      'اللوحات التي لا يوجد فيها عضو غيرك، مع كل ما فيها';

  @override
  String get deleteAccountGoneDrafts => 'المسودّات غير المحفوظة على هذا الجهاز';

  @override
  String get deleteAccountStaysTitle => 'ما سيبقى';

  @override
  String get deleteAccountStaysBoards =>
      'اللوحات المشتركة مع الآخرين، وتنتقل ملكية لوحاتك إلى عضو آخر فيها';

  @override
  String get deleteAccountStaysStrokes =>
      'رسوماتك وملاحظاتك على اللوحات المشتركة، من دون اسمك';

  @override
  String get deleteAccountContinue => 'متابعة';

  @override
  String get deleteAccountConfirmTitle => 'تأكيد الحذف';

  @override
  String get deleteAccountConfirmMessage =>
      'لحذف حسابك نهائيًا، اكتب اسم المستخدم الخاص بك:';

  @override
  String get deleteAccountConfirmButton => 'حذف حسابي';

  @override
  String get deleteAccountInProgress => 'جارٍ حذف حسابك';

  @override
  String get deleteAccountDone => 'تم حذف حسابك.';

  @override
  String get authErrorInvalidCredentials =>
      'البريد الإلكتروني أو كلمة المرور غير صحيحة.';

  @override
  String get authErrorEmailNotConfirmed =>
      'يُرجى تأكيد بريدك الإلكتروني أولًا.';

  @override
  String get authErrorEmailAlreadyRegistered =>
      'يوجد حساب بهذا البريد الإلكتروني بالفعل. جرّب تسجيل الدخول.';

  @override
  String get authErrorWeakPassword =>
      'كلمة المرور هذه ضعيفة. جرّب كلمة أطول تجمع بين الأحرف والأرقام.';

  @override
  String get authErrorSamePassword =>
      'يجب أن تختلف كلمة المرور الجديدة عن القديمة.';

  @override
  String get authErrorInvalidCode => 'هذا الرمز غير صحيح أو انتهت صلاحيته.';

  @override
  String get authErrorInvalidEmail => 'عنوان البريد الإلكتروني هذا غير صالح.';

  @override
  String get authErrorTooManyRequests =>
      'محاولات كثيرة جدًا. يُرجى الانتظار قليلًا ثم المحاولة مرة أخرى.';

  @override
  String get authErrorSignUpRejected =>
      'تعذّر إنشاء حسابك. يُرجى مراجعة بياناتك والمحاولة مرة أخرى.';

  @override
  String get authErrorSignUpDisabled => 'التسجيل الجديد مغلق حاليًا.';

  @override
  String get authErrorNetwork =>
      'لا يوجد اتصال. تحقّق من الإنترنت وحاول مرة أخرى.';

  @override
  String get authErrorUnknown => 'حدث خطأ ما. يُرجى المحاولة مرة أخرى.';

  @override
  String get configErrorTitle => 'تعذّر تشغيل التطبيق';

  @override
  String get configErrorMessage =>
      'لا يمكن للتطبيق الاتصال بالخادم حاليًا. يُرجى تحديث التطبيق أو المحاولة لاحقًا.';

  @override
  String get homeGreetingGuest => 'أهلاً بك';

  @override
  String get guestAvatarLabel => 'ضيف';

  @override
  String get welcomeContinueAsGuest => 'المتابعة كضيف';

  @override
  String get accountGateTitle => 'سجّل لتكمل';

  @override
  String get accountGateMessage =>
      'أنشئ حسابًا مجانيًا لتصنع اللوحات وتنضم إلى الغرف وتحفظ رسوماتك.';

  @override
  String get accountGateNotNow => 'ليس الآن';

  @override
  String get guestBoardsTitle => 'هنا ستظهر لوحاتك';

  @override
  String get guestBoardsMessage => 'سجّل لتنشئ لوحاتك وتعود إليها في أي وقت.';

  @override
  String get guestProfileTitle => 'أنت تتصفح كضيف';

  @override
  String get guestProfileMessage =>
      'أنشئ حسابًا لترسم مع أصدقائك وتحفظ أعمالك.';

  @override
  String get continueWithGoogle => 'المتابعة باستخدام Google';

  @override
  String get orDivider => 'أو';

  @override
  String get onboardingTitle => 'أكمل إعداد حسابك';

  @override
  String get onboardingSubtitle => 'بضع تفاصيل فقط وتصبح جاهزًا للرسم.';

  @override
  String get onboardingSubmit => 'متابعة';

  @override
  String get underAgeTitle => 'عذرًا، لا يمكنك الانضمام بعد';

  @override
  String underAgeMessage(int age) {
    return 'يجب أن يكون عمرك $age عامًا على الأقل لاستخدام التطبيق. لم نحتفظ بأيٍّ من بياناتك، ويسعدنا أن نراك عندما تكبر!';
  }

  @override
  String get underAgeDeleting => 'جارٍ حذف بياناتك…';

  @override
  String get underAgeDone => 'حسنًا';

  @override
  String get underAgeDeleteFailed =>
      'تعذّر إكمال حذف بياناتك. تحقّق من اتصالك وحاول مرة أخرى.';

  @override
  String get retry => 'حاول مرة أخرى';

  @override
  String get authErrorGoogleSignInFailed =>
      'تعذّر تسجيل الدخول باستخدام Google. يُرجى المحاولة مرة أخرى.';

  @override
  String get authErrorInvalidDisplayName =>
      'لا يمكن استخدام هذا الاسم الظاهر. جرّب اسمًا آخر.';

  @override
  String get authErrorInvalidBirthDate =>
      'تحقّق من تاريخ ميلادك وحاول مرة أخرى.';

  @override
  String get authErrorProfileAlreadyExists => 'حسابك مُعَدّ بالفعل.';

  @override
  String get authErrorNotSignedIn =>
      'انتهت جلستك. يُرجى تسجيل الدخول مرة أخرى.';

  @override
  String get boardActiveJustNow => 'الآن';

  @override
  String boardActiveMinutesAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'قبل $count دقيقة',
      many: 'قبل $count دقيقة',
      few: 'قبل $count دقائق',
      two: 'قبل دقيقتين',
      one: 'قبل دقيقة',
    );
    return '$_temp0';
  }

  @override
  String boardActiveHoursAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'قبل $count ساعة',
      many: 'قبل $count ساعة',
      few: 'قبل $count ساعات',
      two: 'قبل ساعتين',
      one: 'قبل ساعة',
    );
    return '$_temp0';
  }

  @override
  String boardActiveDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'قبل $count يوم',
      many: 'قبل $count يومًا',
      few: 'قبل $count أيام',
      two: 'قبل يومين',
      one: 'قبل يوم',
    );
    return '$_temp0';
  }

  @override
  String get myBoardsEmptyTitle => 'لا توجد لوحات نشطة بعد';

  @override
  String get myBoardsEmptyMessage =>
      'أنشئ لوحة جديدة أو انضم إلى أصدقائك بالكود.';

  @override
  String get myBoardsError => 'تعذّر تحميل لوحاتك.';

  @override
  String get myBoardsLoading => 'جارٍ تحميل لوحاتك';

  @override
  String get boardTypeFree => 'حرة';

  @override
  String get boardTypeFreeDescription =>
      'لوحة مفتوحة ترسمون عليها معًا كما تشاؤون.';

  @override
  String get boardTypeScrapbook => 'ذكريات';

  @override
  String get boardTypeScrapbookDescription =>
      'لوحة خاصة تجمعون فيها صوركم وملاحظاتكم ورسوماتكم.';

  @override
  String get boardTypeChallenge => 'تحدٍّ';

  @override
  String get boardTypeChallengeDescription =>
      'ارسموا فكرة واحدة قبل أن ينتهي الوقت: معاً، أو كلٌّ وحده.';

  @override
  String get createBoardSubtitle => 'اختر طريقة الرسم ثم ادعُ أصدقاءك.';

  @override
  String get boardTypeLabel => 'نوع اللوحة';

  @override
  String get boardTitleLabel => 'اسم اللوحة';

  @override
  String get boardTitleShuffle => 'اقتراح اسم آخر';

  @override
  String boardTitleIdea(String index) {
    String _temp0 = intl.Intl.selectLogic(index, {
      '0': 'قطط في الفضاء',
      '1': 'رسومات الصيف',
      '2': 'مدينة الأحلام',
      '3': 'حديقة الألوان',
      '4': 'مغامرة تحت البحر',
      '5': 'وحوش لطيفة',
      '6': 'رحلة إلى القمر',
      '7': 'خربشات الأصدقاء',
      '8': 'عالم الحلوى',
      '9': 'ديناصورات مرحة',
      '10': 'مقهى الأشباح',
      '11': 'غابة تهمس',
      '12': 'قراصنة الغيوم',
      '13': 'متحف الأشياء الغريبة',
      '14': 'قطار منتصف الليل',
      '15': 'جزيرة بلا خريطة',
      '16': 'روبوت يتعلم الرقص',
      '17': 'مطر من النجوم',
      '18': 'ثعلب ومظلة',
      '19': 'بيت فوق شجرة',
      '20': 'حفلة الفطر',
      '21': 'أسرار الدرج القديم',
      '22': 'سوق الكواكب',
      '23': 'تنين يخاف النار',
      '24': 'رسائل في زجاجة',
      '25': 'مدينة مقلوبة',
      '26': 'نادي البطاريق',
      '27': 'ليلة بلا نوم',
      '28': 'مكتبة السحرة',
      '29': 'حوت في السماء',
      '30': 'ضفادع أنيقة',
      '31': 'أبطال المطبخ',
      '32': 'بوابة إلى مكان ما',
      '33': 'شاي مع الوحش',
      '34': 'صحراء من الورق',
      '35': 'سباق السلاحف',
      '36': 'ألوان الغروب',
      '37': 'كوكب القطط الكسولة',
      '38': 'خيال بلا حدود',
      'other': 'آخر صفحة في الدفتر',
    });
    return '$_temp0';
  }

  @override
  String get errorBoardTitleEmpty => 'اكتب اسمًا للوحة.';

  @override
  String errorBoardTitleTooLong(int max) {
    return 'يجب ألا يتجاوز اسم اللوحة $max حرفًا.';
  }

  @override
  String get playersLabel => 'عدد اللاعبين';

  @override
  String playersCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count لاعب',
      many: '$count لاعبًا',
      few: '$count لاعبين',
      two: 'لاعبان',
      one: 'لاعب واحد',
    );
    return '$_temp0';
  }

  @override
  String get visibilityLabel => 'الخصوصية';

  @override
  String get visibilityPrivate => 'خاصة';

  @override
  String get visibilityPublic => 'عامة';

  @override
  String get visibilityPrivateHint => 'لا ينضم إليها إلا من لديه الكود.';

  @override
  String get visibilityPublicHint =>
      'يمكن لأي شخص الانضمام إليها عبر «انضمام عشوائي».';

  @override
  String get boardInfoVoice => 'الدردشة الصوتية متاحة في الغرف الخاصة فقط.';

  @override
  String boardInfoExpiry(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'تنتهي الغرف تلقائيًا بعد $days يوم من عدم النشاط.',
      many: 'تنتهي الغرف تلقائيًا بعد $days يومًا من عدم النشاط.',
      few: 'تنتهي الغرف تلقائيًا بعد $days أيام من عدم النشاط.',
      two: 'تنتهي الغرف تلقائيًا بعد يومين من عدم النشاط.',
      one: 'تنتهي الغرف تلقائيًا بعد يوم واحد من عدم النشاط.',
    );
    return '$_temp0';
  }

  @override
  String get createBoardSubmit => 'إنشاء اللوحة';

  @override
  String get joinCodeHeading => 'أدخل كود اللوحة';

  @override
  String get joinCodeMessage =>
      'اطلب من أصدقائك كود لوحتهم المكوّن من 8 خانات. الأكواد القديمة من 6 خانات ما زالت تعمل.';

  @override
  String get joinCodeFieldLabel => 'كود اللوحة';

  @override
  String get joinCodeHelper => 'حروف إنجليزية وأرقام';

  @override
  String get joinCodePaste => 'لصق';

  @override
  String get joinCodeSubmit => 'انضمام';

  @override
  String get quickMatchSearching => 'نبحث لك عن غرفة…';

  @override
  String get quickMatchEmptyTitle => 'لا توجد غرف عامة متاحة الآن';

  @override
  String get quickMatchEmptyMessage =>
      'أنشئ لوحة عامة ليتمكن الآخرون من الانضمام إليك.';

  @override
  String get quickMatchCreatePublic => 'إنشاء لوحة عامة';

  @override
  String get boardCodeLabel => 'الكود';

  @override
  String get copyCode => 'نسخ الكود';

  @override
  String get codeCopied => 'نُسخ الكود.';

  @override
  String get shareBoard => 'مشاركة';

  @override
  String boardShareText(String title, String code) {
    return 'انضم إليّ في لوحة «$title» على غرف الرسم! الكود: $code';
  }

  @override
  String boardSeats(int count, int max) {
    return '$count من $max';
  }

  @override
  String get membersTitle => 'الأعضاء';

  @override
  String get adminBadge => 'مشرف';

  @override
  String memberYou(String name) {
    return '$name (أنت)';
  }

  @override
  String memberAdminLabel(String name) {
    return '$name، مشرف';
  }

  @override
  String get roomMenuLabel => 'خيارات اللوحة';

  @override
  String get leaveBoard => 'مغادرة اللوحة';

  @override
  String get leaveBoardConfirmTitle => 'مغادرة هذه اللوحة؟';

  @override
  String get leaveBoardConfirmMessage =>
      'يمكنك العودة بالكود ما دامت اللوحة نشطة.';

  @override
  String get leaveBoardConfirm => 'مغادرة';

  @override
  String get cancel => 'إلغاء';

  @override
  String get manageMembers => 'إدارة الأعضاء';

  @override
  String memberActionsLabel(String name) {
    return 'خيارات $name';
  }

  @override
  String get promoteMember => 'تعيين مشرفًا';

  @override
  String promoteConfirmTitle(String name) {
    return 'تعيين $name مشرفًا؟';
  }

  @override
  String get promoteConfirmMessage => 'يستطيع المشرفون إدارة أعضاء اللوحة.';

  @override
  String get promoteConfirm => 'تعيين';

  @override
  String get removeMember => 'إزالة من اللوحة';

  @override
  String removeConfirmTitle(String name) {
    return 'إزالة $name؟';
  }

  @override
  String get removeConfirmMessage =>
      'لن يتمكن من العودة إلا إذا كان لديه الكود.';

  @override
  String get removeConfirm => 'إزالة';

  @override
  String get roomNotFound => 'هذه اللوحة غير موجودة، أو لم تعد عضوًا فيها.';

  @override
  String get roomLoadError => 'تعذّر فتح هذه اللوحة.';

  @override
  String get backToHome => 'العودة إلى الرئيسية';

  @override
  String get boardErrorProfileRequired => 'أكمل إعداد حسابك أولًا.';

  @override
  String get boardErrorInvalidTitle =>
      'لا يمكن استخدام هذا الاسم. جرّب اسمًا آخر.';

  @override
  String get boardErrorInvalidSettings =>
      'تحقّق من إعدادات اللوحة وحاول مرة أخرى.';

  @override
  String get boardErrorTypeNotAvailable => 'هذا النوع من اللوحات غير متاح بعد.';

  @override
  String boardErrorTooManyBoards(int max) {
    return 'وصلت إلى الحد الأقصى للوحات النشطة ($max). غادر إحدى لوحاتك لتنشئ لوحة جديدة.';
  }

  @override
  String get boardErrorNotFound =>
      'لم نجد لوحة بهذا الكود. تحقّق منه وحاول مرة أخرى.';

  @override
  String get boardErrorFull => 'هذه اللوحة ممتلئة.';

  @override
  String get boardErrorClosed =>
      'انتهت هذه اللوحة ولم يعد ممكنًا الانضمام إليها.';

  @override
  String boardErrorTooManyAttempts(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes دقيقة',
      few: '$minutes دقائق',
      two: 'دقيقتين',
      one: 'دقيقة واحدة',
    );
    return 'محاولات كثيرة غير ناجحة. حاول مرة أخرى بعد $_temp0.';
  }

  @override
  String get boardErrorNotAMember => 'لم تعد عضوًا في هذه اللوحة.';

  @override
  String removedFromBoard(String title) {
    return 'لم تعد عضوًا في لوحة «$title».';
  }

  @override
  String get boardErrorNotAdmin => 'هذا الإجراء متاح للمشرفين فقط.';

  @override
  String get boardErrorMemberNotFound => 'هذا العضو لم يعد في اللوحة.';

  @override
  String get boardErrorCannotRemoveSelf =>
      'لا يمكنك إزالة نفسك. استخدم «مغادرة اللوحة» بدلًا من ذلك.';

  @override
  String get myBoardsEmptyAction => 'ابدأ لوحتك الأولى';

  @override
  String get canvasLabel => 'لوحة الرسم';

  @override
  String get canvasLoading => 'جارٍ تحميل الرسم…';

  @override
  String get canvasLoadError => 'تعذّر تحميل الرسم.';

  @override
  String get toolPen => 'قلم';

  @override
  String get toolMarker => 'قلم تظليل';

  @override
  String get toolEraser => 'ممحاة';

  @override
  String get toolShapes => 'أشكال';

  @override
  String toolShapesWithShape(String shape) {
    return 'أشكال، $shape';
  }

  @override
  String get shapeFreehand => 'رسم حر';

  @override
  String get shapeLine => 'خط مستقيم';

  @override
  String get shapeArrow => 'سهم';

  @override
  String get shapeRectangle => 'مستطيل';

  @override
  String get shapeSquare => 'مربع';

  @override
  String get shapeRounded => 'مستطيل مستدير';

  @override
  String get shapeCircle => 'دائرة';

  @override
  String get shapeEllipse => 'بيضوي';

  @override
  String get shapeHexagon => 'سداسي';

  @override
  String get shapeBubble => 'فقاعة كلام';

  @override
  String get undo => 'تراجع';

  @override
  String get redo => 'إعادة';

  @override
  String get brushSize => 'حجم الفرشاة';

  @override
  String get colorBlack => 'أسود';

  @override
  String get colorWhite => 'أبيض';

  @override
  String get colorRed => 'أحمر';

  @override
  String get colorPink => 'وردي';

  @override
  String get colorOrange => 'برتقالي';

  @override
  String get colorMustard => 'خردلي';

  @override
  String get colorTeal => 'أخضر مزرق';

  @override
  String get colorLavender => 'خزامي';

  @override
  String get colorPurple => 'بنفسجي';

  @override
  String get customColor => 'لون مخصص';

  @override
  String get pickColorFromDrawing => 'التقاط لون من الرسمة';

  @override
  String get colorPickerTitle => 'اختر لونًا';

  @override
  String get colorPickerHue => 'درجة اللون';

  @override
  String get colorPickerShade => 'السطوع والتشبع';

  @override
  String get colorPickerDone => 'تم';

  @override
  String get saveDrawing => 'حفظ';

  @override
  String saveDrawingLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'حفظ، $count خط غير محفوظ',
      many: 'حفظ، $count خطًا غير محفوظ',
      few: 'حفظ، $count خطوط غير محفوظة',
      two: 'حفظ، خطّان غير محفوظين',
      one: 'حفظ، خط واحد غير محفوظ',
      zero: 'حفظ، كل شيء محفوظ',
    );
    return '$_temp0';
  }

  @override
  String get savingDrawing => 'جارٍ الحفظ…';

  @override
  String get drawingSaved => 'تم الحفظ.';

  @override
  String get saveFailedOffline =>
      'تعذّر الحفظ لعدم وجود اتصال. رسمك ما زال هنا، حاول مرة أخرى.';

  @override
  String get boardErrorStrokeLimit =>
      'امتلأت هذه اللوحة بالرسومات ولا تتّسع للمزيد.';

  @override
  String get boardErrorInvalidDrawing => 'حدث خطأ في هذا الرسم. حاول مرة أخرى.';

  @override
  String get draftBanner => 'مسودة غير محفوظة';

  @override
  String get draftBannerDismiss => 'إخفاء';

  @override
  String get leaveUnsavedTitle => 'لديك رسم غير محفوظ';

  @override
  String get leaveUnsavedMessage =>
      'احفظه في اللوحة، أو احتفظ به كمسودة على هذا الجهاز، أو تجاهله.';

  @override
  String get leaveKeepDraft => 'الاحتفاظ كمسودة';

  @override
  String get leaveDiscard => 'تجاهل';

  @override
  String get finishVote => 'التصويت لإنهاء اللوحة';

  @override
  String get finishCancelVote => 'سحب تصويتي';

  @override
  String finishVoteProgress(int votes, int members) {
    return '$votes/$members للإنهاء';
  }

  @override
  String finishVoteProgressLabel(int votes, int members) {
    return 'صوّت $votes من $members لإنهاء اللوحة';
  }

  @override
  String get finishConfirmTitle => 'إنهاء هذه اللوحة؟';

  @override
  String get finishConfirmMessage =>
      'تنتهي اللوحة عندما يصوّت أكثر من نصف أعضائها. بعد ذلك لا يمكن لأحد الرسم عليها.';

  @override
  String get finishConfirm => 'صوّت';

  @override
  String get finishSaveFirstTitle => 'احفظ رسمك أولًا';

  @override
  String get finishSaveFirstMessage =>
      'الخطوط غير المحفوظة تضيع عند انتهاء اللوحة.';

  @override
  String get finishSaveAndContinue => 'حفظ ومتابعة';

  @override
  String get finishVoteRecorded => 'تم تسجيل تصويتك.';

  @override
  String get finishVoteWithdrawn => 'تم سحب تصويتك.';

  @override
  String get boardFinishedBanner => 'انتهت هذه اللوحة';

  @override
  String get boardFinishedTitle => 'اكتملت اللوحة!';

  @override
  String get boardFinishedMessage =>
      'عمل جماعي رائع! ستجدها في «لوحاتي المكتملة» في ملفك الشخصي.';

  @override
  String get boardFinishedView => 'عرض الرسم';

  @override
  String get liveReconnecting => 'جارٍ إعادة الاتصال…';

  @override
  String memberOnlineLabel(String name) {
    return '$name، في الغرفة';
  }

  @override
  String memberOfflineLabel(String name) {
    return '$name، ليس في الغرفة';
  }

  @override
  String get finishedBoardsTitle => 'لوحاتي المكتملة';

  @override
  String get finishedBoardsEmpty =>
      'ستظهر هنا اللوحات التي تُكملها مع أصدقائك.';

  @override
  String get finishedBoardsError => 'تعذّر تحميل لوحاتك المكتملة.';

  @override
  String get finishedBoardsLoading => 'جارٍ تحميل اللوحات المكتملة';

  @override
  String get finishedBoardsMore => 'عرض المزيد';

  @override
  String finishedOn(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.yMMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'اكتملت $dateString';
  }

  @override
  String get practiceCardTitle => 'لوحة تجربة';

  @override
  String get practiceCardSubtitle => 'جرّب الرسم وحدك';

  @override
  String get practiceScreenTitle => 'لوحة تجربة';

  @override
  String get practiceGuestBanner => 'أعجبتك؟ سجّل لترسم مع أصدقائك';

  @override
  String get practiceSignUp => 'سجّل';

  @override
  String get practiceClear => 'مسح';

  @override
  String get practiceClearTitle => 'مسح اللوحة؟';

  @override
  String get practiceClearMessage => 'سيُمحى كل ما رسمته هنا.';

  @override
  String get practiceLeaveTitle => 'مغادرة لوحة التجربة؟';

  @override
  String get practiceLeaveMessage => 'سيُمسح رسمك.';

  @override
  String get practiceLeaveConfirm => 'مغادرة';

  @override
  String get closeScreen => 'إغلاق';

  @override
  String get tipsShow => 'عرض التلميحات';

  @override
  String get tipsNext => 'التالي';

  @override
  String get tipsSkip => 'تخطّي';

  @override
  String get tipsDone => 'فهمت';

  @override
  String tipsStepOf(int step, int total) {
    return 'التلميح $step من $total';
  }

  @override
  String get tipRoomCode => 'شارك الكود لدعوة أصدقائك';

  @override
  String get tipToolbar => 'اختر أداتك ولونك وارسم';

  @override
  String get tipSave => 'احفظ رسمك ليبقى في اللوحة؛ غير المحفوظ يبقى مسودة';

  @override
  String get tipMenu => 'من هنا تصوّتون لإنهاء اللوحة';

  @override
  String get voiceTitle => 'الصوت';

  @override
  String get voicePublicNote => 'الصوت متاح في الغرف الخاصة فقط';

  @override
  String get voiceJoin => 'انضم إلى الصوت';

  @override
  String get voiceJoining => 'جارٍ الانضمام إلى الصوت…';

  @override
  String get voiceLeave => 'مغادرة الصوت';

  @override
  String get voiceMicTurnOn => 'تشغيل الميكروفون';

  @override
  String get voiceMicTurnOff => 'إيقاف الميكروفون';

  @override
  String get voiceDeafen => 'كتم كل الأصوات';

  @override
  String get voiceUndeafen => 'إلغاء كتم الأصوات';

  @override
  String get voiceOpenPanel => 'إعدادات الصوت';

  @override
  String get voiceReconnecting => 'جارٍ إعادة الاتصال بالصوت…';

  @override
  String get voiceDropped => 'توقف الصوت أثناء غيابك';

  @override
  String get voiceRejoin => 'العودة إلى الصوت';

  @override
  String get voiceSpeaking => 'يتحدث';

  @override
  String get voiceMicOn => 'الميكروفون مفتوح';

  @override
  String get voiceMicOff => 'الميكروفون مغلق';

  @override
  String get voiceMutedForYou => 'مكتوم لديك';

  @override
  String get voiceLocalNote => 'الكتم وتغيير الصوت يؤثران عليك فقط';

  @override
  String get voicePermissionTitle => 'نحتاج إلى إذن الميكروفون';

  @override
  String get voicePermissionMessage =>
      'لتتحدث مع أصدقائك، اسمح للتطبيق باستخدام الميكروفون من إعدادات جهازك. ويمكنك الاستماع دون ذلك.';

  @override
  String get voiceOpenSettings => 'فتح الإعدادات';

  @override
  String get voiceNotNow => 'ليس الآن';

  @override
  String get voiceFailureNotAuthenticated =>
      'سجّل الدخول مجددًا لاستخدام الصوت.';

  @override
  String get voiceFailureNotAMember => 'لم تعد عضوًا في هذه اللوحة.';

  @override
  String get voiceFailureBoardClosed => 'أُغلقت هذه اللوحة.';

  @override
  String get voiceFailureRateLimited =>
      'محاولات كثيرة. انتظر دقيقة ثم حاول مجددًا.';

  @override
  String get voiceFailureNetwork =>
      'تعذّر الاتصال. تحقّق من الإنترنت وحاول مجددًا.';

  @override
  String get voiceFailureUnknown => 'الصوت غير متاح الآن. حاول مجددًا.';

  @override
  String voiceInCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count شخص في الصوت',
      many: '$count شخصًا في الصوت',
      few: '$count أشخاص في الصوت',
      two: 'شخصان في الصوت',
      one: 'شخص واحد في الصوت',
      zero: 'لا أحد في الصوت',
    );
    return '$_temp0';
  }

  @override
  String voiceYou(String name) {
    return '$name (أنت)';
  }

  @override
  String voiceVolumeOf(String name) {
    return 'مستوى صوت $name';
  }

  @override
  String voiceMuteMember(String name) {
    return 'كتم $name لديك';
  }

  @override
  String voiceUnmuteMember(String name) {
    return 'إلغاء كتم $name';
  }

  @override
  String memberSpeakingLabel(String name) {
    return '$name، يتحدث';
  }

  @override
  String get visibilityScrapbookNote =>
      'لوحات الذكريات خاصة دائمًا: لا ينضم إليها إلا من لديه الكود.';

  @override
  String get deleteAccountGonePosts => 'الرسومات التي نشرتها: تُسحب من المجتمع';

  @override
  String get deleteAccountGonePhotos => 'الصور التي أضفتها إلى لوحات الذكريات';

  @override
  String get scrapbookModeDraw => 'الرسم';

  @override
  String get scrapbookModeArrange => 'صور ونصوص';

  @override
  String get scrapbookHint =>
      'اسحب العنصر لتحريكه، وبإصبعين لتكبيره أو تدويره.';

  @override
  String get scrapbookLoadFailed => 'تعذّر تحميل الصور والنصوص.';

  @override
  String get addFromGallery => 'المعرض';

  @override
  String get addFromCamera => 'الكاميرا';

  @override
  String get addNote => 'نص';

  @override
  String get photoPreparing => 'جارٍ تجهيز الصورة…';

  @override
  String get photoSourceFailed => 'تعذّر فتح الصورة. حاول مرة أخرى.';

  @override
  String get photoUnreadable =>
      'لا يمكن استخدام هذا الملف كصورة. اختر صورة أخرى.';

  @override
  String get cameraRationaleTitle => 'استخدام الكاميرا';

  @override
  String get cameraRationaleMessage =>
      'يحتاج التطبيق إلى إذن الكاميرا لالتقاط صورة وإضافتها إلى لوحتك. لا تُستخدم الكاميرا إلا عندما تختار التقاط صورة.';

  @override
  String get cameraRationaleContinue => 'متابعة';

  @override
  String get cameraDenied =>
      'لم يُسمح باستخدام الكاميرا. يمكنك اختيار صورة من المعرض.';

  @override
  String get cameraBlockedTitle => 'الكاميرا غير مسموح بها';

  @override
  String get cameraBlockedMessage =>
      'لالتقاط الصور، اسمح باستخدام الكاميرا من إعدادات التطبيق.';

  @override
  String get noteTitleNew => 'نص جديد';

  @override
  String get noteTitleEdit => 'تعديل النص';

  @override
  String get noteHint => 'اكتب شيئًا…';

  @override
  String get noteSizeSmall => 'صغير';

  @override
  String get noteSizeMedium => 'متوسط';

  @override
  String get noteSizeLarge => 'كبير';

  @override
  String get notePaper => 'خلفية ورقية';

  @override
  String get noteAdd => 'إضافة';

  @override
  String get noteSave => 'حفظ';

  @override
  String get itemToFront => 'إحضار إلى الأمام';

  @override
  String get itemToBack => 'إرسال إلى الخلف';

  @override
  String get itemDelete => 'حذف العنصر';

  @override
  String get itemDeleteTitle => 'حذف هذا العنصر؟';

  @override
  String get itemDeleteMessage =>
      'سيختفي من اللوحة لدى الجميع، ولا يمكن التراجع عن ذلك.';

  @override
  String get itemDeleteConfirm => 'حذف';

  @override
  String get itemDiscard => 'تجاهل';

  @override
  String get itemSaving => 'جارٍ الإضافة…';

  @override
  String itemHeldBy(String name) {
    return '$name يحرّك هذا العنصر الآن.';
  }

  @override
  String get itemPhoto => 'صورة';

  @override
  String itemPhotoBy(String name) {
    return 'صورة أضافها $name';
  }

  @override
  String itemNote(String text) {
    return 'نص: $text';
  }

  @override
  String get leaveAddingTitle => 'ما زالت الإضافة جارية';

  @override
  String get leaveAddingMessage =>
      'إذا غادرت الآن فلن تُضاف الصور أو النصوص التي لم يكتمل رفعها.';

  @override
  String get leaveAddingConfirm => 'المغادرة';

  @override
  String get shareAsImage => 'مشاركة كصورة';

  @override
  String get shareAsImageFailed => 'تعذّر إنشاء الصورة. حاول مرة أخرى.';

  @override
  String get shareAsImageMissing =>
      'تعذّر تحميل بعض الصور. تحقق من الاتصال وحاول مرة أخرى.';

  @override
  String boardErrorItemLimit(int max) {
    return 'امتلأت هذه اللوحة: $max عنصر كحد أقصى.';
  }

  @override
  String boardErrorImageLimit(int max) {
    return 'وصلت اللوحة إلى الحد الأقصى من الصور ($max).';
  }

  @override
  String get boardErrorInvalidItem => 'تعذّر حفظ هذا العنصر.';

  @override
  String get boardErrorItemGone => 'حُذف هذا العنصر.';

  @override
  String get boardErrorNotItemAuthor =>
      'لا يمكن تعديل هذا العنصر أو حذفه إلا لمن أضافه.';

  @override
  String get boardErrorUploadRefused => 'تعذّر رفع الصورة. حاول مرة أخرى.';

  @override
  String get challengeModeLabel => 'كيف تريدون اللعب؟';

  @override
  String get challengeModeTeam => 'فريق';

  @override
  String get challengeModeTeamHint => 'ترسمون الفكرة معاً على لوحة واحدة.';

  @override
  String get challengeModeVersus => 'مواجهة';

  @override
  String get challengeModeVersusHint =>
      'يرسم كلٌّ منكم الفكرة وحده، ثم تكشفون الرسومات وتتبادلون الأوسمة.';

  @override
  String get challengeTimeLabel => 'وقت الجولة';

  @override
  String challengeMinutes(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes دقيقة',
      few: '$minutes دقائق',
    );
    return '$_temp0';
  }

  @override
  String challengeRound(int number) {
    return 'الجولة $number';
  }

  @override
  String get challengePickTitle => 'ماذا نرسم؟';

  @override
  String get moodEerie => 'غريب لطيف';

  @override
  String get moodCozy => 'غابة دافئة';

  @override
  String get moodNostalgic => 'حنين وهدوء';

  @override
  String get moodTwist => 'تحدٍّ';

  @override
  String get challengeOwnIdeaTag => 'فكرة خاصة';

  @override
  String challengeAddedBy(String name) {
    return 'أضافها $name';
  }

  @override
  String get challengeChangeIdea => 'تغيير الفكرة بالتصويت';

  @override
  String challengeVotes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count صوتاً',
      few: '$count أصوات',
      two: 'صوتان',
      one: 'صوت واحد',
      zero: 'لا أصوات بعد',
    );
    return '$_temp0';
  }

  @override
  String get challengeVote => 'صوّت';

  @override
  String get challengeVoted => 'صوتك';

  @override
  String get challengeTieNote =>
      'تفوز الفكرة الأكثر أصواتاً، وعند التعادل التي أضيفت أولاً.';

  @override
  String challengeIdeasFull(int max) {
    return 'وصلت هذه الجولة إلى $max أفكار، وهو الحد الأقصى.';
  }

  @override
  String get challengeAddIdeaTitle => 'أضف فكرة للتصويت';

  @override
  String get challengeAnyMood => 'أي مزاج';

  @override
  String get challengeDrawCard => 'اسحب بطاقة عشوائية';

  @override
  String get challengeWriteIdea => 'أو اكتب فكرتك الخاصة';

  @override
  String get challengeIdeaHint => 'مثلاً: قطة تعزف على البيانو';

  @override
  String get challengeAddIdea => 'أضف فكرتي';

  @override
  String get challengeNoIdeas => 'لا توجد فكرة بعد. أضف واحدة لنبدأ.';

  @override
  String get challengeReady => 'أنا جاهز';

  @override
  String get challengeNotReady => 'لست جاهزاً بعد';

  @override
  String challengeReadyCount(int ready, int members) {
    return 'الجاهزون: $ready من $members';
  }

  @override
  String get challengeStart => 'ابدأ الآن';

  @override
  String get challengeStartsWhenReady =>
      'تبدأ الجولة عندما يكون الجميع جاهزين.';

  @override
  String get challengeNeedsMembers =>
      'تحتاج الجولة إلى عضوين على الأقل. شارك الكود لدعوة أحد.';

  @override
  String get challengeSettings => 'إعدادات الجولة';

  @override
  String get challengeSettingsSave => 'حفظ الإعدادات';

  @override
  String get challengeSettingsNote =>
      'بعد التغيير يؤكد الجميع جاهزيتهم من جديد.';

  @override
  String challengeTimeLeftLabel(int minutes, int seconds) {
    return 'الوقت المتبقي: $minutes د و$seconds ث';
  }

  @override
  String get challengeOneMinuteLeft => 'بقيت دقيقة واحدة';

  @override
  String get challengeTenSecondsLeft => 'بقيت 10 ثوانٍ';

  @override
  String get challengeTimeOver => 'انتهى الوقت!';

  @override
  String get challengeTimeOverMessage => 'نحفظ آخر الخطوط…';

  @override
  String challengeMoreTime(int minutes) {
    return '‎+$minutes دقائق';
  }

  @override
  String challengeMoreTimeLabel(int minutes, int votes, int members) {
    return 'صوّت لإضافة $minutes دقائق. صوّت $votes من $members.';
  }

  @override
  String challengeMoreTimeAdded(int minutes) {
    return '$minutes دقائق إضافية!';
  }

  @override
  String challengeDrawingNow(int count, String names) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'جارٍ الرسم: $names…',
    );
    return '$_temp0';
  }

  @override
  String get challengeSecret => 'لا يرى رسمتك أحد قبل الكشف.';

  @override
  String get challengeRevealTeam => 'انظروا ماذا رسمتم!';

  @override
  String get challengeRevealVersus => 'حان وقت الكشف!';

  @override
  String get challengeArtError => 'تعذّر تحميل الرسومات.';

  @override
  String get challengeNoDrawings => 'لم يرسم أحد شيئاً هذه المرة.';

  @override
  String get challengeYourDrawing => 'رسمتك';

  @override
  String challengeDrawingOf(String name) {
    return 'رسمة $name';
  }

  @override
  String get challengeTeamDrawing => 'رسمة الجميع';

  @override
  String get formerMember => 'عضو سابق';

  @override
  String get badgeCreative => 'الأكثر إبداعاً';

  @override
  String get badgeColors => 'أجمل ألوان';

  @override
  String get badgeFunny => 'أضحكني';

  @override
  String get badgeClosest => 'الأقرب للفكرة';

  @override
  String get challengeBadgesHint =>
      'امنح كل وسام مرة واحدة لأي رسمة غير رسمتك، ولا يمكن استرجاعه.';

  @override
  String get challengeGiveBadge => 'امنح وساماً';

  @override
  String challengeGiveBadgeTitle(String name) {
    return 'وسام لـ $name';
  }

  @override
  String get challengeBadgeHere => 'منحته لهذه الرسمة';

  @override
  String get challengeBadgeElsewhere => 'منحته لرسمة أخرى';

  @override
  String get challengeNewRound => 'جولة جديدة';

  @override
  String challengeNewRoundOpen(int number) {
    return 'افتح الجولة $number';
  }

  @override
  String get challengeWaitAdmin => 'يمكن للمشرف فتح الجولة التالية.';

  @override
  String challengeLastRound(int max) {
    return 'كانت هذه آخر جولة: للوحة $max جولة كحد أقصى.';
  }

  @override
  String get challengeRounds => 'كل الجولات';

  @override
  String get challengeRoundsEmpty => 'لا جولات بعد. ستظهر هنا بعد كشفها.';

  @override
  String get challengeRoundsError => 'تعذّر تحميل الجولات';

  @override
  String get challengeLoadError => 'تعذّر تحميل التحدي';

  @override
  String get tipChallengeIdea =>
      'هذه هي الفكرة التي سترسمونها. تفوز الأكثر أصواتاً';

  @override
  String get tipChallengeChange => 'تريد فكرة أخرى؟ أضفها وصوّت لها';

  @override
  String get tipChallengeReady =>
      'اضغط هنا عندما تكون جاهزاً. يبدأ الوقت حين يجهز الجميع';

  @override
  String get tipChallengeMenu =>
      'هنا تجد الجولات السابقة والتصويت لإنهاء اللوحة';

  @override
  String get boardErrorRoundMoved =>
      'تغيّرت الجولة قبل لحظات. هذه حالتها الآن.';

  @override
  String get boardErrorRoundTimeOver => 'لم تصل خطوطك الأخيرة في الوقت المحدد.';

  @override
  String get boardErrorNoPrompt => 'لا أفكار متبقية هنا. جرّب مزاجاً آخر.';

  @override
  String boardErrorInvalidIdea(int max) {
    return 'لا يمكن استخدام هذه الفكرة. اكتب $max حرفاً كحد أقصى.';
  }

  @override
  String get boardErrorExtension =>
      'يمكن طلب وقت إضافي مرة واحدة في الجولة، في آخر دقيقتين منها.';

  @override
  String get boardErrorBadgeGiven => 'سبق أن منحت هذا الوسام لرسمة أخرى.';

  @override
  String get communityNewest => 'الأحدث';

  @override
  String get communityTop => 'الأكثر إعجاباً هذا الأسبوع';

  @override
  String get communityEmptyNewest => 'لا شيء هنا بعد';

  @override
  String get communityEmptyNewestMessage =>
      'أكملوا لوحة أو جولة تحدٍّ ثم انشروها ليراها الجميع.';

  @override
  String get communityEmptyTop => 'لا مفضّلات هذا الأسبوع بعد';

  @override
  String get communityEmptyTopMessage => 'تفاعل مع رسمة أعجبتك لتظهر هنا.';

  @override
  String get communityError => 'تعذّر تحميل الرسومات';

  @override
  String get communityLoading => 'جارٍ تحميل الرسومات';

  @override
  String get communityMyPosts => 'منشوراتي';

  @override
  String get communityMyPostsEmpty => 'لا منشورات لك بعد';

  @override
  String get communityMyPostsEmptyMessage =>
      'تظهر هنا اللوحات والرسومات التي شاركت فيها بعد نشرها.';

  @override
  String get communityKindBoard => 'لوحة مشتركة';

  @override
  String get communityKindTeam => 'رسمة فريق';

  @override
  String get communityKindVersus => 'رسمة مواجهة';

  @override
  String communityBy(String names) {
    return 'رسم: $names';
  }

  @override
  String get communityArtistSeparator => '، ';

  @override
  String communityOtherArtists(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count فنان آخر',
      many: '$count فنانًا آخر',
      few: '$count فنانين آخرين',
      two: 'فنانان آخران',
      one: 'فنان آخر',
    );
    return '$_temp0';
  }

  @override
  String communityPostLabel(String kind, String artists) {
    return '$kind. $artists';
  }

  @override
  String get communityPostMenu => 'خيارات أخرى';

  @override
  String communityReactionsTotal(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تفاعل',
      many: '$count تفاعلًا',
      few: '$count تفاعلات',
      two: 'تفاعلان',
      one: 'تفاعل واحد',
      zero: 'لا تفاعلات بعد',
    );
    return '$_temp0';
  }

  @override
  String get reactionLove => 'أحببتها';

  @override
  String get reactionCreative => 'مبدعة';

  @override
  String get reactionFunny => 'مضحكة';

  @override
  String get reactionCute => 'لطيفة';

  @override
  String get communityHide => 'أخفِها عني';

  @override
  String get communityHidden => 'أُخفيت، ولن تراها مجدداً.';

  @override
  String get communityReport => 'إبلاغ';

  @override
  String get communityReportTitle => 'ما المشكلة في هذا المنشور؟';

  @override
  String get communityReportNote =>
      'لن يعرف أصحاب الرسمة من أبلغ عنها، ولن ترى هذا المنشور مجدداً.';

  @override
  String get reportInappropriate => 'محتوى غير لائق';

  @override
  String get reportHateful => 'كراهية أو تنمّر';

  @override
  String get reportPersonalInfo => 'يكشف معلومات شخصية';

  @override
  String get reportSpam => 'محتوى مزعج أو إعلاني';

  @override
  String get reportOther => 'سبب آخر';

  @override
  String get communityReportSend => 'أرسل البلاغ';

  @override
  String get communityReported => 'شكراً لك، سنراجعه.';

  @override
  String get communityRules => 'قواعد المجتمع';

  @override
  String get communityRulesFailed => 'تعذّر فتح المتصفح. تجد القواعد هنا:';

  @override
  String get communityPublish => 'انشر في المجتمع';

  @override
  String get communityPublishTitle => 'النشر في المجتمع';

  @override
  String get communityPublishWhat =>
      'سيرى الجميع الرسمة، حتى من دون حساب. أما رمز اللوحة فلا يظهر.';

  @override
  String get communityTitleLabel => 'عنوان الرسمة';

  @override
  String get communityTitleNote => 'يراه كل من في المجتمع. ويمكنك تركه فارغاً.';

  @override
  String get communityTitleClear => 'مسح العنوان';

  @override
  String get communityTitleAdd => 'أضف عنواناً';

  @override
  String get communityTitleAddNote =>
      'يراه كل من في المجتمع. ولا يمكن تغييره بعد ذلك.';

  @override
  String get communityTitleSave => 'حفظ';

  @override
  String get communityPublishOthers =>
      'سيصل إشعار إلى كل من شارك فيها، ويظهر كلٌّ منهم باسم «فنان آخر» إلا إذا اختار إظهار اسمه.';

  @override
  String get communityPublishWithdrawTeam =>
      'يمكن لأيٍّ منكم سحبها في أي وقت، ولا يمكن نشرها مجدداً بعد ذلك.';

  @override
  String get communityPublishWithdrawOwn =>
      'يمكنك سحبها في أي وقت، ولا يمكن نشرها مجدداً بعد ذلك.';

  @override
  String get communityShowMyName => 'أظهر اسمي';

  @override
  String communityShownAs(String name) {
    return 'تظهر باسم «$name»';
  }

  @override
  String get communityAnotherArtist => 'فنان آخر';

  @override
  String get communityPublishConfirm => 'انشر';

  @override
  String get communityStatusPublished => 'منشورة في المجتمع';

  @override
  String get communityStatusHidden => 'مخفية حتى تُراجَع';

  @override
  String get communityStatusRemoved => 'أزالها الإشراف';

  @override
  String get communityStatusWithdrawn => 'مسحوبة من المجتمع';

  @override
  String get communityWithdraw => 'اسحبها';

  @override
  String get communityWithdrawNote => 'السحب نهائي: لا يمكن نشرها مجدداً.';

  @override
  String get communityWithdrawConfirm =>
      'السحب نهائي، ولن يستطيع أحد نشر هذه اللوحة مرة أخرى. هل تريد السحب؟';

  @override
  String get communityWithdrawn => 'سُحبت من المجتمع ولم تعد ظاهرة فيه.';

  @override
  String get communityGone => 'لم تعد هذه الرسمة في المجتمع';

  @override
  String get inboxPublished => 'نُشرت لوحتكم في المجتمع';

  @override
  String get inboxEmpty => 'لا إشعارات بعد';

  @override
  String get inboxEmptyMessage =>
      'سنخبرك هنا عندما ينشر أحد لوحة شاركت في رسمها.';

  @override
  String get inboxError => 'تعذّر تحميل الإشعارات';

  @override
  String get inboxNew => 'جديد';

  @override
  String get communityErrorNotPublishable => 'لا يمكن نشر هذا العمل.';

  @override
  String get communityErrorNotFinished => 'يمكن نشرها بعد أن تكتمل.';

  @override
  String get communityErrorEmpty => 'لا يوجد عليها أي رسم.';

  @override
  String get communityErrorAlreadyPublished => 'إنها منشورة في المجتمع.';

  @override
  String get communityErrorWithdrawn => 'سُحبت من قبل، فلا يمكن نشرها مجدداً.';

  @override
  String communityErrorPublishLimit(int max, int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours ساعة',
      many: '$hours ساعة',
      few: '$hours ساعات',
      two: 'ساعتين',
      one: 'ساعة',
    );
    return 'يمكنك نشر $max أعمال في اليوم. حاول بعد $_temp0.';
  }

  @override
  String get communityErrorBanned => 'أُوقف النشر والإبلاغ مؤقتاً في حسابك.';

  @override
  String get communityErrorNotFound => 'لم تعد هذه الرسمة في المجتمع.';

  @override
  String get communityErrorTitle =>
      'لم يعد بالإمكان إضافة عنوان إلى هذه الرسمة.';

  @override
  String get communityErrorNotCredited => 'لم تشارك في هذه الرسمة.';

  @override
  String get communityErrorOwnPost => 'هذه رسمة شاركت فيها، ويمكنك سحبها.';

  @override
  String get communityErrorAlreadyReported => 'سبق أن أبلغت عن هذه الرسمة.';

  @override
  String communityErrorReportLimit(int max, int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours ساعة',
      many: '$hours ساعة',
      few: '$hours ساعات',
      two: 'ساعتين',
      one: 'ساعة',
    );
    return 'يمكنك إرسال $max بلاغاً في اليوم. حاول بعد $_temp0.';
  }

  @override
  String memberLeftBoard(String name) {
    return '$name غادر';
  }

  @override
  String get diagnosticsTitle => 'تشخيص الاتصال';

  @override
  String get diagnosticsNote =>
      'للاختبار. يعرض أعداداً وحالات فقط: لا أسماء ولا رسائل ولا مفاتيح.';

  @override
  String get diagnosticsChannel => 'القناة المباشرة';

  @override
  String get diagnosticsJoins => 'مرات الانضمام / قنوات جديدة';

  @override
  String get diagnosticsReconnects => 'مرات عودة الاتصال وسببها';

  @override
  String get diagnosticsLastError => 'آخر خطأ';

  @override
  String get diagnosticsSent => 'المُرسل';

  @override
  String get diagnosticsReceived => 'المُستلم';

  @override
  String get diagnosticsRate => 'في الثانية: مُرسل / مُستلم (الأعلى)';

  @override
  String get diagnosticsRoomRate =>
      'رسائل هذه الغرفة في الثانية (الحد 100 لكل الغرف معاً)';

  @override
  String get diagnosticsRepairs => 'فجوات / طلبات إصلاح / إجابات';

  @override
  String get diagnosticsUnreadable => 'رسائل غير مقروءة';

  @override
  String get diagnosticsLastReceived => 'آخر استلام';

  @override
  String get diagnosticsPresent => 'في الغرفة (الحضور)';

  @override
  String get diagnosticsVoice => 'الصوت';

  @override
  String get diagnosticsVoiceDrops => 'إعادة اتصال الصوت / آخر انقطاع';

  @override
  String get diagnosticsNone => 'لا شيء';

  @override
  String diagnosticsSecondsAgo(int seconds) {
    return 'قبل $seconds ث';
  }

  @override
  String get diagnosticsCopy => 'نسخ';

  @override
  String get diagnosticsCopied => 'نُسخ التشخيص';

  @override
  String get accountEdit => 'تعديل الحساب';

  @override
  String get accountTitle => 'حسابك';

  @override
  String get accountChangePicture => 'تغيير الصورة';

  @override
  String get accountLoadFailed => 'تعذّر تحميل بيانات حسابك.';

  @override
  String get accountManagedByGoogle =>
      'بريدك الإلكتروني وكلمة مرورك تديرهما Google.';

  @override
  String get accountBirthDateNote => 'لا يمكن تغييره، ولا يظهر للآخرين أبداً.';

  @override
  String accountEmailPending(String email) {
    return 'بانتظار التأكيد: $email';
  }

  @override
  String get accountSave => 'حفظ';

  @override
  String get accountSaved => 'تم الحفظ.';

  @override
  String get displayNameTitle => 'الاسم الظاهر';

  @override
  String get displayNameMessage => 'يمكنك تغييره متى شئت.';

  @override
  String get usernameTitle => 'اسم المستخدم';

  @override
  String get usernameMessage =>
      'يمكنك تغييره مرة كل 30 يوماً. سيصبح اسمك القديم متاحاً لغيرك.';

  @override
  String usernameNextChange(String date) {
    return 'يمكنك تغييره مجدداً في $date.';
  }

  @override
  String get errorUsernameCooldown =>
      'يمكنك تغيير اسم المستخدم مرة كل 30 يوماً.';

  @override
  String get changeEmailTitle => 'تغيير البريد الإلكتروني';

  @override
  String get changeEmailMessage =>
      'سنرسل رمزاً إلى بريدك الحالي ورمزاً آخر إلى الجديد. يتغير بريدك بعد إدخال الرمزين.';

  @override
  String get changeEmailCurrent => 'البريد الحالي';

  @override
  String get changeEmailNew => 'البريد الجديد';

  @override
  String get changeEmailSend => 'إرسال الرمزين';

  @override
  String get changeEmailPending => 'البريد الجديد، لم يؤكَّد بعد:';

  @override
  String get changeEmailCodesMessage =>
      'أدخل الرمز من كل رسالة من الرسالتين بأي ترتيب. إن سبق أن أكدت أحدهما فأدخل الآخر.';

  @override
  String changeEmailCodeFor(String email) {
    return 'الرمز المرسل إلى $email';
  }

  @override
  String get changeEmailConfirmed => 'تم التأكيد';

  @override
  String get changeEmailOther => 'أدخل الآن الرمز من الرسالة الأخرى.';

  @override
  String get changeEmailDone => 'تم تغيير بريدك الإلكتروني.';

  @override
  String get changeEmailUseOther => 'استخدام بريد جديد آخر';

  @override
  String get errorEmailSame => 'هذا هو بريدك الحالي.';

  @override
  String get errorEmailInUse => 'هذا البريد مستخدم من قبل.';

  @override
  String get changePasswordTitle => 'تغيير كلمة المرور';

  @override
  String get changePasswordMessage => 'سيُسجَّل خروجك من أجهزتك الأخرى.';

  @override
  String get currentPasswordLabel => 'كلمة المرور الحالية';

  @override
  String get errorCurrentPassword => 'كلمة المرور الحالية غير صحيحة.';

  @override
  String get avatarTitle => 'صورتك';

  @override
  String get avatarDraw => 'ارسم صورتك';

  @override
  String get avatarRedraw => 'عدّل رسمتك';

  @override
  String get avatarNone => 'حرفي الأول فقط';

  @override
  String get avatarPickOne => 'أو اختر واحدة';

  @override
  String get avatarEditorTitle => 'ارسم صورتك';

  @override
  String get avatarEditorHint => 'يرى الآخرون ما بداخل الدائرة.';

  @override
  String get avatarCanvasLabel => 'لوحة رسم صورتك';

  @override
  String get avatarTooDetailed =>
      'التفاصيل كثيرة على صورة صغيرة. تراجع عن بعض الخطوط لحفظها.';

  @override
  String get avatarLeaveTitle => 'الخروج دون حفظ؟';

  @override
  String get avatarLeaveMessage => 'ستفقد تعديلاتك على الرسمة.';

  @override
  String get avatarClearMessage => 'سيُمسح كل ما في الدائرة.';

  @override
  String get avatarPresetFaceSmile => 'وجه مبتسم';

  @override
  String get avatarPresetFaceWink => 'وجه يغمز';

  @override
  String get avatarPresetFaceLaugh => 'وجه ضاحك';

  @override
  String get avatarPresetFaceCool => 'وجه بنظارة شمسية';

  @override
  String get avatarPresetFaceSleepy => 'وجه نعسان';

  @override
  String get avatarPresetFaceSurprised => 'وجه متفاجئ';

  @override
  String get avatarPresetFaceShy => 'وجه خجول';

  @override
  String get avatarPresetFaceTongue => 'وجه يخرج لسانه';

  @override
  String get avatarPresetCat => 'قطة';

  @override
  String get avatarPresetBear => 'دب';

  @override
  String get avatarPresetBunny => 'أرنب';

  @override
  String get avatarPresetFox => 'ثعلب';

  @override
  String get avatarPresetPanda => 'باندا';

  @override
  String get avatarPresetFrog => 'ضفدع';

  @override
  String get avatarPresetChick => 'كتكوت';

  @override
  String get avatarPresetPenguin => 'بطريق';

  @override
  String get avatarPresetOwl => 'بومة';

  @override
  String get avatarPresetFish => 'سمكة';

  @override
  String get avatarPresetStar => 'نجمة';

  @override
  String get avatarPresetHeart => 'قلب';

  @override
  String get avatarPresetFlower => 'زهرة';

  @override
  String get avatarPresetSun => 'شمس';

  @override
  String get avatarPresetMoon => 'قمر';

  @override
  String get avatarPresetCloud => 'سحابة';

  @override
  String get deleteBoard => 'حذف للجميع';

  @override
  String get deleteBoardAskTitle => 'طلب حذف هذه اللوحة للجميع؟';

  @override
  String deleteBoardAskMessage(int days) {
    return 'لن تُحذف إلا إذا وافق جميع أعضائها خلال $days أيام. وعندها تُحذف رسوماتها وصورها وما نُشر منها في المجتمع نهائيًا.';
  }

  @override
  String get deleteBoardAskConfirm => 'إرسال الطلب';

  @override
  String get deleteBoardAloneTitle => 'حذف هذه اللوحة؟';

  @override
  String get deleteBoardAloneMessage =>
      'أنت عضوها الوحيد، لذلك ستُحذف فورًا. وتُحذف معها رسوماتها وصورها وما نُشر منها في المجتمع نهائيًا.';

  @override
  String get deleteBoardConfirm => 'حذف';

  @override
  String get deletionAsked => 'أُرسل الطلب. تُحذف اللوحة عندما يوافق الجميع.';

  @override
  String deletionBannerTitle(String name) {
    return 'طلب $name حذف هذه اللوحة للجميع';
  }

  @override
  String get deletionBannerTitleMine => 'طلبتَ حذف هذه اللوحة للجميع';

  @override
  String get deletionBannerTitleUnknown => 'حذف هذه اللوحة للجميع؟';

  @override
  String deletionProgress(int votes, int members, int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'بقي $days يومًا',
      few: 'بقيت $days أيام',
      two: 'بقي يومان',
      one: 'آخر يوم',
    );
    return 'وافق $votes من $members · $_temp0';
  }

  @override
  String deletionAgreedLabel(String name) {
    return '$name: موافق';
  }

  @override
  String deletionWaitingLabel(String name) {
    return '$name: لم يُجب بعد';
  }

  @override
  String get deletionYes => 'نعم، احذفها';

  @override
  String get deletionNo => 'لا، أبقِها';

  @override
  String get deletionCancel => 'إلغاء الطلب';

  @override
  String get deletionBannerCollapse => 'عرض أقل';

  @override
  String get deletionBannerExpand => 'عرض الأصوات';

  @override
  String get deletionYesConfirmTitle => 'حذف هذه اللوحة للجميع؟';

  @override
  String get deletionYesConfirmMessage =>
      'عندما يوافق جميع الأعضاء، تُحذف رسوماتها وصورها وما نُشر منها في المجتمع نهائيًا.';

  @override
  String get deletionYesConfirmLast =>
      'وافق جميع الأعضاء الآخرين، لذلك ستُحذف فورًا. وتُحذف معها رسوماتها وصورها وما نُشر منها في المجتمع نهائيًا.';

  @override
  String get deletionVoteRecorded =>
      'سُجّلت موافقتك. تُحذف اللوحة عندما يوافق الجميع.';

  @override
  String get deletionCancelled => 'أُلغي الطلب، وستبقى اللوحة.';

  @override
  String get deletionBadgeVote => 'صوّت على الحذف';

  @override
  String get deletionBadgePending => 'طلب حذف معلّق';

  @override
  String get roomDeletedTitle => 'حُذفت هذه اللوحة';

  @override
  String get roomDeletedMessage => 'وافق جميع أعضائها على حذفها.';

  @override
  String boardDeletedNamed(String title) {
    return 'حُذفت لوحة «$title» للجميع.';
  }

  @override
  String get leaveBoardDeletesMessage =>
      'وافق جميع الأعضاء الآخرين على حذف هذه اللوحة. إذا غادرت الآن فستُحذف للجميع.';

  @override
  String removeMemberDeletesMessage(String name) {
    return 'وافق جميع الأعضاء الآخرين على حذف هذه اللوحة. إذا أزلت $name الآن فستُحذف للجميع.';
  }

  @override
  String get hideBoard => 'إزالة من قائمتي';

  @override
  String get boardHidden => 'أُزيلت من قائمتك فقط.';

  @override
  String finishedBoardOptions(String title) {
    return 'خيارات $title';
  }

  @override
  String get boardErrorStillLive =>
      'هذه اللوحة ما زالت نشطة. يمكنك مغادرتها بدلًا من ذلك.';

  @override
  String get boardErrorDeletionPending => 'هناك طلب سابق لحذف هذه اللوحة.';

  @override
  String boardErrorDeletionCooldown(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours ساعة',
      many: '$hours ساعة',
      few: '$hours ساعات',
      two: 'ساعتين',
      one: 'ساعة',
    );
    return 'طلبتَ ذلك قبل وقت قصير. يمكنك الطلب مجددًا بعد $_temp0.';
  }

  @override
  String get boardErrorDeletionNotPending => 'أُلغي الطلب أو انتهت مدته.';

  @override
  String get boardErrorBrushLocked =>
      'رُسم خط بفرشاة لم تفتحها بعد. تراجع عنه لحفظ الباقي.';

  @override
  String get rewardErrorLocked => 'لم تفتح هذا بعد.';

  @override
  String showcaseFull(int max) {
    return 'يعرض ملفك $max إنجازات كحد أقصى. أزل واحدًا أولًا.';
  }

  @override
  String get brushesTitle => 'الفُرش';

  @override
  String get brushPlain => 'خط عادي';

  @override
  String get brushDip => 'ريشة حبر';

  @override
  String get brushPencil => 'قلم رصاص';

  @override
  String get brushDipSoft => 'ريشة ناعمة';

  @override
  String get brushSpray => 'بخّاخ';

  @override
  String get brushStars => 'نجوم';

  @override
  String toolPenWithBrush(String brush) {
    return 'قلم، $brush';
  }

  @override
  String rewardLockedLabel(String name, String how) {
    return '$name، مقفل. $how';
  }

  @override
  String unlockAtLevel(int level) {
    return 'صِل إلى المستوى $level';
  }

  @override
  String unlockByAchievement(String title) {
    return 'إنجاز: $title';
  }

  @override
  String progressLevel(int level) {
    return 'المستوى $level';
  }

  @override
  String progressXp(int xp, int next) {
    return '$xp / $next نقطة';
  }

  @override
  String progressXpMissing(int count, int level) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نقطة',
      many: '$count نقطة',
      few: '$count نقاط',
      two: 'نقطتان',
      one: 'نقطة واحدة',
    );
    return '$_temp0 حتى المستوى $level';
  }

  @override
  String get progressHow =>
      'تحصل على النقاط من إنهاء اللوحات معاً ولعب جولات التحدي والنشر والتفاعلات التي تصلك، ولكلٍّ منها حد يومي. لا يُحسب الوقت الذي تقضيه في التطبيق أبدًا.';

  @override
  String get progressError => 'تعذّر تحميل تقدّمك';

  @override
  String get achievementsTitle => 'الإنجازات';

  @override
  String achievementsCount(int unlocked, int total) {
    return 'فُتح $unlocked من $total';
  }

  @override
  String achievementProgress(int progress, int threshold) {
    return '$progress / $threshold';
  }

  @override
  String get achievementUnlocked => 'مفتوح';

  @override
  String achievementReward(String name) {
    return 'المكافأة: $name';
  }

  @override
  String showcaseHint(int max) {
    return 'اضغط الدبوس لعرض $max إنجازات كحد أقصى في ملفك.';
  }

  @override
  String showcaseAdd(String title) {
    return 'اعرض «$title» في ملفك';
  }

  @override
  String showcaseRemove(String title) {
    return 'أزل «$title» من ملفك';
  }

  @override
  String get rewardsTitle => 'المكافآت';

  @override
  String get rewardsHint => 'تغيّر الشكل فقط، لا أكثر.';

  @override
  String get rewardFrames => 'إطارات الصورة';

  @override
  String get rewardTitles => 'الألقاب';

  @override
  String get rewardNoFrame => 'بلا إطار';

  @override
  String get rewardNoTitle => 'بلا لقب';

  @override
  String get rewardBrushesHint =>
      'لاختيار فرشاة أثناء الرسم، اضغط القلم مرة أخرى.';

  @override
  String toastLevelUp(int level) {
    return 'وصلت إلى المستوى $level!';
  }

  @override
  String toastAchievement(String title) {
    return 'إنجاز جديد: $title';
  }

  @override
  String toastAchievements(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count إنجاز جديد',
      many: '$count إنجازًا جديدًا',
      few: '$count إنجازات جديدة',
      two: 'إنجازان جديدان',
      one: 'إنجاز جديد',
    );
    return '$_temp0';
  }

  @override
  String get memberProfileError => 'تعذّر تحميل هذا الملف';

  @override
  String titleAfterName(String name, String title) {
    return '$name: $title';
  }

  @override
  String get titleCompany => 'شرارة البداية';

  @override
  String get titleMargins => 'ريشة الهوامش';

  @override
  String get titleStar => 'خطف الأضواء';

  @override
  String get titleColours => 'عاصفة ألوان';

  @override
  String get titleGallery => 'حديث المعرض';

  @override
  String get titleMemories => 'صندوق الذكريات';

  @override
  String get titleTeam => 'أسطورة المرسم';

  @override
  String get titleInk => 'سطوة الحبر';

  @override
  String get dailyIdeaTitle => 'فكرة اليوم';

  @override
  String get dailyIdeaAlone => 'ارسمها وحدك';

  @override
  String get dailyIdeaTogether => 'ارسمها مع غيرك';

  @override
  String get dailyIdeaDismiss => 'إخفاء هذه الفكرة';

  @override
  String boardIdeaLabel(String text) {
    return 'الفكرة: $text';
  }

  @override
  String get createIdeaSubtitle => 'لوحة حرة مع فكرة اليوم.';

  @override
  String get ideaErrorNotAvailable =>
      'هذه الفكرة من يوم سابق. عد إلى الرئيسية لترى فكرة أحدث.';

  @override
  String get eventTab => 'فعالية الأسبوع';

  @override
  String get eventThemeLabel => 'موضوع هذا الأسبوع';

  @override
  String eventDaysLeft(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'بقي $days يوم',
      many: 'بقي $days يومًا',
      few: 'بقيت $days أيام',
      two: 'بقي يومان',
      one: 'بقي يوم',
    );
    return '$_temp0';
  }

  @override
  String eventHoursLeft(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: 'بقيت $hours ساعة',
      many: 'بقيت $hours ساعة',
      few: 'بقيت $hours ساعات',
      two: 'بقيت ساعتان',
      one: 'بقيت ساعة',
    );
    return '$_temp0';
  }

  @override
  String get eventLastHour => 'بقي أقل من ساعة';

  @override
  String get eventHowTo => 'ارسمه على أي لوحة، ثم أضفه إلى الفعالية عند النشر.';

  @override
  String get eventEmpty => 'لا رسومات بعد';

  @override
  String get eventEmptyMessage => 'تظهر هنا الرسومات التي تُضاف إلى الفعالية.';

  @override
  String get eventNone => 'لا فعالية الآن';

  @override
  String get eventNoneMessage => 'عد لاحقًا لترى موضوعًا جديدًا.';

  @override
  String get eventError => 'تعذّر تحميل الفعالية';

  @override
  String get eventPast => 'فعاليات سابقة';

  @override
  String get eventPastEmpty => 'لا فعاليات سابقة بعد';

  @override
  String get eventPastEmptyMessage => 'تظهر الفعالية هنا بعد انتهاء أسبوعها.';

  @override
  String get eventPastError => 'تعذّر تحميل الفعاليات السابقة';

  @override
  String get eventPastMore => 'عرض الأقدم';

  @override
  String eventWeeksAgo(int weeks) {
    String _temp0 = intl.Intl.pluralLogic(
      weeks,
      locale: localeName,
      other: 'قبل $weeks أسبوع',
      many: 'قبل $weeks أسبوعًا',
      few: 'قبل $weeks أسابيع',
      two: 'قبل أسبوعين',
      one: 'الأسبوع الماضي',
    );
    return '$_temp0';
  }

  @override
  String get eventPublishSwitch => 'أضفها إلى فعالية الأسبوع';

  @override
  String get eventErrorOver =>
      'انتهت هذه الفعالية، وما زال بإمكانك النشر من دونها.';

  @override
  String get friendsTitle => 'الأصدقاء';

  @override
  String friendsWaitingLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'الأصدقاء، $count تنتظر الرد',
      many: 'الأصدقاء، $count تنتظر الرد',
      few: 'الأصدقاء، $count تنتظر الرد',
      two: 'الأصدقاء، اثنان ينتظران الرد',
      one: 'الأصدقاء، واحد ينتظر الرد',
    );
    return '$_temp0';
  }

  @override
  String get friendsError => 'تعذّر تحميل الأصدقاء';

  @override
  String get friendsEmpty => 'لا أصدقاء بعد';

  @override
  String get friendsEmptyMessage =>
      'ابحث عن شخص باسمه أو باسم المستخدم، أو أضفه من ملفه في لوحة تجمعكما.';

  @override
  String get friendSearchLabel => 'البحث عن مستخدم';

  @override
  String get friendSearchHint => 'اسم المستخدم أو الاسم';

  @override
  String get friendSearchClear => 'مسح البحث';

  @override
  String get friendSearchAdd => 'إضافة';

  @override
  String get friendSearchFriend => 'صديق';

  @override
  String get friendSearchEmpty => 'لا نتائج';

  @override
  String get friendSearchEmptyMessage =>
      'تحقق من الكتابة. بعض الأشخاص لا يظهرون إلا باسم المستخدم كاملًا.';

  @override
  String get friendSearchError => 'تعذّر البحث';

  @override
  String friendWithdrawTitle(String name) {
    return 'سحب طلبك إلى $name؟';
  }

  @override
  String get friendWithdrawMessage => 'يمكنك إرسال طلب جديد لاحقًا.';

  @override
  String get friendWithdrawConfirm => 'سحب الطلب';

  @override
  String get discoverableQuestion =>
      'هل تسمح للآخرين بالعثور عليك عند البحث عن اسمك؟';

  @override
  String get discoverableQuestionNote => 'يمكنك تغيير ذلك لاحقًا من حسابك.';

  @override
  String get answerYes => 'نعم';

  @override
  String get answerNo => 'لا';

  @override
  String get discoverableTitle => 'السماح بظهوري في البحث';

  @override
  String get discoverableNote =>
      'يستطيع الآخرون العثور عليك باسمك أو بجزء منه. وعند إيقافه لا يجدك من لا تعرفه إلا إذا كتب اسم المستخدم كاملًا، ولا يرى غيره.';

  @override
  String get friendAdd => 'إضافة صديق';

  @override
  String get friendRequestSent => 'أُرسل الطلب';

  @override
  String get friendsNow => 'أصبحتما صديقين.';

  @override
  String get friendSectionInvites => 'دعوات إلى لوحات';

  @override
  String get friendSectionReceived => 'الطلبات';

  @override
  String get friendSectionSent => 'بانتظار الرد';

  @override
  String get friendSectionBlocked => 'المحظورون';

  @override
  String get friendAccept => 'قبول';

  @override
  String get friendDecline => 'رفض';

  @override
  String get friendCancelRequest => 'إلغاء الطلب';

  @override
  String get friendRemove => 'إزالة من الأصدقاء';

  @override
  String friendRemoveTitle(String name) {
    return 'إزالة $name من أصدقائك؟';
  }

  @override
  String get friendRemoveMessage =>
      'لن يصل إشعار بذلك، ويمكنك إرسال طلب جديد لاحقًا.';

  @override
  String get friendRemoveConfirm => 'إزالة';

  @override
  String get friendBlock => 'حظر';

  @override
  String friendBlockTitle(String name) {
    return 'حظر $name؟';
  }

  @override
  String get friendBlockMessage =>
      'تنتهي صداقتكما، ولن يتمكن أي منكما من إرسال طلب أو دعوة إلى الآخر، ولن يجمعكما الانضمام العشوائي. لن يصل إشعار بذلك، وتبقى اللوحات المشتركة بينكما كما هي.';

  @override
  String get friendUnblock => 'إلغاء الحظر';

  @override
  String friendBlocked(String name) {
    return 'تم حظر $name.';
  }

  @override
  String get friendIsFriend => 'أنتما صديقان';

  @override
  String friendMenuLabel(String name) {
    return 'إجراءات $name';
  }

  @override
  String get inviteFriends => 'دعوة الأصدقاء';

  @override
  String get inviteSend => 'دعوة';

  @override
  String get inviteSent => 'تمت الدعوة';

  @override
  String get inviteInRoom => 'في اللوحة';

  @override
  String get inviteNoFriends =>
      'يظهر هنا الأصدقاء الذين تضيفهم لتدعوهم بلمسة واحدة.';

  @override
  String inviteSheetNote(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'تنتهي الدعوة بعد $days يوم أو بانتهاء اللوحة.',
      many: 'تنتهي الدعوة بعد $days يومًا أو بانتهاء اللوحة.',
      few: 'تنتهي الدعوة بعد $days أيام أو بانتهاء اللوحة.',
      two: 'تنتهي الدعوة بعد يومين أو بانتهاء اللوحة.',
      one: 'تنتهي الدعوة بعد يوم أو بانتهاء اللوحة.',
    );
    return '$_temp0';
  }

  @override
  String inviteFrom(String name) {
    return 'من $name';
  }

  @override
  String get inviteJoin => 'انضمام';

  @override
  String get friendErrorUnavailable =>
      'هذا المستخدم غير متاح. تحقق من اسم المستخدم.';

  @override
  String friendErrorLookups(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes دقيقة',
      few: '$minutes دقائق',
      two: 'دقيقتين',
      one: 'دقيقة واحدة',
    );
    return 'أسماء كثيرة غير موجودة. حاول مرة أخرى بعد $_temp0.';
  }

  @override
  String friendErrorSearches(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes دقيقة',
      few: '$minutes دقائق',
      two: 'دقيقتين',
      one: 'دقيقة واحدة',
    );
    return 'عمليات بحث كثيرة. حاول مرة أخرى بعد $_temp0.';
  }

  @override
  String friendErrorSearchesDay(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours ساعة',
      many: '$hours ساعة',
      few: '$hours ساعات',
      two: 'ساعتين',
      one: 'ساعة',
    );
    return 'عمليات بحث كثيرة اليوم. حاول بعد $_temp0.';
  }

  @override
  String friendErrorRequestLimit(int max, int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours ساعة',
      many: '$hours ساعة',
      few: '$hours ساعات',
      two: 'ساعتين',
      one: 'ساعة',
    );
    return 'يمكنك إرسال $max طلبًا في اليوم. حاول بعد $_temp0.';
  }

  @override
  String get friendErrorSelf => 'هذا اسم المستخدم الخاص بك.';

  @override
  String get friendErrorAlready => 'أنتما صديقان بالفعل.';

  @override
  String get friendErrorBlocked => 'لقد حظرت هذا المستخدم. ألغِ الحظر أولًا.';

  @override
  String friendErrorLimit(int max) {
    return 'لديك $max صديق، وهو الحد الأقصى.';
  }

  @override
  String get friendErrorLimitOther =>
      'لا يمكن لهذا المستخدم إضافة المزيد من الأصدقاء.';

  @override
  String get friendErrorRequestGone => 'لم يعد هذا الطلب موجودًا.';

  @override
  String get friendErrorNotFriends => 'يمكنك دعوة أصدقائك فقط.';

  @override
  String get inviteErrorMember => 'موجود في اللوحة بالفعل.';

  @override
  String get inviteErrorRemoved =>
      'أزاله أحد المشرفين من هذه اللوحة، ولا يمكن دعوته إلا من مشرف.';

  @override
  String get inviteErrorGone => 'انتهت هذه الدعوة.';

  @override
  String get titleWeeks => 'موعد لا يفوت';

  @override
  String get framePencil => 'شهب';

  @override
  String get frameDots => 'حديقة صغيرة';

  @override
  String get framePetals => 'زهر اللوز';

  @override
  String get frameSun => 'عيون الظل';

  @override
  String get frameZigzag => 'حلقة الجماجم';

  @override
  String get frameScallop => 'دانتيل وفيونكة';

  @override
  String get frameConfetti => 'نزهة زرقاء';

  @override
  String get frameAurora => 'هالة النجوم';

  @override
  String get frameBunting => 'القطة والموج';

  @override
  String get frameNight => 'إكليل أسود';

  @override
  String get frameRoses => 'ورد الليل';
}
