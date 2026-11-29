import 'package:flutter/material.dart';
import 'package:workmanager/workmanager.dart';
import 'settings_service.dart';
import 'database_helper.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _notificationsEnabled = true;
  bool _autoUpdateEnabled = true;
  String _analysisPeriod = 'all';
  List<String> _enabledPrizes = List.from(SettingsService.allPrizeRanks);
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final notify = await SettingsService.isNotificationsEnabled();
    final autoUpd = await SettingsService.isAutoUpdateEnabled();
    final period = await SettingsService.getAnalysisPeriod();
    final prizes = await SettingsService.getEnabledPrizes();

    setState(() {
      _notificationsEnabled = notify;
      _autoUpdateEnabled = autoUpd;
      _analysisPeriod = period;
      _enabledPrizes = prizes;
    });
  }

  Future<void> _toggleAutoUpdate(bool value) async {
    setState(() => _autoUpdateEnabled = value);
    await SettingsService.setAutoUpdateEnabled(value);

    if (value) {
      await Workmanager().registerPeriodicTask(
        "nagaland-lottery-sync",
        "syncLotteryResults",
        frequency: const Duration(hours: 3),
        constraints: Constraints(networkType: NetworkType.connected),
      );
    } else {
      await Workmanager().cancelByUniqueName("nagaland-lottery-sync");
    }
  }

  Future<void> _manualRefresh() async {
    setState(() => _isRefreshing = true);
    try {
      final newCount = await DatabaseHelper.instance.syncFromSupabase(isManual: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(newCount > 0
              ? 'সফলভাবে $newCountটি নতুন রেজাল্ট আপডেট হয়েছে!'
              : 'সব রেজাল্ট ইতিমধ্যে আপ-টু-ডেট আছে।'),
          backgroundColor: Colors.teal,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('সার্ভারের সাথে সংযোগ করা যায়নি। ইন্টারনেট চেক করুন।'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Server Sync & Manual Refresh',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                const Text(
                  'সার্ভার থেকে সর্বশেষ রেজাল্ট ডাউনলোড করে অফলাইন ডাটাবেস আপডেট করুন।',
                  style: TextStyle(fontSize: 13, color: Colors.black54),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isRefreshing ? null : _manualRefresh,
                    icon: _isRefreshing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.sync),
                    label: Text(_isRefreshing ? 'আপডেট হচ্ছে...' : 'Manual Result Refresh'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Column(
            children: [
              SwitchListTile(
                title: const Text('Automatic Background Update'),
                subtitle: const Text('অ্যাপ বন্ধ থাকলেও ব্যাকগ্রাউন্ডে নতুন রেজাল্ট নামবে'),
                value: _autoUpdateEnabled,
                onChanged: _toggleAutoUpdate,
              ),
              const Divider(height: 1),
              SwitchListTile(
                title: const Text('New Result Notification'),
                subtitle: const Text('নতুন রেজাল্ট ডাটাবেসে যুক্ত হলে নোটিফিকেশন দেখাবে'),
                value: _notificationsEnabled,
                onChanged: (val) async {
                  setState(() => _notificationsEnabled = val);
                  await SettingsService.setNotificationsEnabled(val);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Analysis Period (বিশ্লেষণের সময়সীমা)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: _analysisPeriod,
                  decoration: const InputDecoration(border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('সব পুরোনো Result (All Time)')),
                    DropdownMenuItem(value: '30_days', child: Text('গত ৩০ দিনের Result')),
                    DropdownMenuItem(value: '7_days', child: Text('গত ৭ দিনের Result')),
                  ],
                  onChanged: (val) async {
                    if (val != null) {
                      setState(() => _analysisPeriod = val);
                      await SettingsService.setAnalysisPeriod(val);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Active Prizes (অ্যানালাইসিসে কোন Prize থাকবে)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: SettingsService.allPrizeRanks.map((rank) {
                    final isSelected = _enabledPrizes.contains(rank);
                    return FilterChip(
                      label: Text('$rank Prize'),
                      selected: isSelected,
                      selectedColor: Colors.teal.shade100,
                      onSelected: (selected) async {
                        setState(() {
                          if (selected) {
                            _enabledPrizes.add(rank);
                          } else if (_enabledPrizes.length > 1) {
                            _enabledPrizes.remove(rank);
                          }
                        });
                        await SettingsService.setEnabledPrizes(_enabledPrizes);
                      },
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
