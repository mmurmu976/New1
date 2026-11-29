import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:workmanager/workmanager.dart';
import 'database_helper.dart';
import 'photo_scanner_screen.dart';
import 'notification_service.dart';
import 'settings_screen.dart';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    await DatabaseHelper.instance.syncFromSupabase();
    return Future.value(true);
  });
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService.init();
  await Workmanager().initialize(callbackDispatcher, isInDebugMode: false);
  await Workmanager().registerPeriodicTask(
    "nagaland-lottery-sync",
    "syncLotteryResults",
    frequency: const Duration(hours: 3),
    constraints: Constraints(networkType: NetworkType.connected),
  );
  runApp(const LotteryAnalyzerApp());
}

class LotteryAnalyzerApp extends StatelessWidget {
  const LotteryAnalyzerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lottery Analyzer – Nagaland',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: const MainHomeScreen(),
    );
  }
}

class MainHomeScreen extends StatefulWidget {
  const MainHomeScreen({super.key});

  @override
  State<MainHomeScreen> createState() => _MainHomeScreenState();
}

class _MainHomeScreenState extends State<MainHomeScreen> {
  int _selectedIndex = 0;

  final List<Widget> _pages = [
    const DashboardScreen(),
    const CommonNumberScreen(),
    const PhotoScannerScreen(),
    const SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lottery Analyzer – Nagaland', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      ),
      body: _pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) => setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard), label: 'Dashboard'),
          NavigationDestination(icon: Icon(Icons.compare_arrows), label: 'Common'),
          NavigationDestination(icon: Icon(Icons.document_scanner), label: 'Scanner'),
          NavigationDestination(icon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
    );
  }
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, dynamic>? _stats;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    setState(() => _isLoading = true);
    await DatabaseHelper.instance.syncFromSupabase();
    final data = await DatabaseHelper.instance.getDashboardData();
    if (!mounted) return;
    setState(() {
      _stats = data;
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final totalResults = _stats?['totalResults'] ?? 0;
    final mostRepeated = List<Map<String, dynamic>>.from(_stats?['mostRepeated'] ?? []);
    final sameDayMultiple = List<Map<String, dynamic>>.from(_stats?['sameDayMultiple'] ?? []);
    final dateHistory = List<Map<String, dynamic>>.from(_stats?['dateHistory'] ?? []);

    return RefreshIndicator(
      onRefresh: _loadStats,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: Colors.teal.shade700,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Total Stored Numbers', style: TextStyle(color: Colors.white70, fontSize: 14)),
                      SizedBox(height: 4),
                      Text('Offline Database Active', style: TextStyle(color: Colors.white, fontSize: 12)),
                    ],
                  ),
                  Text(
                    '$totalResults',
                    style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          const Text('Same Number – Multiple Prize (একই দিনে)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (sameDayMultiple.isEmpty)
            const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('কোনো ডাটা পাওয়া যায়নি')))
          else
            ...sameDayMultiple.map((item) => Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Colors.orange.shade100,
                      child: Text(item['last_4_digits'], style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.deepOrange)),
                    ),
                    title: Text('নম্বর: ${item['last_4_digits']} (${item['hit_count']} বার)'),
                    subtitle: Text('${item['draw_date']} → ${item['details']}'),
                  ),
                )),
          const SizedBox(height: 20),
          const Text('Most Repeated Last 4 Digits (সবচেয়ে বেশি এসেছে)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: mostRepeated.map((item) {
              return Chip(
                avatar: CircleAvatar(
                  backgroundColor: Colors.teal,
                  child: Text('${item['frequency']}', style: const TextStyle(color: Colors.white, fontSize: 11)),
                ),
                label: Text(item['last_4_digits'], style: const TextStyle(fontWeight: FontWeight.bold)),
              );
            }).toList(),
          ),
          const SizedBox(height: 20),
          const Text('Date-wise History (তারিখ অনুযায়ী সংরক্ষিত)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ...dateHistory.map((day) => Card(
                child: ListTile(
                  leading: const Icon(Icons.calendar_today, color: Colors.teal),
                  title: Text('তারিখ: ${day['draw_date']}'),
                  subtitle: Text('মোট ড্র: ${day['draws_count']}টি | সংরক্ষিত নম্বর: ${day['total_numbers']}টি'),
                ),
              )),
        ],
      ),
    );
  }
}

class CommonNumberScreen extends StatefulWidget {
  const CommonNumberScreen({super.key});

  @override
  State<CommonNumberScreen> createState() => _CommonNumberScreenState();
}

class _CommonNumberScreenState extends State<CommonNumberScreen> {
  DateTime _startDate = DateTime(2026, 11, 25);
  DateTime _endDate = DateTime(2026, 11, 30);
  List<Map<String, dynamic>> _commonResults = [];
  bool _isSearching = false;

  @override
  void initState() {
    super.initState();
    _searchCommonNumbers();
  }

  Future<void> _pickDate(bool isStart) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isStart ? _startDate : _endDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    if (picked != null) {
      setState(() {
        if (isStart) {
          _startDate = picked;
        } else {
          _endDate = picked;
        }
      });
      _searchCommonNumbers();
    }
  }

  Future<void> _searchCommonNumbers() async {
    setState(() => _isSearching = true);
    final startStr = DateFormat('yyyy-MM-dd').format(_startDate);
    final endStr = DateFormat('yyyy-MM-dd').format(_endDate);

    final results = await DatabaseHelper.instance.findCommonNumbers(startStr, endStr);
    if (!mounted) return;
    setState(() {
      _commonResults = results;
      _isSearching = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final startFormatted = DateFormat('yyyy-MM-dd').format(_startDate);
    final endFormatted = DateFormat('yyyy-MM-dd').format(_endDate);

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  const Text('তারিখ নির্বাচন করুন (Custom Date Comparison)', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _pickDate(true),
                          icon: const Icon(Icons.date_range, size: 18),
                          label: Text('শুরু: $startFormatted', style: const TextStyle(fontSize: 12)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _pickDate(false),
                          icon: const Icon(Icons.date_range, size: 18),
                          label: Text('শেষ: $endFormatted', style: const TextStyle(fontSize: 12)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'পাওয়া Common Number: ${_commonResults.length}টি',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _isSearching
                ? const Center(child: CircularProgressIndicator())
                : _commonResults.isEmpty
                    ? const Center(child: Text('নির্বাচিত তারিখের মধ্যে কোনো Common Number পাওয়া যায়নি।'))
                    : ListView.builder(
                        itemCount: _commonResults.length,
                        itemBuilder: (context, index) {
                          final item = _commonResults[index];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'নম্বর: ${item['last_4_digits']}',
                                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.teal),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: Colors.teal.shade50,
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: Text(
                                          '${item['days_appeared']} দিনে মোট ${item['total_hits']} বার',
                                          style: TextStyle(color: Colors.teal.shade900, fontWeight: FontWeight.bold, fontSize: 12),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const Divider(),
                                  Text(
                                    item['breakdown'],
                                    style: const TextStyle(fontSize: 13, height: 1.4),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
