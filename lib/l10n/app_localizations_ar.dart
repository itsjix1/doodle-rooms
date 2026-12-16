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
  String get notificationsUnreadLabel => 'الإشعارات، لديك إشعارات جديدة';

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
  String get viewAll => 'عرض الكل';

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
  String boardEditedAgo(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'عُدِّلت قبل $minutes دقيقة',
      many: 'عُدِّلت قبل $minutes دقيقة',
      few: 'عُدِّلت قبل $minutes دقائق',
      two: 'عُدِّلت قبل دقيقتين',
      one: 'عُدِّلت قبل دقيقة',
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
  String get navProfile => 'الملف الشخصي';

  @override
  String get createScreenTitle => 'لوحة جديدة';

  @override
  String get joinScreenTitle => 'الانضمام إلى غرفة';

  @override
  String get communityScreenTitle => 'المجتمع';

  @override
  String get profileScreenTitle => 'الملف الشخصي';

  @override
  String get comingSoon => 'هذه الميزة قيد التطوير.';

  @override
  String get backLabel => 'رجوع';

  @override
  String get languageTitle => 'اللغة';

  @override
  String get languageArabic => 'العربية';

  @override
  String get languageEnglish => 'English';
}
