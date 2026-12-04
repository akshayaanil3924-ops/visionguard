import 'package:flutter/material.dart';

const Map<String, String> kTypes = {
  'restricted_zone': 'Restricted zone',
  'blind_spot': 'Blind spot',
  'camera_tamper': 'Tampering',
  'camera_health': 'Camera health',
};

class VgEvent {
  final String id;
  final String type;
  final String? detail;
  final String cameraId;
  final int? trackId;
  final String severity;
  final String status;
  final String timestamp;
  final String? snapshotUrl;

  VgEvent({
    required this.id,
    required this.type,
    this.detail,
    required this.cameraId,
    this.trackId,
    required this.severity,
    required this.status,
    required this.timestamp,
    this.snapshotUrl,
  });

  factory VgEvent.fromJson(Map<String, dynamic> j) => VgEvent(
        id: j['id'].toString(),
        type: j['type'] ?? 'unknown',
        detail: j['detail'] as String?,
        cameraId: (j['camera_id'] ?? 'cam1').toString(),
        trackId: j['track_id'] as int?,
        severity: (j['severity'] ?? 'medium').toString(),
        status: (j['status'] ?? 'new').toString(),
        timestamp: (j['timestamp'] ?? '').toString(),
        snapshotUrl: j['snapshot_url'] as String?,
      );

  bool get isNew => status == 'new';

  String get title {
    switch (type) {
      case 'restricted_zone':
        return 'Restricted zone entry';
      case 'blind_spot':
        return 'Disappeared in blind spot';
      case 'camera_tamper':
        return 'Camera tampering';
      case 'camera_health':
        return 'Camera health issue';
      default:
        return type;
    }
  }

  IconData get icon {
    switch (type) {
      case 'restricted_zone':
        return Icons.block;
      case 'blind_spot':
        return Icons.visibility_off;
      case 'camera_tamper':
        return Icons.videocam_off;
      case 'camera_health':
        return Icons.warning_amber;
      default:
        return Icons.notifications;
    }
  }

  Color get color {
    switch (severity) {
      case 'high':
        return Colors.red;
      case 'medium':
        return Colors.orange;
      default:
        return Colors.blue;
    }
  }

  String get time => timestamp.replaceFirst('T', ' ');
}