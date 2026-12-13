import 'dart:async';

import 'package:flutter/material.dart';
import '../api.dart';
import '../event.dart';
import '../live_view.dart';

const _ink = Color(0xFF17232D);
const _muted = Color(0xFF7D8A91);
const _canvas = Color(0xFFF4F7F6);
const _teal = Color(0xFF087E78);
const _line = Color(0xFFE5ECE9);

class DashboardShell extends StatefulWidget {
  const DashboardShell({super.key});

  @override
  State<DashboardShell> createState() => _DashboardShellState();
}

class _DashboardShellState extends State<DashboardShell> {
  int _selected = 0;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;

    final pages = [
      const OverviewPage(),
      const AlertsPage(),
      const CamerasPage(),
      const AnalyticsPage(),
      const SettingsPage(),
    ];

    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            if (wide)
              NavigationRail(
                selectedIndex: _selected,
                onDestinationSelected: (value) {
                  setState(() => _selected = value);
                },
                labelType: NavigationRailLabelType.all,
                backgroundColor: Colors.white,
                leading: const Padding(
                  padding: EdgeInsets.fromLTRB(0, 20, 0, 28),
                  child: _BrandMark(compact: true),
                ),
                destinations: const [
                  NavigationRailDestination(
                    icon: Icon(Icons.grid_view_rounded),
                    label: Text('Home'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.notifications_none_rounded),
                    label: Text('Alerts'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.videocam_outlined),
                    label: Text('Cameras'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.bar_chart_rounded),
                    label: Text('Analytics'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.tune_rounded),
                    label: Text('Settings'),
                  ),
                ],
              ),
            Expanded(child: pages[_selected]),
          ],
        ),
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _selected,
              onDestinationSelected: (value) {
                setState(() => _selected = value);
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.grid_view_rounded),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.notifications_none_rounded),
                  label: 'Alerts',
                ),
                NavigationDestination(
                  icon: Icon(Icons.videocam_outlined),
                  label: 'Cameras',
                ),
                NavigationDestination(
                  icon: Icon(Icons.bar_chart_rounded),
                  label: 'Analytics',
                ),
                NavigationDestination(
                  icon: Icon(Icons.tune_rounded),
                  label: 'Settings',
                ),
              ],
            ),
    );
  }
}

// OVERVIEW PAGE

class OverviewPage extends StatefulWidget {
  const OverviewPage({super.key});

  @override
  State<OverviewPage> createState() => _OverviewPageState();
}

class _OverviewPageState extends State<OverviewPage> {
  late Future<List<VgEvent>> _eventsFuture;
  late Future<Map<String, dynamic>> _statsFuture;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _refresh();
    _refreshTimer = Timer.periodic(const Duration(seconds: 5), (_) => _reload());
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  void _refresh() {
    _eventsFuture = Api.events(limit: 50);
    _statsFuture = Api.stats();
  }

  Future<void> _reload() async {
    if (!mounted) return;
    setState(_refresh);
    try {
      await Future.wait([_eventsFuture, _statsFuture]);
    } catch (_) {
      // The page displays the error in its FutureBuilder.
    }
  }

  @override
  Widget build(BuildContext context) {
    return _PageScaffold(
      title: 'Good evening',
      subtitle: 'Here is what is happening with VisionGuard.',
      trailing: IconButton(
        onPressed: _reload,
        icon: const Icon(Icons.refresh_rounded, color: _teal),
        tooltip: 'Refresh dashboard',
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 900;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 26),
              const _SystemBanner(),
              const SizedBox(height: 18),
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Expanded(flex: 6, child: _LiveCameraCard()),
                    const SizedBox(width: 18),
                    Expanded(
                      flex: 4,
                      child: _QuickStats(statsFuture: _statsFuture),
                    ),
                  ],
                )
              else ...[
                _QuickStats(statsFuture: _statsFuture),
                const SizedBox(height: 18),
                const _LiveCameraCard(),
              ],
              const SizedBox(height: 28),
              const _SectionHeading(title: 'Recent activity'),
              const SizedBox(height: 10),
              _EventList(
                eventsFuture: _eventsFuture,
                limit: 3,
                onRefresh: _reload,
              ),
              const SizedBox(height: 24),
            ],
          );
        },
      ),
    );
  }
}

