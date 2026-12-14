import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
      const CoveragePage(),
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
                selectedIconTheme: const IconThemeData(color: _teal),
                unselectedIconTheme: const IconThemeData(color: _muted),
                selectedLabelTextStyle: const TextStyle(
                  color: _ink,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
                unselectedLabelTextStyle: const TextStyle(
                  color: _muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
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
                    icon: Icon(Icons.map_outlined),
                    label: Text('Coverage'),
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
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(.018, 0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: KeyedSubtree(key: ValueKey(_selected), child: pages[_selected]),
              ),
            ),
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
                  icon: Icon(Icons.map_outlined),
                  label: 'Coverage',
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
  String _category = 'All';

  static const Map<String, Set<String>> _categoryTypes = {
    'Child safety alerts': {'child_safety'},
    'Blind spot disappearance': {'blind_spot'},
    'Crowd': {'crowd'},
    'Camera health': {'camera_health', 'camera_tamper'},
    'Smart pendant': {'possible_fall'},
    'Restricted area': {'restricted_zone'},
  };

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
    _eventsFuture = Api.events(limit: 100).then((events) {
      final types = _categoryTypes[_category];
      return types == null ? events : events.where((event) => types.contains(event.type)).toList();
    });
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
      subtitle: 'Filter events by the kind of alert you need to review.',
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
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final category in ['All', ..._categoryTypes.keys]) ...[
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(category),
                        selected: _category == category,
                        onSelected: (_) {
                          setState(() {
                            _category = category;
                            _loadEvents();
                          });
                        },
                        selectedColor: _teal,
                        backgroundColor: Colors.white,
                        labelStyle: TextStyle(
                          color: _category == category ? Colors.white : _ink,
                          fontWeight: FontWeight.w600,
                        ),
                        side: BorderSide(color: _category == category ? _teal : _line),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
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

  Future<void> _addCamera() async {
    final idController = TextEditingController(text: 'cam${_cameras.length + 1}');
    final nameController = TextEditingController();
    final sourceController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final details = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add a camera'),
      scrollable: true,
        content: SizedBox(
          width: 440,
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: idController,
                  decoration: const InputDecoration(labelText: 'Camera ID', hintText: 'cam2'),
                  validator: (value) => value == null || !RegExp(r'^[A-Za-z0-9_-]{1,40}$').hasMatch(value.trim())
                      ? 'Use letters, numbers, _ or -'
                      : null,
                ),
                TextFormField(
                  controller: nameController,
                  decoration: const InputDecoration(labelText: 'Display name', hintText: 'Front entrance'),
                  validator: (value) => value == null || value.trim().isEmpty ? 'Enter a camera name' : null,
                ),
                TextFormField(
                  controller: sourceController,
                  decoration: const InputDecoration(
                    labelText: 'Video source',
                    hintText: '0, videos/sample.mp4, or rtsp://…',
                    helperText: 'Use 0 for the first webcam, a video path, or a camera stream URL.',
                  ),
                  validator: (value) => value == null || value.trim().isEmpty ? 'Enter a source' : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton.icon(
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              Navigator.pop(dialogContext, {
                'camera_id': idController.text.trim(),
                'name': nameController.text.trim(),
                'source': sourceController.text.trim(),
              });
            },
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add camera'),
          ),
        ],
      ),
    );
    idController.dispose();
    nameController.dispose();
    sourceController.dispose();
    if (details == null) return;
    try {
      await Api.addCamera(
        cameraId: details['camera_id']!,
        name: details['name']!,
        source: details['source']!,
      );
      await Api.startCamera(details['camera_id']!);
      await _check();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${details['name']} added; processing started.')),
      );
    } catch (error) {
      await _check();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Camera setup: $error')),
      );
    }
  }

  Future<void> _toggleCamera(Map<String, dynamic> camera) async {
    final id = camera['camera_id'].toString();
    try {
      if (camera['processing'] == true) {
        await Api.stopCamera(id);
      } else {
        await Api.startCamera(id);
      }
      await _check();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  Future<void> _removeCamera(Map<String, dynamic> camera) async {
    final id = camera['camera_id'].toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove camera?'),
        content: Text('Remove ${camera['name'] ?? id} from this setup?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await Api.deleteCamera(id);
      await _check();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return _PageScaffold(
      title: 'Cameras',
      subtitle: 'Add and manage each camera in your setup.',
      trailing: FilledButton.icon(
        onPressed: _addCamera,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add camera'),
      ),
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
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: _line),
                        boxShadow: const [BoxShadow(color: Color(0x090A2A31), blurRadius: 18, offset: Offset(0, 7))],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(color: const Color(0xFFE7F5F3), borderRadius: BorderRadius.circular(13)),
                                child: const Icon(Icons.videocam_rounded, color: _teal),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text((camera['name'] ?? camera['camera_id']).toString(), style: const TextStyle(color: _ink, fontWeight: FontWeight.w700)),
                                  Text(camera['camera_id'].toString(), style: const TextStyle(color: _muted, fontSize: 11)),
                                ]),
                              ),
                              IconButton(
                                tooltip: 'Remove camera',
                                onPressed: camera['configured'] == true ? () => _removeCamera(camera) : null,
                                icon: const Icon(Icons.delete_outline_rounded, color: _muted),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          LiveFeedView(cameraId: camera['camera_id'].toString()),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  (camera['source_label'] ?? 'No source configured').toString(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: _muted, fontSize: 11),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton.tonalIcon(
                                onPressed: camera['configured'] == true ? () => _toggleCamera(camera) : null,
                                icon: Icon(camera['processing'] == true ? Icons.stop_rounded : Icons.play_arrow_rounded),
                                label: Text(camera['processing'] == true ? 'Stop' : 'Start'),
                              ),
                            ],
                          ),
                        ],
                      ),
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
  late Future<List<Map<String, dynamic>>> _crowdFuture;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _load() {
    _eventsFuture = Api.events(limit: 100);
    _crowdFuture = Api.crowdMeasurements(limit: 300);
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(_load);
    try {
      await Future.wait([_eventsFuture, _crowdFuture]);
    } catch (_) {
      // The FutureBuilder shows the connection error.
    }
  }

  @override
  Widget build(BuildContext context) {
    return _PageScaffold(
      title: 'Analytics',
      subtitle: 'A crowd alert requires at least 10 nearby people, not 10 spread across the scene.',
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

            return ListView(
              children: [
                _CrowdHistoryCard(measurementsFuture: _crowdFuture),
                const SizedBox(height: 22),
                if (events.isEmpty)
                  const _AnalyticsNotice(
                    text: 'No alerts have been saved yet. Crowd readings appear above while a video is running.',
                  )
                else ...[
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
                    'Person counts come from detections. Physical density is shown only when the camera has a floor calibration; other cameras show image occupancy.',
                    style: TextStyle(color: _muted, fontSize: 11, height: 1.4),
                  ),
                ],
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

class _CrowdHistoryCard extends StatelessWidget {
  const _CrowdHistoryCard({required this.measurementsFuture});
  final Future<List<Map<String, dynamic>>> measurementsFuture;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: measurementsFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const _AnalyticsNotice(
            text: 'Crowd history is unavailable. Restart the VisionGuard server to enable saved measurements.',
          );
        }
        if (!snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.all(18),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        final grouped = <String, List<Map<String, dynamic>>>{};
        for (final row in snapshot.data!) {
          final camera = row['camera_id'].toString();
          grouped.putIfAbsent(camera, () => []).add(row);
        }
        if (grouped.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _line),
            ),
            child: const Text(
              'Crowd readings will appear here when a video is running.',
              style: TextStyle(color: _muted, fontSize: 12),
            ),
          );
        }

        final cameraNames = grouped.keys.toList()..sort();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _SectionHeading(title: 'Crowd activity'),
            const SizedBox(height: 10),
            for (final camera in cameraNames)
              _CrowdCameraCard(cameraId: camera, samples: grouped[camera]!),
          ],
        );
      },
    );
  }
}

