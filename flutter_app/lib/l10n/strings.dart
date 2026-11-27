import 'package:shared_preferences/shared_preferences.dart';

/// Persisted UI locale for the Muse-like features.
///
/// Only 'en' and 'bn' are supported. The value is stored in
/// SharedPreferences under [LocaleSettings.keyLocale] and read by
/// [AppStrings] at startup (see the handoff doc for the wiring snippet).
class LocaleSettings {
  static const String keyLocale = 'muse_like_locale';
  static const String defaultLocale = 'en';
  static const List<String> supportedLocales = ['en', 'bn'];

  Future<String> load() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString(keyLocale) ?? defaultLocale;
    return supportedLocales.contains(code) ? code : defaultLocale;
  }

  Future<void> save(String code) async {
    if (!supportedLocales.contains(code)) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(keyLocale, code);
    AppStrings.setLocale(code);
  }
}

/// Localised strings for the Muse-like features (memory, goals, jobs,
/// tasks, workspace, voice). Every user-facing string in the new screens
/// comes from here; screens must not hard-code English text.
///
/// Missing keys fall back to English, then to the key itself, so a missing
/// translation never crashes the UI.
class AppStrings {
  AppStrings._();

  static String _locale = 'en';

  static String get locale => _locale;

  static void setLocale(String code) {
    if (LocaleSettings.supportedLocales.contains(code)) {
      _locale = code;
    }
  }

  static String t(String key) {
    return _strings[_locale]?[key] ?? _en[key] ?? key;
  }

  /// All keys, for tests and for the strings inventory in the handoff doc.
  static Set<String> get allKeys => _en.keys.toSet();

  static bool hasTranslation(String key, String localeCode) {
    return _strings[localeCode]?.containsKey(key) ?? false;
  }

  static const Map<String, Map<String, String>> _strings = {
    'en': _en,
    'bn': _bn,
  };