// ALERTS PAGE

class AlertsPage extends StatefulWidget {
  const AlertsPage({super.key});

  @override
  State<AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends State<AlertsPage> {
  late Future<List<VgEvent>> _eventsFuture;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _loadEvents();
    _refreshTimer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  void _loadEvents() {
    _eventsFuture = Api.events(limit: 100);
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(_loadEvents);
    try {
      await _eventsFuture;
    } catch (_) {
      // Error is displayed by FutureBuilder.
    }
  }

  @override
  Widget build(BuildContext context) {
    return _PageScaffold(
      title: 'Alerts',
      subtitle: 'Review activity detected by VisionGuard.',
      trailing: IconButton(
        onPressed: _refresh,
        icon: const Icon(Icons.refresh_rounded, color: _teal),
        tooltip: 'Refresh alerts',
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _SystemBanner(),
            const SizedBox(height: 18),
            _EventList(
              eventsFuture: _eventsFuture,
              onRefresh: _refresh,
            ),
          ],
        ),
      ),
    );
  }
}

// CAMERAS PAGE

class CamerasPage extends StatefulWidget {
  const CamerasPage({super.key});

  @override
  State<CamerasPage> createState() => _CamerasPageState();
}

class _CamerasPageState extends State<CamerasPage> {
  Timer? _timer;
  List<Map<String, dynamic>> _cameras = const [
    {'camera_id': 'cam1', 'online': false},
  ];

