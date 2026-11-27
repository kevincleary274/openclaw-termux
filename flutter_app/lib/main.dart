import 'package:flutter/material.dart';
import 'package:workmanager/workmanager.dart';

import 'app.dart';
import 'l10n/strings.dart';
import 'services/scheduler/scheduled_jobs_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Scheduled jobs (Muse-like capability): the dispatcher must be a
  // top-level function and is registered before runApp so WorkManager can
  // find it in the background isolate. JobsProvider also initialises
  // Workmanager via its service; calling initialize twice is harmless.
  await Workmanager().initialize(museLikeCallbackDispatcher);
  // Load the saved UI locale (English default) before the first frame.
  final locale = await LocaleSettings().load();
  AppStrings.setLocale(locale);
  runApp(const OpenClawApp());
}
