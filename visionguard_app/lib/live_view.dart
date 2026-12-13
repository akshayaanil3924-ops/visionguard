import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'api.dart';

/// Live camera preview: polls the server for the latest annotated frame
/// (person boxes, zones) and shows LIVE / OFFLINE / feed-lost state.
class LiveFeedView extends StatefulWidget {
  const LiveFeedView({super.key, this.cameraId});

  /// When supplied, pin this preview to one camera. Otherwise show the selector.
  final String? cameraId;

  @override
  State<LiveFeedView> createState() => _LiveFeedViewState();
}

class _LiveFeedViewState extends State<LiveFeedView> {
  Timer? _timer;
  Uint8List? _frame;
  List<String> _cameraIds = const ['cam1'];
  String _selectedCameraId = 'cam1';
  bool _online = false;
  bool _serverOk = true;
  double? _age;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _poll();
    _timer = Timer.periodic(const Duration(milliseconds: 700), (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    if (_busy) return;
    _busy = true;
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
      final online = status['online'] == true;
      Uint8List? frame = _frame;
      if (online) {
        frame = await Api.liveFrame(cameraId: selectedId) ?? frame;
      }
      if (!mounted) return;
      setState(() {
        _serverOk = true;
        _cameraIds = availableIds;
        _selectedCameraId = selectedId;
        _online = online;
        _age = (status['last_frame_age'] as num?)?.toDouble();
        _frame = frame;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _serverOk = false;
        _online = false;
      });
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = !_serverOk ? 'NO SERVER' : (_online ? 'LIVE' : 'OFFLINE');
    final color = _online ? Colors.greenAccent : Colors.white70;

    Widget picture;
    if (_frame == null) {
      picture = Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
            _serverOk
                ? 'No video yet.\nStart visionguard.py on the PC.'
                : 'Cannot reach the server.\nCheck the address in Settings.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ),
      );
    } else {
      picture = Stack(
        fit: StackFit.expand,
        children: [
          Image.memory(_frame!, fit: BoxFit.cover, gaplessPlayback: true),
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
                    _age == null
                        ? 'Video feed lost'
                        : 'Video feed lost (${_age!.toStringAsFixed(0)} s ago)',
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
                const Icon(Icons.videocam_outlined, color: Colors.white70, size: 19),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.cameraId == null ? 'Live camera' : 'Camera ${widget.cameraId}',
                    style: TextStyle(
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
                        _poll();
                      },
                    ),
                  ),
                const SizedBox(width: 8),
                Container(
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
                ),
              ],
            ),
          ),
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Container(color: const Color(0xFF18282E), child: picture),
          ),
        ],
      ),
    );
  }
}
