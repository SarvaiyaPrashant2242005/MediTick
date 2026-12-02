class AppConstants {
  AppConstants._();

  static const String appName = 'MediTick';
  static const int currentSchemaVersion = 1;

  // Sync engine configuration
  static const int maxSyncRetries = 5;
  static const Duration baseRetryDelay = Duration(seconds: 5);
  static const Duration maxRetryDelay = Duration(minutes: 15);
  static const int firestoreBatchLimit = 400;
  static const Duration remoteReachabilityTimeout = Duration(seconds: 10);

  // Local notification scheduling
  static const int scheduleHorizonDays = 7;
  static const int maxScheduledPerMedicine = 28;
  static const String reminderChannelId = 'meditick_reminders_default';
  static const String reminderChannelSilentId = 'meditick_reminders_silent';
  static const String reminderChannelNoVibrateId =
      'meditick_reminders_no_vibrate';
  static const String reminderChannelQuietId = 'meditick_reminders_quiet';
  static const String fcmChannelId = 'meditick_fcm_updates';

  // Notification action IDs
  static const String actionMarkTaken = 'ACTION_MARK_TAKEN';
  static const String actionSkipDose = 'ACTION_SKIP_DOSE';
  static const String actionSnooze = 'ACTION_SNOOZE';
}