  static const Map<String, String> _en = {
    // Common
    'add': 'Add',
    'edit': 'Edit',
    'delete': 'Delete',
    'save': 'Save',
    'cancel': 'Cancel',
    'search': 'Search',
    'searchHint': 'Search...',
    'deleteConfirmTitle': 'Delete this item?',
    'deleteConfirm':
        'This item will be deleted. This cannot be undone.',
    'yes': 'Yes',
    'no': 'No',
    'done': 'Done',
    'close': 'Close',
    'title': 'Title',
    'content': 'Content',
    'description': 'Description',
    'notes': 'Notes',
    'status': 'Status',
    'created': 'Created',
    'updated': 'Updated',
    'export': 'Export',
    'import': 'Import',
    'share': 'Share',
    'copy': 'Copy',
    'copied': 'Copied to clipboard',
    'language': 'Language',
    'english': 'English',
    'bangla': 'Bangla',
    'retry': 'Retry',
    'clear': 'Clear',
    'error': 'Error',
    'loading': 'Loading...',
    'empty': 'Nothing here yet',
    'all': 'All',

    // Memory
    'memoryTitle': 'Memory',
    'memoryEmpty': 'No memories saved yet.',
    'addMemory': 'Add memory',
    'editMemory': 'Edit memory',
    'memoryTitleHint': 'Enter a title',
    'memoryContentHint': 'Write what to remember',
    'category': 'Category',
    'categoryFact': 'Fact',
    'categoryPreference': 'Preference',
    'categoryNote': 'Note',
    'categoryOther': 'Other',
    'deleteAllMemory': 'Delete all memories',
    'deleteAllConfirm':
        'All memories will be permanently deleted. Are you sure?',
    'exportDone': 'Memories exported',
    'importDone': 'Memories imported',
    'importFailed': 'Import failed',
    'exportFailed': 'Export failed',
    'memorySaved': 'Memory saved',
    'memoryDeleted': 'Memory deleted',

    // Goals
    'goalsTitle': 'Goals',
    'goalsEmpty': 'No goals yet.',
    'addGoal': 'Add goal',
    'editGoal': 'Edit goal',
    'goalTitleHint': 'Enter the goal name',
    'goalDescHint': 'Enter a description',
    'goalStatus': 'Status',
    'statusActive': 'Active',
    'statusPaused': 'Paused',
    'statusDone': 'Done',
    'milestones': 'Milestones',
    'addMilestone': 'Add milestone',
    'milestoneHint': 'Milestone name',
    'progress': 'Progress',
    'goalSaved': 'Goal saved',
    'goalDeleted': 'Goal deleted',
    'noMilestones': 'No milestones yet',
    'tapToToggle': 'Tap a milestone to toggle it',

    // Scheduled jobs
    'jobsTitle': 'Scheduled jobs',
    'jobsEmpty': 'No scheduled jobs yet.',
    'addJob': 'Add job',
    'editJob': 'Edit job',
    'jobNameHint': 'Enter the job name',
    'jobKind': 'Job type',
    'kindNotification': 'Notification',
    'kindGatewayCommand': 'Gateway command',
    'kindWorkflowNote': 'Workflow note',
    'oneOff': 'One-off',
    'periodic': 'Repeating',
    'intervalMinutes': 'Interval (minutes)',
    'runAt': 'Run at',
    'jobEnabled': 'Enabled',
    'jobSaved': 'Job saved',
    'jobDeleted': 'Job deleted',
    'jobLimitsTitle': 'Android limits',
    'jobLimitsBody':
        'Repeating jobs run at most every 15 minutes. Doze mode and battery '
        'optimization can delay any job.',
    'nextRun': 'Next run',
    'lastRun': 'Last run',
    'never': 'Never',
    'intervalTooShort': 'Interval must be at least 15 minutes',
    'runAtPast': 'The time must be in the future',
    'notificationTitleHint': 'Notification title',
    'notificationBodyHint': 'Notification message',
    'payloadHint': 'Enter the command or note',
    'pickDateTime': 'Pick date and time',

    // Long tasks
    'tasksTitle': 'Long tasks',
    'tasksEmpty': 'No long tasks yet.',
    'addTask': 'Add task',
    'taskNameHint': 'Enter the task name',
    'steps': 'Steps',
    'addStep': 'Add step',
    'stepLabelHint': 'Step name',
    'stepKind': 'Step type',
    'kindShell': 'Shell command',
    'kindHttp': 'HTTP request',
    'kindWait': 'Wait',
    'kindNotificationStep': 'Notification',
    'kindNoteStep': 'Note',
    'commandHint': 'Enter the command',
    'urlHint': 'Enter the URL',
    'waitSecondsHint': 'Seconds',
    'messageHint': 'Enter the message',
    'start': 'Start',
    'pause': 'Pause',
    'resume': 'Resume',
    'cancelTask': 'Cancel',
    'taskPending': 'Pending',
    'taskRunning': 'Running',
    'taskPaused': 'Paused',
    'taskCompleted': 'Completed',
    'taskFailed': 'Failed',
    'taskCancelled': 'Cancelled',
    'taskLog': 'Log',
    'noSteps': 'No steps yet',
    'taskSaved': 'Task saved',
    'taskDeleted': 'Task deleted',
    'taskCompletedMsg': 'Task completed',
    'taskFailedMsg': 'Task failed',
    'stepResult': 'Result',
    'method': 'Method',

    // Workspace
    'workspaceTitle': 'Workspace',
    'workspaceEmpty': 'No documents yet.',
    'addDoc': 'Add document',
    'editDoc': 'Edit document',
    'docTitleHint': 'Document title',
    'docContentHint': 'Write markdown...',
    'templates': 'Templates',
    'templateNote': 'Note',
    'templatePlan': 'Plan',
    'templateChecklist': 'Checklist',
    'templateBlank': 'Blank',
    'docSaved': 'Document saved',
    'docDeleted': 'Document deleted',
    'exportPath': 'File saved to',

    // Voice
    'voiceTitle': 'Voice',
    'listen': 'Listen',
    'stopListening': 'Stop listening',
    'speak': 'Speak',
    'stopSpeaking': 'Stop speaking',
    'listening': 'Listening...',
    'speaking': 'Speaking...',
    'voiceIdle': 'Ready',
    'voiceError': 'Voice error',
    'transcript': 'Transcript',
    'saySomething': 'Say something, I am listening',
    'voiceLanguage': 'Voice language',
    'textToSpeak': 'Text to speak',
    'speakHint': 'Enter text to speak aloud',
    'notAvailable': 'Voice is not available on this device',
    'tapToListen': 'Tap to listen',
    'speechRate': 'Speech rate',
    'speechPitch': 'Speech pitch',
  };