class _CrowdCameraCard extends StatelessWidget {
  const _CrowdCameraCard({required this.cameraId, required this.samples});
  final String cameraId;
  final List<Map<String, dynamic>> samples;

  @override
  Widget build(BuildContext context) {
    final latest = samples.last;
    final counts = samples
        .map((row) => int.tryParse('${row['people_count']}') ?? 0)
        .toList();
    final peakCount = counts.fold<int>(0, (peak, count) => count > peak ? count : peak);
    final groupCounts = samples
        .map((row) => int.tryParse('${row['cluster_count']}') ?? 0)
        .toList();
    final density = latest['density_people_m2'];
    final occupancy = (latest['image_occupancy'] as num?)?.toDouble() ?? 0;
    final densityLabel = density is num
        ? '${density.toStringAsFixed(2)} people/m² average'
        : '${(occupancy * 100).toStringAsFixed(1)}% image occupancy (uncalibrated)';
    final crowdActive = latest['crowd_active'] == true;
    final recentGroups = groupCounts.length > 30
        ? groupCounts.sublist(groupCounts.length - 30)
        : groupCounts;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: _line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.videocam_outlined, color: _teal, size: 18),
          const SizedBox(width: 7),
          Expanded(child: Text(cameraId, style: const TextStyle(color: _ink, fontWeight: FontWeight.w700))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: crowdActive ? const Color(0xFFFFE9E7) : const Color(0xFFE7F4ED),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              crowdActive ? 'GATHERING' : 'NORMAL',
              style: TextStyle(color: crowdActive ? Colors.red : _teal, fontSize: 9, fontWeight: FontWeight.w700),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _AnalyticsMetric(label: 'People in frame', value: '${latest['people_count']}')),
          const SizedBox(width: 10),
          Expanded(child: _AnalyticsMetric(label: 'Largest close group', value: '${latest['cluster_count']}')),
        ]),
        const SizedBox(height: 8),
        Text('Peak frame count in these readings: $peakCount', style: const TextStyle(color: _muted, fontSize: 10)),
        Text(densityLabel, style: const TextStyle(color: _muted, fontSize: 11)),
        const SizedBox(height: 9),
        SizedBox(height: 48, child: CustomPaint(
          painter: _CrowdSparkline(counts: recentGroups),
          child: const SizedBox.expand(),
        )),
        const Text('Nearby group size trend; alerts require 10 people together for 3 seconds.',
            style: TextStyle(color: _muted, fontSize: 10)),
        Text('${samples.length} recent readings shown', style: const TextStyle(color: _muted, fontSize: 10)),
      ]),
    );
  }
}

