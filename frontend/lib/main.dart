import 'package:flutter/material.dart';

void main() => runApp(const VisionGuardApp());

const _ink = Color(0xFF17232D);
const _muted = Color(0xFF7D8A91);
const _canvas = Color(0xFFF4F7F6);
const _teal = Color(0xFF087E78);
const _line = Color(0xFFE5ECE9);

class VisionGuardApp extends StatelessWidget {
  const VisionGuardApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VisionGuard',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: _canvas,
        colorScheme: ColorScheme.fromSeed(seedColor: _teal, surface: _canvas),
        fontFamily: 'Roboto',
      ),
      home: const DashboardShell(),
    );
  }
}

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
    final page = switch (_selected) {
      1 => const AlertsPage(),
      2 => const CamerasPage(),
      3 => const SettingsPage(),
      _ => const OverviewPage(),
    };

    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            if (wide)
              NavigationRail(
                selectedIndex: _selected,
                onDestinationSelected: (value) => setState(() => _selected = value),
                labelType: NavigationRailLabelType.all,
                backgroundColor: Colors.white,
                leading: const Padding(
                  padding: EdgeInsets.fromLTRB(0, 20, 0, 28),
                  child: _BrandMark(compact: true),
                ),
                destinations: const [
                  NavigationRailDestination(icon: Icon(Icons.grid_view_rounded), label: Text('Home')),
                  NavigationRailDestination(icon: Icon(Icons.notifications_none_rounded), label: Text('Alerts')),
                  NavigationRailDestination(icon: Icon(Icons.videocam_outlined), label: Text('Cameras')),
                  NavigationRailDestination(icon: Icon(Icons.tune_rounded), label: Text('Settings')),
                ],
              ),
            Expanded(child: page),
          ],
        ),
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _selected,
              onDestinationSelected: (value) => setState(() => _selected = value),
              destinations: const [
                NavigationDestination(icon: Icon(Icons.grid_view_rounded), label: 'Home'),
                NavigationDestination(icon: Icon(Icons.notifications_none_rounded), label: 'Alerts'),
                NavigationDestination(icon: Icon(Icons.videocam_outlined), label: 'Cameras'),
                NavigationDestination(icon: Icon(Icons.tune_rounded), label: 'Settings'),
              ],
            ),
    );
  }
}

class OverviewPage extends StatelessWidget {
  const OverviewPage({super.key});

  @override
  Widget build(BuildContext context) {
    return _PageScaffold(
      title: 'Good evening',
      subtitle: 'Here’s what’s happening at home.',
      trailing: const _ProfileButton(),
      child: LayoutBuilder(builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 26),
            const _SystemBanner(),
            const SizedBox(height: 18),
            if (wide)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 6, child: _LiveCameraCard()),
                const SizedBox(width: 18),
                const Expanded(flex: 4, child: _QuickStats()),
              ])
            else ...[
              const _QuickStats(),
              const SizedBox(height: 18),
              const _LiveCameraCard(),
            ],
            const SizedBox(height: 28),
            const _SectionHeading(title: 'Recent activity', action: 'View all'),
            const SizedBox(height: 10),
            const _EventList(limit: 3),
            const SizedBox(height: 24),
          ],
        );
      }),
    );
  }
}

class AlertsPage extends StatelessWidget {
  const AlertsPage({super.key});

  @override
  Widget build(BuildContext context) => const _PageScaffold(
        title: 'Alerts',
        subtitle: 'Review activity detected by VisionGuard.',
        trailing: _ProfileButton(),
        child: Padding(
          padding: EdgeInsets.only(top: 26),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _DemoNotice(),
            SizedBox(height: 18),
            _EventList(),
          ]),
        ),
      );
}

class CamerasPage extends StatelessWidget {
  const CamerasPage({super.key});

