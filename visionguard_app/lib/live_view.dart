import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'api.dart';

/// Live camera preview: fetches frames independently from slower status checks.
class LiveFeedView extends StatefulWidget {
  const LiveFeedView({
    super.key,
    this.cameraId,
    this.allowFullscreen = true,
    this.fullscreen = false,
  });

  /// When supplied, pin this preview to one camera. Otherwise show a selector.
  final String? cameraId;
  final bool allowFullscreen;
  final bool fullscreen;

  @override
  State<LiveFeedView> createState() => _LiveFeedViewState();
}

class _LiveFeedViewState extends State<LiveFeedView> {
  Timer? _frameTimer;
  Timer? _statusTimer;
  Uint8List? _frame;
  List<String> _cameraIds = const ['cam1'];
  String _selectedCameraId = 'cam1';
  bool _online = false;
  bool _serverOk = true;
  bool _stopped = false;
  double? _age;
  bool _frameBusy = false;
  bool _statusBusy = false;

  @override
  void initState() {
    super.initState();
    _startPolling();
  }

  @override
  void dispose() {
    _stopPolling();
    super.dispose();
  }

  void _startPolling() {
    _pollStatus();
    _pollFrame();
    _statusTimer = Timer.periodic(const Duration(seconds: 1), (_) => _pollStatus());
    _frameTimer = Timer.periodic(
      const Duration(milliseconds: 125),
      (_) => _pollFrame(),
    );
  }

  void _stopPolling() {
    _frameTimer?.cancel();
    _statusTimer?.cancel();
    _frameTimer = null;
    _statusTimer = null;
  }

  String get _activeCameraId => widget.cameraId ?? _selectedCameraId;

  Future<void> _pollStatus() async {
    if (_statusBusy) return;
    _statusBusy = true;
    try {
      final availableIds = widget.cameraId != null
          ? <String>[widget.cameraId!]
          : (await Api.cameras())
              .map((camera) => camera['camera_id'].toString())
              .toList();
      if (availableIds.isEmpty) availableIds.add('cam1');
      final selectedId = widget.cameraId ??
          (availableIds.contains(_selectedCameraId)
              ? _selectedCameraId
              : availableIds.first);
      final status = await Api.cameraStatus(cameraId: selectedId);
      if (!mounted) return;
      setState(() {
        _serverOk = true;
        _cameraIds = availableIds;
        _selectedCameraId = selectedId;
        _online = status['online'] == true;
        _stopped = status['stopped'] == true;
        _age = (status['last_frame_age'] as num?)?.toDouble();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _serverOk = false;
        _online = false;
      });
    } finally {
      _statusBusy = false;
    }
  }

  Future<void> _pollFrame() async {
    if (_frameBusy || !_online) return;
    _frameBusy = true;
    final requestedCameraId = _activeCameraId;
    try {
      final frame = await Api.liveFrame(cameraId: requestedCameraId);
      if (!mounted || frame == null || requestedCameraId != _activeCameraId) return;
      setState(() => _frame = frame);
    } catch (_) {
      // Status polling will show a server or feed error if the connection is down.
    } finally {
      _frameBusy = false;
    }
  }

  Future<void> _showFullscreen() async {
    final cameraId = _activeCameraId;
    _stopPolling();
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => Dialog.fullscreen(
          backgroundColor: const Color(0xFF081316),
          child: LiveFeedView(
            cameraId: cameraId,
            allowFullscreen: false,
            fullscreen: true,
          ),
        ),
      );
    } finally {
      if (mounted) _startPolling();
    }
  }

  Widget _picture({required BoxFit fit}) {
    if (_frame == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
            _serverOk
                ? (_stopped
                    ? 'Video stopped.'
                    : 'No video yet.\nStart visionguard.py on the PC.')
                : 'Cannot reach the server.\nCheck the address in Settings.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.memory(_frame!, fit: fit, gaplessPlayback: true),
        if (!_online)
          Container(
            color: Colors.black54,
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.videocam_off, color: Colors.white, size: 34),
                const SizedBox(height: 6),
                Text(
                  _stopped
                      ? 'Video stopped'
                      : (_age == null
                          ? 'Video feed lost'
                          : 'Video feed lost (${_age!.toStringAsFixed(0)} s ago)'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final label = !_serverOk ? 'NO SERVER' : (_online ? 'LIVE' : 'OFFLINE');
    final labelColor = _online ? Colors.greenAccent : Colors.white70;

    if (widget.fullscreen) {
      return Material(
        color: const Color(0xFF081316),
        child: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Center(child: _picture(fit: BoxFit.contain)),
              Positioned(
                top: 18,
                left: 22,
                child: Row(
                  children: [
                    Text(
                      'Camera ${widget.cameraId}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 12),
                    _StatusBadge(label: label, color: labelColor),
                  ],
                ),
              ),
              Positioned(
                top: 8,
                right: 12,
                child: IconButton.filledTonal(
                  tooltip: 'Close full screen',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                  style: IconButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.white.withAlpha(30),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFF1E3037),
        borderRadius: BorderRadius.circular(19),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(17, 15, 17, 13),
            child: Row(
              children: [
                const Icon(Icons.videocam_outlined,
                    color: Colors.white70, size: 19),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.cameraId == null
                        ? 'Live camera'
                        : 'Camera ${widget.cameraId}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ),
                if (widget.cameraId == null)
                  DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _cameraIds.contains(_selectedCameraId)
                          ? _selectedCameraId
                          : _cameraIds.first,
                      dropdownColor: const Color(0xFF263A41),
                      iconEnabledColor: Colors.white70,
                      style: const TextStyle(color: Colors.white, fontSize: 11),
                      items: [
                        for (final cameraId in _cameraIds)
                          DropdownMenuItem(
                            value: cameraId,
                            child: Text(cameraId),
                          ),
                      ],
                      onChanged: (cameraId) {
                        if (cameraId == null) return;
                        setState(() {
                          _selectedCameraId = cameraId;
                          _frame = null;
                        });
                        _pollStatus();
                      },
                    ),
                  ),
                const SizedBox(width: 8),
                _StatusBadge(label: label, color: labelColor),
              ],
            ),
          ),
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Container(
              color: const Color(0xFF18282E),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _picture(fit: BoxFit.cover),
                  if (widget.allowFullscreen)
                    Positioned(
                      top: 9,
                      right: 9,
                      child: IconButton.filledTonal(
                        tooltip: 'View full screen',
                        onPressed: _showFullscreen,
                        icon: const Icon(Icons.fullscreen_rounded),
                        style: IconButton.styleFrom(
                          foregroundColor: Colors.white,
                          backgroundColor: Colors.black.withAlpha(130),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: color.withAlpha(40),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 9,
            letterSpacing: .8,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
}