class _CrowdSparkline extends CustomPainter {
  const _CrowdSparkline({required this.counts});
  final List<int> counts;

  @override
  void paint(Canvas canvas, Size size) {
    if (counts.isEmpty) return;
    var maximum = 1;
    for (final count in counts) {
      if (count > maximum) maximum = count;
    }
    final path = Path();
    for (var i = 0; i < counts.length; i++) {
      final x = counts.length == 1 ? size.width / 2 : i * size.width / (counts.length - 1);
      final y = size.height - (counts[i] / maximum) * (size.height - 5) - 2.5;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, Paint()
      ..color = _teal
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(covariant _CrowdSparkline oldDelegate) => oldDelegate.counts != counts;
}

// CAMERA COVERAGE MAP

class CoveragePage extends StatefulWidget {
  const CoveragePage({super.key});

  @override
  State<CoveragePage> createState() => _CoveragePageState();
}

class _CoveragePageState extends State<CoveragePage> {
  late Future<Map<String, dynamic>> _configFuture;
  Set<String>? _selectedCameras;

  @override
  void initState() {
    super.initState();
    _configFuture = Api.coverageConfig();
  }

  Future<void> _refresh() async {
    setState(() {
      _configFuture = Api.coverageConfig();
    });
    try {
      await _configFuture;
    } catch (_) {
      // The FutureBuilder shows map loading errors.
    }
  }

  @override
  Widget build(BuildContext context) {
    return _PageScaffold(
      title: 'Camera coverage',
      subtitle: 'Estimated camera views across the CITIC floor plan.',
      trailing: IconButton(
        onPressed: _refresh,
        icon: const Icon(Icons.refresh_rounded, color: _teal),
        tooltip: 'Refresh coverage map',
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 24),
        child: FutureBuilder<Map<String, dynamic>>(
          future: _configFuture,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const _AnalyticsNotice(
                text: 'Coverage map unavailable. Check the server and CITIC map files.',
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final config = snapshot.data!;
            final cameras = (config['cameras'] as List)
                .map((item) => Map<String, dynamic>.from(item as Map))
                .toList();
            final names = cameras.map((camera) => camera['name'].toString()).toSet();
            final visible = _selectedCameras ?? names;
            final imageWidth = (config['image_width'] as num).toDouble();
            final imageHeight = (config['image_height'] as num).toDouble();
            final widthM = (config['width_m'] as num).toDouble();
            final heightM = (config['height_m'] as num).toDouble();

            return ListView(
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (var i = 0; i < cameras.length; i++)
                      FilterChip(
                        selected: visible.contains(cameras[i]['name']),
                        selectedColor: _coverageColors[i % _coverageColors.length].withOpacity(.18),
                        checkmarkColor: _coverageColors[i % _coverageColors.length],
                        label: Text(cameras[i]['name'].toString()),
                        onSelected: (on) {
                          setState(() {
                            final selected = Set<String>.from(visible);
                            final name = cameras[i]['name'].toString();
                            if (on) {
                              selected.add(name);
                            } else {
                              selected.remove(name);
                            }
                            _selectedCameras = selected;
                          });
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _line),
                  ),
                  child: AspectRatio(
                    aspectRatio: imageWidth / imageHeight,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Stack(fit: StackFit.expand, children: [
                        Image.network(
                          config['image_url'].toString(),
                          fit: BoxFit.fill,
                          errorBuilder: (context, error, stack) => const ColoredBox(
                            color: Color(0xFFE9EEEC),
                            child: Center(child: Text('Could not load floor plan image')),
                          ),
                        ),
                        CustomPaint(
                          painter: _CoveragePainter(
                            cameras: cameras,
                            visible: visible,
                            widthM: widthM,
                            heightM: heightM,
                            normalYAxis: config['normal_y_axis'] == true,
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(children: [
                  Container(width: 12, height: 12, decoration: const BoxDecoration(color: _teal, shape: BoxShape.circle)),
                  const SizedBox(width: 7),
                  const Expanded(child: Text('Camera position', style: TextStyle(color: _muted, fontSize: 11))),
                  Container(width: 18, height: 12, decoration: BoxDecoration(color: _teal.withOpacity(.2), border: Border.all(color: _teal))),
                  const SizedBox(width: 7),
                  const Expanded(child: Text('Estimated view coverage', style: TextStyle(color: _muted, fontSize: 11))),
                ]),
                const SizedBox(height: 10),
                const Text(
                  'Coverage outlines come from the CITIC camera calibration files. Areas without a colored outline have no calibrated camera coverage in this map. Your home CCTV cameras need their own calibration before they can appear here.',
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

const _coverageColors = [
  Color(0xFF087E78),
  Color(0xFF39799B),
  Color(0xFFC77828),
  Color(0xFF8A5CA8),
  Color(0xFFB84E61),
];

class _CoveragePainter extends CustomPainter {
  _CoveragePainter({
    required this.cameras,
    required this.visible,
    required this.widthM,
    required this.heightM,
    required this.normalYAxis,
  });

  final List<Map<String, dynamic>> cameras;
  final Set<String> visible;
  final double widthM;
  final double heightM;
  final bool normalYAxis;

  Offset _point(dynamic value, Size size) {
    final x = (value[0] as num).toDouble();
    final y = (value[1] as num).toDouble();
    final mapY = normalYAxis ? y : heightM - y;
    return Offset(x / widthM * size.width, mapY / heightM * size.height);
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < cameras.length; i++) {
      final camera = cameras[i];
      if (!visible.contains(camera['name'].toString())) continue;
      final color = _coverageColors[i % _coverageColors.length];
      final polygon = (camera['polygon'] as List).cast<dynamic>();
      if (polygon.length < 3) continue;
      final path = Path()..moveTo(_point(polygon.first, size).dx, _point(polygon.first, size).dy);
      for (final point in polygon.skip(1)) {
        final p = _point(point, size);
        path.lineTo(p.dx, p.dy);
      }
      path.close();
      canvas.drawPath(path, Paint()..color = color.withOpacity(.20));
      canvas.drawPath(path, Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2);

      final position = _point(camera['position'], size);
      canvas.drawCircle(position, 6, Paint()..color = color);
      canvas.drawCircle(position, 6, Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5);
      final label = TextPainter(
        text: TextSpan(text: camera['name'].toString(), style: TextStyle(
          color: color,
          fontSize: (size.width * .018).clamp(10.0, 15.0).toDouble(),
          fontWeight: FontWeight.w700,
          shadows: const [Shadow(color: Colors.white, blurRadius: 3)],
        )),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: size.width * .24);
      label.paint(canvas, position + Offset(7, -label.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _CoveragePainter oldDelegate) =>
      oldDelegate.visible != visible || oldDelegate.cameras != cameras;
}

// SETTINGS PAGE

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const _preferenceCategories = [
    'Child safety alerts',
    'Blind spot disappearance',
    'Crowd',
    'Camera health',
    'Smart pendant',
    'Restricted area',
  ];

  String _homeProfile = 'Home monitoring';
  Map<String, bool> _alertPreferences = {
    for (final category in _preferenceCategories) category: true,
  };

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _homeProfile = prefs.getString('vg_home_profile') ?? 'Home monitoring';
      _alertPreferences = {
        for (final category in _preferenceCategories)
          category: prefs.getBool('vg_alert_${_preferenceKey(category)}') ?? true,
      };
    });
  }

  String _preferenceKey(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');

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

  Future<void> _editHomeProfile() async {
    final controller = TextEditingController(text: _homeProfile);
    final saved = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Home profile'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 60,
          decoration: const InputDecoration(labelText: 'Profile name'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    controller.dispose();
    if (saved == null || saved.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('vg_home_profile', saved);
    if (!mounted) return;
    setState(() => _homeProfile = saved);
  }

  Future<void> _editAlertPreferences() async {
    final draft = Map<String, bool>.from(_alertPreferences);
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Alert preferences'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Choose which alert categories to receive when push delivery is connected. Preferences are saved on this device; Firebase push is currently paused.',
                    style: TextStyle(color: _muted, fontSize: 13),
                  ),
                ),
                for (final category in _preferenceCategories)
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(category),
                    value: draft[category] ?? true,
                    activeColor: _teal,
                    onChanged: (enabled) => setDialogState(() => draft[category] = enabled),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Save preferences')),
          ],
        ),
      ),
    );
    if (saved != true) return;
    final prefs = await SharedPreferences.getInstance();
    for (final category in _preferenceCategories) {
      await prefs.setBool('vg_alert_${_preferenceKey(category)}', draft[category] ?? true);
    }
    if (!mounted) return;
    setState(() => _alertPreferences = draft);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Alert preferences saved on this device.')),
    );
  }

  Future<void> _showPrivacyInfo() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Privacy and security'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SettingsInfoLine(icon: Icons.memory_outlined, text: 'Video analysis runs on the VisionGuard PC backend.'),
            SizedBox(height: 14),
            _SettingsInfoLine(icon: Icons.storage_outlined, text: 'Event history and clips are stored locally. Backups follow the configured retention period.'),
            SizedBox(height: 14),
            _SettingsInfoLine(icon: Icons.cloud_outlined, text: 'Firebase sign-in is active. Cloud alerts and push delivery are paused for now.'),
          ],
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close'))],
      ),
    );
  }

  void _showAbout() {
    showAboutDialog(
      context: context,
      applicationName: 'VisionGuard',
      applicationVersion: 'Demo',
      applicationIcon: const Icon(Icons.shield_outlined, color: _teal, size: 38),
      children: const [
        Text('Local-first CCTV monitoring with camera health, safety, crowd, and blind-spot alerts.'),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return _PageScaffold(
      title: 'Settings',
      subtitle: 'Manage your cameras, alerts, and local system preferences.',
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
            _SettingTile(
              icon: Icons.home_outlined,
              title: 'Home profile',
              detail: _homeProfile,
              onTap: _editHomeProfile,
            ),
            _SettingTile(
              icon: Icons.notifications_active_outlined,
              title: 'Alert preferences',
              detail: 'Choose categories for when push delivery is connected',
              onTap: _editAlertPreferences,
            ),
            _SettingTile(
              icon: Icons.shield_outlined,
              title: 'Privacy and security',
              detail: 'How VisionGuard processes and stores data',
              onTap: _showPrivacyInfo,
            ),
            _SettingTile(
              icon: Icons.info_outline_rounded,
              title: 'About VisionGuard',
              detail: 'AI-powered CCTV surveillance',
              onTap: _showAbout,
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
    return LayoutBuilder(
      builder: (context, constraints) {
        final showName = !compact && constraints.maxWidth >= 135;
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
                Icons.shield_outlined,
                color: Colors.white,
                size: 20,
              ),
            ),
            if (showName) ...[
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
      },
    );
  }
}

class _ProfileButton extends StatelessWidget {
  const _ProfileButton();

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Account options',
      onSelected: (value) async {
        if (value != 'sign_out') return;
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Sign out?'),
            content: const Text('You will need to sign in again to open VisionGuard.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Sign out')),
            ],
          ),
        );
        if (confirmed == true) await FirebaseAuth.instance.signOut();
      },
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          enabled: false,
          child: Text(FirebaseAuth.instance.currentUser?.email ?? 'VisionGuard admin'),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem<String>(
          value: 'sign_out',
          child: Row(children: [Icon(Icons.logout_rounded, size: 18), SizedBox(width: 10), Text('Sign out')]),
        ),
      ],
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: _line),
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.person_outline_rounded, color: _ink, size: 21),
      ),
    );
  }
}

