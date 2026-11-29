import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'settings_service.dart';
import 'notification_service.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('lottery_analyzer.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 1,
      onCreate: _createDB,
    );
  }

  Future _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE lottery_results (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        draw_date TEXT NOT NULL,
        draw_time TEXT NOT NULL,
        draw_name TEXT,
        prize_rank TEXT NOT NULL,
        full_number TEXT NOT NULL,
        last_4_digits TEXT NOT NULL,
        UNIQUE(draw_date, draw_time, prize_rank, full_number)
      )
    ''');

    await db.execute('CREATE INDEX idx_date ON lottery_results(draw_date)');
    await db.execute('CREATE INDEX idx_last4 ON lottery_results(last_4_digits)');

    await _insertInitialSampleData(db);
  }

  Future<void> _insertInitialSampleData(Database db) async {
    final samples = [
      {'draw_date': '2026-11-28', 'draw_time': '1PM', 'draw_name': 'Dear Vision Saturday', 'prize_rank': '1st', 'full_number': '74G 48291', 'last_4_digits': '8291'},
      {'draw_date': '2026-11-28', 'draw_time': '6PM', 'draw_name': 'Dear Elite Saturday', 'prize_rank': '5th', 'full_number': '4512', 'last_4_digits': '4512'},
      {'draw_date': '2026-11-28', 'draw_time': '8PM', 'draw_name': 'Dear Lucky Saturday', 'prize_rank': '4th', 'full_number': '9212', 'last_4_digits': '9212'},
      {'draw_date': '2026-11-29', 'draw_time': '1PM', 'draw_name': 'Dear Wish Sunday', 'prize_rank': '1st', 'full_number': '95D 09625', 'last_4_digits': '9625'},
      {'draw_date': '2026-11-29', 'draw_time': '1PM', 'draw_name': 'Dear Wish Sunday', 'prize_rank': '5th', 'full_number': '4512', 'last_4_digits': '4512'},
      {'draw_date': '2026-11-29', 'draw_time': '6PM', 'draw_name': 'Dear Empire Sunday', 'prize_rank': '3rd', 'full_number': '9212', 'last_4_digits': '9212'},
      {'draw_date': '2026-11-29', 'draw_time': '8PM', 'draw_name': 'Dear Magic Sunday', 'prize_rank': '4th', 'full_number': '9212', 'last_4_digits': '9212'},
      {'draw_date': '2026-11-29', 'draw_time': '8PM', 'draw_name': 'Dear Magic Sunday', 'prize_rank': '5th', 'full_number': '8291', 'last_4_digits': '8291'},
    ];

    for (var row in samples) {
      await db.insert('lottery_results', row, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }

  Future<int> insertResult(Map<String, dynamic> row) async {
    final db = await instance.database;
    return await db.insert('lottery_results', row, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<Map<String, dynamic>> _buildSettingsFilter() async {
    final enabledPrizes = await SettingsService.getEnabledPrizes();
    final period = await SettingsService.getAnalysisPeriod();

    if (enabledPrizes.isEmpty) {
      return {'where': 'WHERE 1=0', 'args': <dynamic>[]};
    }

    final prizePlaceholders = List.filled(enabledPrizes.length, '?').join(',');
    String whereClause = 'WHERE prize_rank IN ($prizePlaceholders)';
    List<dynamic> args = [...enabledPrizes];

    if (period == '7_days' || period == '30_days') {
      final days = period == '7_days' ? 7 : 30;
      final cutoffDate = DateFormat('yyyy-MM-dd')
          .format(DateTime.now().subtract(Duration(days: days)));
      whereClause += ' AND draw_date >= ?';
      args.add(cutoffDate);
    }

    return {'where': whereClause, 'args': args};
  }

  Future<Map<String, dynamic>> getDashboardData() async {
    final db = await instance.database;
    final filter = await _buildSettingsFilter();
    final String whereClause = filter['where'];
    final List<dynamic> args = filter['args'];

    final totalRes = await db.rawQuery(
        'SELECT COUNT(*) as count FROM lottery_results $whereClause', args);
    final int totalResults = Sqflite.firstIntValue(totalRes) ?? 0;

    final mostRepeated = await db.rawQuery('''
      SELECT last_4_digits, COUNT(*) as frequency
      FROM lottery_results
      $whereClause
      GROUP BY last_4_digits
      ORDER BY frequency DESC
      LIMIT 15
    ''', args);

    final sameDayMultiple = await db.rawQuery('''
      SELECT draw_date, last_4_digits, 
             GROUP_CONCAT(prize_rank || ' (' || draw_time || ')', ', ') as details,
             COUNT(*) as hit_count
      FROM lottery_results
      $whereClause
      GROUP BY draw_date, last_4_digits
      HAVING hit_count > 1
      ORDER BY draw_date DESC, hit_count DESC
      LIMIT 10
    ''', args);

    final dateHistory = await db.rawQuery('''
      SELECT draw_date, COUNT(*) as total_numbers, COUNT(DISTINCT draw_time) as draws_count
      FROM lottery_results
      $whereClause
      GROUP BY draw_date
      ORDER BY draw_date DESC
    ''', args);

    return {
      'totalResults': totalResults,
      'mostRepeated': mostRepeated,
      'sameDayMultiple': sameDayMultiple,
      'dateHistory': dateHistory,
    };
  }

  Future<List<Map<String, dynamic>>> findCommonNumbers(String startDate, String endDate) async {
    final db = await instance.database;

    return await db.rawQuery('''
      SELECT 
        last_4_digits,
        COUNT(DISTINCT draw_date) AS days_appeared,
        COUNT(*) AS total_hits,
        GROUP_CONCAT(draw_date || ' (' || draw_time || ' - ' || prize_rank || ')', '
') AS breakdown
      FROM lottery_results
      WHERE draw_date BETWEEN ? AND ?
      GROUP BY last_4_digits
      HAVING days_appeared > 1
      ORDER BY days_appeared DESC, total_hits DESC
    ''', [startDate, endDate]);
  }

  Future<Map<String, String>> getMatchedNumbersDetails(List<String> scannedLast4List) async {
    if (scannedLast4List.isEmpty) return {};
    final db = await instance.database;

    final placeholders = List.filled(scannedLast4List.length, '?').join(',');
    final rows = await db.rawQuery('''
      SELECT 
        last_4_digits,
        COUNT(*) as hit_count,
        GROUP_CONCAT(draw_date || ' (' || draw_time || ' - ' || prize_rank || ')', ', ') as history
      FROM lottery_results
      WHERE last_4_digits IN ($placeholders)
      GROUP BY last_4_digits
    ''', scannedLast4List);

    final Map<String, String> matchMap = {};
    for (var row in rows) {
      final num = row['last_4_digits'] as String;
      final count = row['hit_count'];
      final history = row['history'] as String;
      matchMap[num] = '$count বার এসেছে → $history';
    }
    return matchMap;
  }

  Future<int> syncFromSupabase({bool isManual = false}) async {
    const String supabaseUrl = 'YOUR_SUPABASE_PROJECT_URL';
    const String supabaseAnonKey = 'YOUR_SUPABASE_ANON_PUBLIC_KEY';

    if (supabaseUrl.contains('YOUR_SUPABASE')) {
      return 0;
    }

    final db = await instance.database;
    final lastDateRes = await db.rawQuery('SELECT MAX(draw_date) as max_date FROM lottery_results');
    final String lastDate = (lastDateRes.first['max_date'] as String?) ?? '2026-01-01';

    final uri = Uri.parse(
      '$supabaseUrl/rest/v1/lottery_results?draw_date=gte.$lastDate&select=draw_date,draw_time,draw_name,prize_rank,full_number,last_4_digits',
    );

    final response = await http.get(
      uri,
      headers: {
        'apikey': supabaseAnonKey,
        'Authorization': 'Bearer $supabaseAnonKey',
      },
    );

    if (response.statusCode == 200) {
      final List<dynamic> remoteRows = jsonDecode(response.body);
      int newlyInserted = 0;

      for (var row in remoteRows) {
        final int id = await db.insert(
          'lottery_results',
          {
            'draw_date': row['draw_date'],
            'draw_time': row['draw_time'],
            'draw_name': row['draw_name'],
            'prize_rank': row['prize_rank'],
            'full_number': row['full_number'],
            'last_4_digits': row['last_4_digits'],
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        if (id > 0) newlyInserted++;
      }

      if (newlyInserted > 0 && !isManual) {
        final notifyOn = await SettingsService.isNotificationsEnabled();
        if (notifyOn) {
          await NotificationService.showNewResultNotification(newlyInserted);
        }
      }
      return newlyInserted;
    }
    return 0;
  }
}
