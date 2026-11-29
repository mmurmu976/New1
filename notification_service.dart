import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationService {
  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  static Future<void> init() async {
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const InitializationSettings initSettings =
        InitializationSettings(android: androidSettings);

    await _notifications.initialize(initSettings);

    await _notifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  static Future<void> showNewResultNotification(int newRowsCount) async {
    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'nagaland_lottery_results',
      'Lottery Result Updates',
      channelDescription: 'Notifies when new Nagaland Lottery results are saved',
      importance: Importance.high,
      priority: Priority.high,
    );

    const NotificationDetails details =
        NotificationDetails(android: androidDetails);

    await _notifications.show(
      1001,
      'নতুন Nagaland Lottery রেজাল্ট আপডেট হয়েছে!',
      'ডাটাবেসে নতুন $newRowsCountটি নম্বর যুক্ত হয়েছে। এখনই অ্যানালাইসিস দেখুন।',
      details,
    );
  }
}