  @override
  void initState() {
    super.initState();
    _check();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _check());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    try {
      final cameras = await Api.cameras();
      if (!mounted) return;
      setState(() {
        _cameras = cameras.isEmpty
            ? const [{'camera_id': 'cam1', 'online': false}]
            : cameras;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cameras = const [{'camera_id': 'cam1', 'online': false}];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _PageScaffold(
      title: 'Cameras',
      subtitle: 'Check camera availability and live views.',
      trailing: const _ProfileButton(),
      child: Padding(
        padding: const EdgeInsets.only(top: 26),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 900;
            final tileWidth = wide
                ? (constraints.maxWidth - 18) / 2
                : constraints.maxWidth;
            return Wrap(
              spacing: 18,
              runSpacing: 18,
              children: [
                for (final camera in _cameras)
                  SizedBox(
                    width: tileWidth,
                    child: LiveFeedView(
                      cameraId: camera['camera_id'].toString(),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ANALYTICS PAGE

class AnalyticsPage extends StatefulWidget {
  const AnalyticsPage({super.key});

  @override
  State<AnalyticsPage> createState() => _AnalyticsPageState();
}

class _AnalyticsPageState extends State<AnalyticsPage> {
  late Future<List<VgEvent>> _eventsFuture;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _load() => _eventsFuture = Api.events(limit: 100);

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(_load);
    try {
      await _eventsFuture;
    } catch (_) {
      // The FutureBuilder shows the connection error.
    }
  }

  @override
  Widget build(BuildContext context) {
    return _PageScaffold(
      title: 'Analytics',
      subtitle: 'Summary of the latest 100 saved events.',
      trailing: IconButton(
        onPressed: _refresh,
        icon: const Icon(Icons.refresh_rounded, color: _teal),
        tooltip: 'Refresh analytics',
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 26),
        child: FutureBuilder<List<VgEvent>>(
          future: _eventsFuture,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const _AnalyticsNotice(
                text: 'Analytics unavailable. Check that the VisionGuard server is running.',
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final events = snapshot.data!;
            final byType = <String, int>{};
            final byCamera = <String, int>{};
            for (final event in events) {
              byType[event.type] = (byType[event.type] ?? 0) + 1;
              byCamera[event.cameraId] = (byCamera[event.cameraId] ?? 0) + 1;
            }
            final sortedTypes = byType.entries.toList()
              ..sort((a, b) => b.value.compareTo(a.value));
            final sortedCameras = byCamera.entries.toList()
              ..sort((a, b) => b.value.compareTo(a.value));

            if (events.isEmpty) {
              return const _AnalyticsNotice(
                text: 'No events have been saved yet. Run a video through VisionGuard to populate analytics.',
              );
            }

            return ListView(
              children: [
                Row(
                  children: [
                    Expanded(child: _AnalyticsMetric(label: 'Events shown', value: '${events.length}')),
                    const SizedBox(width: 12),
                    Expanded(child: _AnalyticsMetric(label: 'Cameras seen', value: '${byCamera.length}')),
                  ],
                ),
                const SizedBox(height: 22),
                const _SectionHeading(title: 'Events by type'),
                const SizedBox(height: 10),
                for (final item in sortedTypes)
                  _AnalyticsBar(
                    label: kTypes[item.key] ?? item.key,
                    value: item.value,
                    maximum: sortedTypes.first.value,
                    color: item.key == 'crowd' ? _teal : const Color(0xFF39799B),
                  ),
                const SizedBox(height: 20),
                const _SectionHeading(title: 'Events by camera'),
                const SizedBox(height: 10),
                for (final item in sortedCameras)
                  _AnalyticsBar(
                    label: item.key,
                    value: item.value,
                    maximum: sortedCameras.first.value,
                    color: const Color(0xFFC77828),
                  ),
                const SizedBox(height: 14),
                const Text(
                  'These are event counts, not people counts or physical crowd density. The crowd detector currently reports a visual box-area estimate.',
                  style: TextStyle(color: _muted, fontSize: 11, height: 1.4),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AnalyticsMetric extends StatelessWidget {
  const _AnalyticsMetric({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: _line),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: const TextStyle(color: _ink, fontSize: 24, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(color: _muted, fontSize: 11)),
        ]),
      );
}

class _AnalyticsBar extends StatelessWidget {
  const _AnalyticsBar({required this.label, required this.value, required this.maximum, required this.color});
  final String label;
  final int value;
  final int maximum;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(label, style: const TextStyle(color: _ink, fontSize: 12))),
            Text('$value', style: const TextStyle(color: _muted, fontSize: 12, fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: maximum == 0 ? 0 : value / maximum,
            minHeight: 7,
            borderRadius: BorderRadius.circular(8),
            color: color,
            backgroundColor: const Color(0xFFEAF0EE),
          ),
        ]),
      );
}

class _AnalyticsNotice extends StatelessWidget {
  const _AnalyticsNotice({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(text, textAlign: TextAlign.center, style: const TextStyle(color: _muted)),
        ),
      );
}

// SETTINGS PAGE

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  Future<void> _editServer() async {
    final ctrl = TextEditingController(text: Api.baseUrl);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Server address'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(hintText: 'http://192.168.1.10:5000'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == true) {
      await Api.save(ctrl.text.trim());
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved. Tap refresh on the dashboard.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return _PageScaffold(
      title: 'Settings',
      subtitle: 'Manage your VisionGuard setup.',
      trailing: const _ProfileButton(),
      child: Padding(
        padding: const EdgeInsets.only(top: 26),
        child: Column(
          children: [
            _SettingTile(
              icon: Icons.dns_outlined,
              title: 'Server address',
              detail: Api.baseUrl,
              onTap: _editServer,
            ),
            const _SettingTile(
              icon: Icons.home_outlined,
              title: 'Home profile',
              detail: 'Home monitoring',
            ),
            const _SettingTile(
              icon: Icons.notifications_active_outlined,
              title: 'Notifications',
              detail: 'Configure alert preferences',
            ),
            const _SettingTile(
              icon: Icons.shield_outlined,
              title: 'Privacy and security',
              detail: 'Camera and data settings',
            ),
            const _SettingTile(
              icon: Icons.info_outline_rounded,
              title: 'About VisionGuard',
              detail: 'AI-powered CCTV surveillance',
            ),
          ],
        ),
      ),
    );
  }
}

// PAGE LAYOUT

class _PageScaffold extends StatelessWidget {
  const _PageScaffold({
    required this.title,
    required this.subtitle,
    required this.child,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;

    return ColoredBox(
      color: _canvas,
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              wide ? 38 : 20,
              22,
              wide ? 38 : 20,
              0,
            ),
            sliver: SliverToBoxAdapter(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!wide)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 24),
                            child: _BrandMark(),
                          ),
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 27,
                            height: 1.2,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          subtitle,
                          style: const TextStyle(
                            fontSize: 14,
                            color: _muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (trailing != null) trailing!,
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: wide ? 38 : 20),
            sliver: SliverToBoxAdapter(child: child),
          ),
        ],
      ),
    );
  }
}

// BRAND AND PROFILE

class _BrandMark extends StatelessWidget {
  const _BrandMark({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: _teal,
            borderRadius: BorderRadius.circular(11),
          ),
          child: const Icon(
            Icons.remove_red_eye_rounded,
            color: Colors.white,
            size: 20,
          ),
        ),
        if (!compact) ...[
          const SizedBox(width: 9),
          const Text(
            'VisionGuard',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 17,
              color: _ink,
            ),
          ),
        ],
      ],
    );
  }
}

class _ProfileButton extends StatelessWidget {
  const _ProfileButton();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: _line),
        shape: BoxShape.circle,
      ),
      child: const Icon(
        Icons.person_outline_rounded,
        color: _ink,
        size: 21,
      ),
    );
  }
}