  static const Map<String, String> _bn = {
    // Common
    'add': 'যোগ করুন',
    'edit': 'সম্পাদনা',
    'delete': 'মুছুন',
    'save': 'সংরক্ষণ',
    'cancel': 'বাতিল',
    'search': 'খুঁজুন',
    'searchHint': 'খুঁজুন...',
    'deleteConfirmTitle': 'এই আইটেমটি মুছে ফেলবেন?',
    'deleteConfirm':
        'এই আইটেমটি মুছে ফেলা হবে। এই কাজটি ফিরিয়ে নেওয়া যাবে না।',
    'yes': 'হ্যাঁ',
    'no': 'না',
    'done': 'সম্পন্ন',
    'close': 'বন্ধ করুন',
    'title': 'শিরোনাম',
    'content': 'বিষয়বস্তু',
    'description': 'বিবরণ',
    'notes': 'নোট',
    'status': 'অবস্থা',
    'created': 'তৈরি',
    'updated': 'আপডেট',
    'export': 'রপ্তানি',
    'import': 'আমদানি',
    'share': 'শেয়ার',
    'copy': 'কপি',
    'copied': 'ক্লিপবোর্ডে কপি করা হয়েছে',
    'language': 'ভাষা',
    'english': 'English',
    'bangla': 'বাংলা',
    'retry': 'আবার চেষ্টা করুন',
    'clear': 'পরিষ্কার করুন',
    'error': 'ত্রুটি',
    'loading': 'লোড হচ্ছে...',
    'empty': 'এখানে এখনো কিছু নেই',
    'all': 'সব',

    // Memory
    'memoryTitle': 'স্মৃতি',
    'memoryEmpty': 'এখনো কোনো স্মৃতি সংরক্ষিত হয়নি।',
    'addMemory': 'স্মৃতি যোগ করুন',
    'editMemory': 'স্মৃতি সম্পাদনা',
    'memoryTitleHint': 'শিরোনাম লিখুন',
    'memoryContentHint': 'মনে রাখার মতো তথ্য লিখুন',
    'category': 'বিভাগ',
    'categoryFact': 'তথ্য',
    'categoryPreference': 'পছন্দ',
    'categoryNote': 'নোট',
    'categoryOther': 'অন্যান্য',
    'deleteAllMemory': 'সব স্মৃতি মুছুন',
    'deleteAllConfirm':
        'সব স্মৃতি স্থায়ীভাবে মুছে ফেলা হবে। আপনি কি নিশ্চিত?',
    'exportDone': 'স্মৃতি রপ্তানি করা হয়েছে',
    'importDone': 'স্মৃতি আমদানি করা হয়েছে',
    'importFailed': 'আমদানি ব্যর্থ হয়েছে',
    'exportFailed': 'রপ্তানি ব্যর্থ হয়েছে',
    'memorySaved': 'স্মৃতি সংরক্ষিত হয়েছে',
    'memoryDeleted': 'স্মৃতি মুছে ফেলা হয়েছে',

    // Goals
    'goalsTitle': 'লক্ষ্য',
    'goalsEmpty': 'এখনো কোনো লক্ষ্য নেই।',
    'addGoal': 'লক্ষ্য যোগ করুন',
    'editGoal': 'লক্ষ্য সম্পাদনা',
    'goalTitleHint': 'লক্ষ্যের নাম লিখুন',
    'goalDescHint': 'বিবরণ লিখুন',
    'goalStatus': 'অবস্থা',
    'statusActive': 'সক্রিয়',
    'statusPaused': 'বিরত',
    'statusDone': 'সম্পন্ন',
    'milestones': 'মাইলফলক',
    'addMilestone': 'মাইলফলক যোগ করুন',
    'milestoneHint': 'মাইলফলকের নাম',
    'progress': 'অগ্রগতি',
    'goalSaved': 'লক্ষ্য সংরক্ষিত হয়েছে',
    'goalDeleted': 'লক্ষ্য মুছে ফেলা হয়েছে',
    'noMilestones': 'এখনো কোনো মাইলফলক নেই',
    'tapToToggle': 'টিক দিতে মাইলফলকে ট্যাপ করুন',

    // Scheduled jobs
    'jobsTitle': 'নির্ধারিত কাজ',
    'jobsEmpty': 'এখনো কোনো নির্ধারিত কাজ নেই।',
    'addJob': 'কাজ যোগ করুন',
    'editJob': 'কাজ সম্পাদনা',
    'jobNameHint': 'কাজের নাম লিখুন',
    'jobKind': 'কাজের ধরন',
    'kindNotification': 'বিজ্ঞপ্তি',
    'kindGatewayCommand': 'গেটওয়ে কমান্ড',
    'kindWorkflowNote': 'ওয়ার্কফ্লো নোট',
    'oneOff': 'একবার',
    'periodic': 'পুনরাবৃত্তি',
    'intervalMinutes': 'ব্যবধান (মিনিট)',
    'runAt': 'চালানোর সময়',
    'jobEnabled': 'সক্রিয়',
    'jobSaved': 'কাজ সংরক্ষিত হয়েছে',
    'jobDeleted': 'কাজ মুছে ফেলা হয়েছে',
    'jobLimitsTitle': 'অ্যান্ড্রয়েড সীমাবদ্ধতা',
    'jobLimitsBody':
        'পুনরাবৃত্তি কাজ কমপক্ষে ১৫ মিনিট পরপর চলে। ডোজ মোড বা ব্যাটারি '
        'অপ্টিমাইজেশন কাজ দেরি করাতে পারে।',
    'nextRun': 'পরবর্তী রান',
    'lastRun': 'শেষ রান',
    'never': 'কখনো নয়',
    'intervalTooShort': 'ব্যবধান কমপক্ষে ১৫ মিনিট হতে হবে',
    'runAtPast': 'সময় ভবিষ্যতের হতে হবে',
    'notificationTitleHint': 'বিজ্ঞপ্তির শিরোনাম',
    'notificationBodyHint': 'বিজ্ঞপ্তির বার্তা',
    'payloadHint': 'কমান্ড বা নোট লিখুন',
    'pickDateTime': 'তারিখ ও সময় বেছে নিন',

    // Long tasks
    'tasksTitle': 'দীর্ঘ কাজ',
    'tasksEmpty': 'এখনো কোনো দীর্ঘ কাজ নেই।',
    'addTask': 'কাজ যোগ করুন',
    'taskNameHint': 'কাজের নাম লিখুন',
    'steps': 'ধাপ',
    'addStep': 'ধাপ যোগ করুন',
    'stepLabelHint': 'ধাপের নাম',
    'stepKind': 'ধাপের ধরন',
    'kindShell': 'শেল কমান্ড',
    'kindHttp': 'HTTP অনুরোধ',
    'kindWait': 'অপেক্ষা',
    'kindNotificationStep': 'বিজ্ঞপ্তি',
    'kindNoteStep': 'নোট',
    'commandHint': 'কমান্ড লিখুন',
    'urlHint': 'URL লিখুন',
    'waitSecondsHint': 'সেকেন্ড',
    'messageHint': 'বার্তা লিখুন',
    'start': 'শুরু',
    'pause': 'বিরতি',
    'resume': 'আবার শুরু',
    'cancelTask': 'বাতিল',
    'taskPending': 'অপেক্ষমাণ',
    'taskRunning': 'চলছে',
    'taskPaused': 'বিরতিতে',
    'taskCompleted': 'সম্পন্ন',
    'taskFailed': 'ব্যর্থ',
    'taskCancelled': 'বাতিল',
    'taskLog': 'লগ',
    'noSteps': 'এখনো কোনো ধাপ নেই',
    'taskSaved': 'কাজ সংরক্ষিত হয়েছে',
    'taskDeleted': 'কাজ মুছে ফেলা হয়েছে',
    'taskCompletedMsg': 'কাজ সম্পন্ন হয়েছে',
    'taskFailedMsg': 'কাজ ব্যর্থ হয়েছে',
    'stepResult': 'ফলাফল',
    'method': 'পদ্ধতি',

    // Workspace
    'workspaceTitle': 'ওয়ার্কস্পেস',
    'workspaceEmpty': 'এখনো কোনো নথি নেই।',
    'addDoc': 'নথি যোগ করুন',
    'editDoc': 'নথি সম্পাদনা',
    'docTitleHint': 'নথির শিরোনাম',
    'docContentHint': 'মার্কডাউন লিখুন...',
    'templates': 'টেমপ্লেট',
    'templateNote': 'নোট',
    'templatePlan': 'পরিকল্পনা',
    'templateChecklist': 'চেকলিস্ট',
    'templateBlank': 'ফাঁকা',
    'docSaved': 'নথি সংরক্ষিত হয়েছে',
    'docDeleted': 'নথি মুছে ফেলা হয়েছে',
    'exportPath': 'ফাইল সংরক্ষিত হয়েছে',

    // Voice
    'voiceTitle': 'ভয়েস',
    'listen': 'শুনুন',
    'stopListening': 'শোনা বন্ধ করুন',
    'speak': 'বলুন',
    'stopSpeaking': 'বলা বন্ধ করুন',
    'listening': 'শুনছি...',
    'speaking': 'বলছি...',
    'voiceIdle': 'প্রস্তুত',
    'voiceError': 'ভয়েস ত্রুটি',
    'transcript': 'প্রতিলিপি',
    'saySomething': 'কিছু বলুন, আমি শুনছি',
    'voiceLanguage': 'ভয়েস ভাষা',
    'textToSpeak': 'বলার লেখা',
    'speakHint': 'বলার মতো লেখা লিখুন',
    'notAvailable': 'এই ডিভাইসে ভয়েস পাওয়া যাচ্ছে না',
    'tapToListen': 'শুনতে ট্যাপ করুন',
    'speechRate': 'কথা বলার গতি',
    'speechPitch': 'স্বরের উচ্চতা',
  };
}