// SYSTEM STATUS

class _SystemBanner extends StatefulWidget {
  const _SystemBanner();

  @override
  State<_SystemBanner> createState() => _SystemBannerState();
}

class _SystemBannerState extends State<_SystemBanner> {
  Timer? _timer;
  bool _checking = true;
  bool _serverAvailable = false;
  int _online = 0;
  int _known = 0;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final cameras = await Api.cameras();
      if (!mounted) return;
      setState(() {
        _serverAvailable = true;
        _known = cameras.length;
        _online = cameras.where((camera) => camera['online'] == true).length;
        _checking = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _serverAvailable = false;
        _online = 0;
        _known = 0;
        _checking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = !_serverAvailable
        ? const Color(0xFFB42318)
        : (_online > 0 ? _teal : const Color(0xFFC77828));
    final title = _checking
        ? 'Checking VisionGuard…'
        : (!_serverAvailable ? 'Backend unavailable' : 'VisionGuard backend connected');
    final detail = _checking
        ? 'Checking the local server and camera feeds'
        : (!_serverAvailable
            ? 'Start server.py and check the server address in Settings.'
            : (_online > 0
                ? '$_online of $_known camera feed${_known == 1 ? '' : 's'} live'
                : 'Server is ready; no camera video is currently arriving.'));

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: statusColor.withAlpha(22),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(220),
              shape: BoxShape.circle,
            ),
            child: Icon(
              _serverAvailable ? Icons.shield_outlined : Icons.cloud_off_outlined,
              color: statusColor,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, color: _ink, fontSize: 14)),
                const SizedBox(height: 3),
                Text(detail, style: const TextStyle(color: _muted, fontSize: 12)),
              ],
            ),
          ),
          Icon(Icons.circle, size: 9, color: _checking ? _muted : statusColor),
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
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line),
        boxShadow: const [
          BoxShadow(color: Color(0x060A2A31), blurRadius: 14, offset: Offset(0, 5)),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(color: const Color(0xFFEAF5F3), borderRadius: BorderRadius.circular(13)),
                  child: Icon(icon, color: _teal, size: 21),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(color: _ink, fontWeight: FontWeight.w700, fontSize: 14)),
                      const SizedBox(height: 4),
                      Text(detail, style: const TextStyle(color: _muted, fontSize: 12, height: 1.35)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.chevron_right_rounded, color: _muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsInfoLine extends StatelessWidget {
  const _SettingsInfoLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: _teal),
          const SizedBox(width: 11),
          Expanded(child: Text(text, style: const TextStyle(color: _ink, fontSize: 13, height: 1.4))),
        ],
      );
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