  @override
  Widget build(BuildContext context) => _PageScaffold(
        title: 'Cameras',
        subtitle: 'Check camera availability and live views.',
        trailing: const _ProfileButton(),
        child: Padding(
          padding: const EdgeInsets.only(top: 26),
          child: Column(children: const [
            _CameraTile(name: 'Main camera', location: 'Living room', online: false),
            SizedBox(height: 12),
            _CameraTile(name: 'Entry camera', location: 'Front door', online: false),
          ]),
        ),
      );
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) => _PageScaffold(
        title: 'Settings',
        subtitle: 'Manage your VisionGuard setup.',
        trailing: const _ProfileButton(),
        child: Padding(
          padding: const EdgeInsets.only(top: 26),
          child: Column(children: const [
            _SettingTile(icon: Icons.home_outlined, title: 'Home profile', detail: 'Home monitoring'),
            _SettingTile(icon: Icons.notifications_active_outlined, title: 'Notifications', detail: 'Configure alert preferences'),
            _SettingTile(icon: Icons.shield_outlined, title: 'Privacy and security', detail: 'Camera and data settings'),
            _SettingTile(icon: Icons.info_outline_rounded, title: 'About VisionGuard', detail: 'Prototype dashboard · Demo mode'),
          ]),
        ),
      );
}

class _PageScaffold extends StatelessWidget {
  const _PageScaffold({required this.title, required this.subtitle, required this.child, this.trailing});
  final String title;
  final String subtitle;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    return ColoredBox(
      color: _canvas,
      child: CustomScrollView(slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(wide ? 38 : 20, 22, wide ? 38 : 20, 0),
          sliver: SliverToBoxAdapter(
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (!wide) const Padding(padding: EdgeInsets.only(bottom: 24), child: _BrandMark()),
                Text(title, style: const TextStyle(fontSize: 27, height: 1.2, fontWeight: FontWeight.w700, color: _ink)),
                const SizedBox(height: 5),
                Text(subtitle, style: const TextStyle(fontSize: 14, color: _muted)),
              ])),
              if (trailing != null) trailing!,
            ]),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: wide ? 38 : 20),
          sliver: SliverToBoxAdapter(child: child),
        ),
      ]),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark({this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(color: _teal, borderRadius: BorderRadius.circular(11)),
          child: const Icon(Icons.remove_red_eye_rounded, color: Colors.white, size: 20),
        ),
        if (!compact) ...[
          const SizedBox(width: 9),
          const Text('VisionGuard', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17, color: _ink)),
        ],
      ]);
}

class _ProfileButton extends StatelessWidget {
  const _ProfileButton();

  @override
  Widget build(BuildContext context) => Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(color: Colors.white, border: Border.all(color: _line), shape: BoxShape.circle),
        child: const Icon(Icons.person_outline_rounded, color: _ink, size: 21),
      );
}

class _SystemBanner extends StatelessWidget {
  const _SystemBanner();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(color: const Color(0xFFE8F4F0), borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          Container(width: 38, height: 38, decoration: BoxDecoration(color: Colors.white.withOpacity(.8), shape: BoxShape.circle), child: const Icon(Icons.shield_outlined, color: _teal)),
          const SizedBox(width: 12),
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Monitoring is ready', style: TextStyle(fontWeight: FontWeight.w700, color: _ink, fontSize: 14)),
            SizedBox(height: 3),
            Text('Dashboard preview · camera connection pending', style: TextStyle(color: _muted, fontSize: 12)),
          ])),
          Container(width: 8, height: 8, decoration: const BoxDecoration(color: Color(0xFFD49A36), shape: BoxShape.circle)),
        ]),
      );
}

class _QuickStats extends StatelessWidget {
  const _QuickStats();