// SYSTEM STATUS

class _SystemBanner extends StatelessWidget {
  const _SystemBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F4F0),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(.8),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.shield_outlined, color: _teal),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'VisionGuard monitoring',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: _ink,
                    fontSize: 14,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Event monitoring connected through the backend API',
                  style: TextStyle(color: _muted, fontSize: 12),
                ),
              ],
            ),
          ),
          const Icon(Icons.circle, size: 9, color: _teal),
        ],
      ),
    );
  }
}

// LIVE STATISTICS

class _QuickStats extends StatelessWidget {
  const _QuickStats({required this.statsFuture});

  final Future<Map<String, dynamic>> statsFuture;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: statsFuture,
      builder: (context, snapshot) {
        final data = snapshot.data ?? {};

        final unacknowledged =
            int.tryParse('${data['unacknowledged'] ?? 0}') ?? 0;

        final todayByType = data['today_by_type'];

        int todayTotal = 0;
        if (todayByType is Map) {
          for (final value in todayByType.values) {
            todayTotal += int.tryParse('$value') ?? 0;
          }
        } else if (todayByType is List) {
          for (final item in todayByType) {
            if (item is num) {
              todayTotal += item.toInt();
            } else if (item is Map) {
              todayTotal +=
                  int.tryParse('${item['count'] ?? item['total'] ?? 0}') ?? 0;
            }
          }
        }

        return Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _StatCard(
                    icon: Icons.warning_amber_rounded,
                    label: 'Alerts today',
                    value: snapshot.hasData ? '$todayTotal' : '—',
                    note: snapshot.hasError ? 'Unavailable' : 'Detected today',
                    tint: const Color(0xFFFFF2E3),
                    iconColor: const Color(0xFFC77828),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _StatCard(
                    icon: Icons.notifications_active_outlined,
                    label: 'Unacknowledged',
                    value: snapshot.hasData ? '$unacknowledged' : '—',
                    note: 'Pending review',
                    tint: const Color(0xFFE7F1F7),
                    iconColor: const Color(0xFF39799B),
                  ),
                ),
              ],
            ),
            if (snapshot.connectionState == ConnectionState.waiting)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: LinearProgressIndicator(),
              ),
            if (snapshot.hasError)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Statistics unavailable. Check backend connection.',
                  style: TextStyle(color: Colors.red, fontSize: 11),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.note,
    required this.tint,
    required this.iconColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final String note;
  final Color tint;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: iconColor, size: 19),
              ),
              const Spacer(),
              const Icon(
                Icons.more_horiz_rounded,
                size: 20,
                color: _muted,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 23,
              color: _ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: _ink,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            note,
            style: const TextStyle(fontSize: 11, color: _muted),
          ),
        ],
      ),
    );
  }
}

// CAMERA PREVIEW PLACEHOLDER

class _LiveCameraCard extends StatelessWidget {
  const _LiveCameraCard();

  @override
  Widget build(BuildContext context) => const LiveFeedView();
}