  @override
  Widget build(BuildContext context) => const Row(children: [
        Expanded(child: _StatCard(icon: Icons.videocam_outlined, label: 'Cameras', value: '0 / 2', note: 'connected', tint: Color(0xFFE7F1F7), iconColor: Color(0xFF39799B))),
        SizedBox(width: 12),
        Expanded(child: _StatCard(icon: Icons.warning_amber_rounded, label: 'Alerts today', value: '3', note: 'demo events', tint: Color(0xFFFFF2E3), iconColor: Color(0xFFC77828))),
      ]);
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.icon, required this.label, required this.value, required this.note, required this.tint, required this.iconColor});
  final IconData icon;
  final String label, value, note;
  final Color tint, iconColor;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(17), border: Border.all(color: _line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Container(width: 34, height: 34, decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(11)), child: Icon(icon, color: iconColor, size: 19)), const Spacer(), const Icon(Icons.more_horiz_rounded, size: 20, color: _muted)]),
          const SizedBox(height: 14),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 23, color: _ink)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 13, color: _ink, fontWeight: FontWeight.w600)),
          const SizedBox(height: 3),
          Text(note, style: const TextStyle(fontSize: 11, color: _muted)),
        ]),
      );
}

class _LiveCameraCard extends StatelessWidget {
  const _LiveCameraCard();

  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: const Color(0xFF1E3037), borderRadius: BorderRadius.circular(19)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.fromLTRB(17, 15, 17, 13), child: Row(children: [const Icon(Icons.videocam_outlined, color: Colors.white70, size: 19), const SizedBox(width: 8), const Expanded(child: Text('Live camera', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14))), Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), decoration: BoxDecoration(color: Colors.white.withOpacity(.1), borderRadius: BorderRadius.circular(20)), child: const Text('OFFLINE', style: TextStyle(color: Colors.white70, fontSize: 9, letterSpacing: .8, fontWeight: FontWeight.w700)))])),
          Container(
            height: 208,
            width: double.infinity,
            decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF293D43), Color(0xFF18282E)])),
            child: Stack(children: [
              Positioned(top: 24, left: 22, child: _corner(top: true, left: true)),
              Positioned(top: 24, right: 22, child: _corner(top: true, left: false)),
              Positioned(bottom: 24, left: 22, child: _corner(top: false, left: true)),
              Positioned(bottom: 24, right: 22, child: _corner(top: false, left: false)),
              const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.videocam_off_outlined, color: Color(0xFF93A5A8), size: 34), SizedBox(height: 10), Text('Connect a camera to see live video', style: TextStyle(color: Colors.white70, fontSize: 12))])),
              Positioned(left: 14, bottom: 12, child: Text('PREVIEW PLACEHOLDER', style: TextStyle(color: Colors.white.withOpacity(.35), fontSize: 8, letterSpacing: 1.2, fontWeight: FontWeight.w700))),
            ]),
          ),
          Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 14), child: Row(children: [const Icon(Icons.location_on_outlined, size: 15, color: Colors.white54), const SizedBox(width: 5), const Text('Living room', style: TextStyle(color: Colors.white70, fontSize: 12)), const Spacer(), const Icon(Icons.circle, size: 6, color: Color(0xFFD49A36)), const SizedBox(width: 6), const Text('Not connected', style: TextStyle(color: Colors.white70, fontSize: 11))])),
        ]),
      );

  static Widget _corner({required bool top, required bool left}) {
    const color = Color(0xFF789092);
    return SizedBox(width: 18, height: 18, child: CustomPaint(painter: _CornerPainter(color: color, top: top, left: left)));
  }
}

class _CornerPainter extends CustomPainter {
  const _CornerPainter({required this.color, required this.top, required this.left});
  final Color color;
  final bool top, left;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color..strokeWidth = 1.5..style = PaintingStyle.stroke;
    final x = left ? 0.0 : size.width;
    final y = top ? 0.0 : size.height;
    final dx = left ? 1.0 : -1.0;
    final dy = top ? 1.0 : -1.0;
    canvas.drawLine(Offset(x, y), Offset(x + 10 * dx, y), p);
    canvas.drawLine(Offset(x, y), Offset(x, y + 10 * dy), p);
  }
  @override
  bool shouldRepaint(covariant _CornerPainter oldDelegate) => false;
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, this.action});
  final String title;
  final String? action;
  @override
  Widget build(BuildContext context) => Row(children: [Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _ink)), const Spacer(), if (action != null) Text(action!, style: const TextStyle(color: _teal, fontSize: 12, fontWeight: FontWeight.w600))]);
}

class _Event {
  const _Event(this.title, this.time, this.camera, this.trackId);
  final String title, time, camera;
  final int trackId;
}

const _demoEvents = [
  _Event('Restricted zone entry', 'Today, 1:17 PM', 'Main camera', 54),
  _Event('Restricted zone entry', 'Today, 1:07 PM', 'Main camera', 169),
  _Event('Restricted zone entry', 'Today, 1:17 PM', 'Main camera', 2),
];

class _EventList extends StatelessWidget {
  const _EventList({this.limit});
  final int? limit;

  @override
  Widget build(BuildContext context) => Column(children: [
        for (final event in _demoEvents.take(limit ?? _demoEvents.length)) ...[
          _EventTile(event: event),
          const SizedBox(height: 9),
        ],
        const _DemoNotice(),
      ]);
}

class _EventTile extends StatelessWidget {
  const _EventTile({required this.event});
  final _Event event;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: _line)),
        child: Row(children: [
          Container(width: 40, height: 40, decoration: BoxDecoration(color: const Color(0xFFFFF1E8), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.directions_walk_rounded, color: Color(0xFFC66C34), size: 21)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(event.title, style: const TextStyle(fontWeight: FontWeight.w600, color: _ink, fontSize: 13)), const SizedBox(height: 4), Text('${event.camera} - Track ID ${event.trackId}', style: const TextStyle(color: _muted, fontSize: 11))])),
          const SizedBox(width: 8),
          Text(event.time, style: const TextStyle(color: _muted, fontSize: 10)),
        ]),
      );
}

class _DemoNotice extends StatelessWidget {
  const _DemoNotice();
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: const Color(0xFFFFF8E9), borderRadius: BorderRadius.circular(12)),
        child: const Row(children: [Icon(Icons.info_outline_rounded, size: 16, color: Color(0xFFAA792D)), SizedBox(width: 8), Expanded(child: Text('Sample events for preview. Live alerts will appear after backend connection.', style: TextStyle(color: Color(0xFF82642E), fontSize: 11)))]),
      );
}

class _CameraTile extends StatelessWidget {
  const _CameraTile({required this.name, required this.location, required this.online});
  final String name, location;
  final bool online;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _line)),
        child: Row(children: [Container(width: 44, height: 44, decoration: BoxDecoration(color: const Color(0xFFEAF2F2), borderRadius: BorderRadius.circular(13)), child: const Icon(Icons.videocam_outlined, color: _teal)), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(name, style: const TextStyle(color: _ink, fontWeight: FontWeight.w600)), const SizedBox(height: 4), Text(location, style: const TextStyle(color: _muted, fontSize: 12))])), Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6), decoration: BoxDecoration(color: online ? const Color(0xFFE7F4ED) : const Color(0xFFFFF3E3), borderRadius: BorderRadius.circular(20)), child: Text(online ? 'ONLINE' : 'OFFLINE', style: TextStyle(color: online ? _teal : const Color(0xFFAA792D), fontSize: 9, letterSpacing: .5, fontWeight: FontWeight.w700)))]),
      );
}

class _SettingTile extends StatelessWidget {
  const _SettingTile({required this.icon, required this.title, required this.detail});
  final IconData icon;
  final String title, detail;
  @override
  Widget build(BuildContext context) => Container(margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(15), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: _line)), child: Row(children: [Icon(icon, color: _teal), const SizedBox(width: 13), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(color: _ink, fontWeight: FontWeight.w600)), const SizedBox(height: 4), Text(detail, style: const TextStyle(color: _muted, fontSize: 12))])), const Icon(Icons.chevron_right_rounded, color: _muted)]));
}