// EVENTS

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: _ink,
          ),
        ),
      ],
    );
  }
}

class _EventList extends StatelessWidget {
  const _EventList({
    required this.eventsFuture,
    this.limit,
    this.onRefresh,
  });

  final Future<List<VgEvent>> eventsFuture;
  final int? limit;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<VgEvent>>(
      future: eventsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          );
        }

        if (snapshot.hasError) {
          return Column(
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Unable to load events. Check your backend connection.',
                  style: TextStyle(color: Colors.red),
                ),
              ),
              if (onRefresh != null)
                TextButton.icon(
                  onPressed: onRefresh,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Try again'),
                ),
            ],
          );
        }

        final events = snapshot.data ?? [];
        final visibleEvents = events.take(limit ?? events.length).toList();

        if (visibleEvents.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(20),
            child: Center(
              child: Text(
                'No events detected yet.',
                style: TextStyle(color: _muted),
              ),
            ),
          );
        }

        return Column(
          children: [
            for (final event in visibleEvents) ...[
              _EventTile(event: event),
              const SizedBox(height: 9),
            ],
            if (onRefresh != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: onRefresh,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Refresh events'),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _EventTile extends StatelessWidget {
  const _EventTile({required this.event});

  final VgEvent event;

  Future<void> _acknowledge(BuildContext context) async {
    try {
      await Api.ack(event.id);

      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Alert acknowledged')),
      );
    } catch (error) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not acknowledge alert: $error')),
      );
    }
  }

  void _showDetail(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(event.title,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text('${event.cameraId} · ${event.time}'),
            const SizedBox(height: 12),
            if (event.snapshotUrl != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  event.snapshotUrl!,
                  errorBuilder: (_, __, ___) => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Snapshot unavailable')),
                  loadingBuilder: (c, child, p) => p == null
                      ? child
                      : const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator())),
                ),
              )
            else
              const Text('No snapshot for this event'),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => _showDetail(context),
      child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: _line),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: event.color.withOpacity(.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(event.icon, color: event.color, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: _ink,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${event.cameraId} · Track ID ${event.trackId ?? "N/A"}',
                  style: const TextStyle(color: _muted, fontSize: 11),
                ),
                const SizedBox(height: 3),
                Text(
                  'Severity: ${event.severity.toUpperCase()}',
                  style: TextStyle(
                    color: event.color,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (event.detail != null && event.detail!.isNotEmpty)
                  Text(
                    event.detail!,
                    style: const TextStyle(color: _muted, fontSize: 11),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                event.time,
                style: const TextStyle(color: _muted, fontSize: 9),
              ),
              const SizedBox(height: 6),
              if (event.isNew)
                TextButton(
                  onPressed: () => _acknowledge(context),
                  child: const Text(
                    'Acknowledge',
                    style: TextStyle(fontSize: 10),
                  ),
                )
              else
                const Text(
                  'Reviewed',
                  style: TextStyle(
                    color: _teal,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ],
      ),
    ));
  }
}

// CAMERA AND SETTINGS TILES

class _CameraTile extends StatelessWidget {
  const _CameraTile({
    required this.name,
    required this.location,
    required this.online,
  });

  final String name;
  final String location;
  final bool online;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFFEAF2F2),
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(
              Icons.videocam_outlined,
              color: _teal,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  location,
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 9,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: online
                  ? const Color(0xFFE7F4ED)
                  : const Color(0xFFFFF3E3),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              online ? 'ONLINE' : 'OFFLINE',
              style: TextStyle(
                color: online ? _teal : const Color(0xFFAA792D),
                fontSize: 9,
                letterSpacing: .5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingTile extends StatelessWidget {
  const _SettingTile({
    required this.icon,
    required this.title,
    required this.detail,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: _line),
      ),
      child: Row(
        children: [
          Icon(icon, color: _teal),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  detail,
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: _muted),
        ],
      ),
    ));
  }
}

class _DemoNotice extends StatelessWidget {
  const _DemoNotice({
    this.message = 'This feature is not connected to the backend yet.',
  });

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E9),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 16,
            color: Color(0xFFAA792D),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFF82642E),
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
