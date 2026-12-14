import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

const Map<String, String> kTypes = {
  'restricted_zone': 'Restricted zone',
  'child_safety': 'Child safety zone entry',
  'blind_spot': 'Blind spot',
  'camera_tamper': 'Tampering',
  'camera_health': 'Camera health',
  'crowd': 'Crowd gathering',
  'possible_fall': 'Possible fall',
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

  factory VgEvent.fromJson(Map<String, dynamic> j) {
    final rawTimestamp = j['timestamp'];
    final timestamp = rawTimestamp is Timestamp
        ? rawTimestamp.toDate().toIso8601String()
        : (rawTimestamp ?? '').toString();
    return VgEvent(
      id: j['id'].toString(),
      type: j['type'] ?? 'unknown',
      detail: j['detail'] as String?,
      cameraId: (j['camera_id'] ?? 'cam1').toString(),
      trackId: j['track_id'] as int?,
      severity: (j['severity'] ?? 'medium').toString(),
      status: (j['status'] ?? 'new').toString(),
      timestamp: timestamp,
      snapshotUrl: j['snapshot_url'] as String?,
    );
  }

  bool get isNew => status == 'new';

  String get title {
    switch (type) {
      case 'restricted_zone':
        return 'Restricted zone entry';
      case 'child_safety':
        return 'Child safety hazard zone entry';
      case 'blind_spot':
        return 'Disappeared in blind spot';
      case 'camera_tamper':
        switch (detail) {
          case 'dark':
            return 'Camera view is dark';
          case 'covered':
            return 'Camera lens may be blocked';
          case 'moved':
            return 'Camera position changed';
          default:
            return 'Camera tampering';
        }
      case 'camera_health':
        if (detail == 'feed_lost') return 'Video feed lost';
        if (detail == 'stream_error') return 'Camera stream error';
        if (detail == 'source_unavailable') return 'Camera source unavailable';
        if (detail?.startsWith('source_error:') == true) return 'Camera startup error';
        if (detail?.startsWith('model_start_error:') == true) return 'VisionGuard model failed to load';
        if (detail?.startsWith('read_error:') == true) return 'Video frame read error';
        if (detail?.startsWith('reconnect_error:') == true) return 'Camera reconnect error';
        if (detail == 'frozen') return 'Video image is frozen';
        if (detail == 'blurred') return 'Camera image is blurred';
        if (detail?.startsWith('processing_error:') == true) {
          return 'Video processing error';
        }
        return 'Camera health issue';
      case 'crowd':
        return 'Unusual gathering';
      case 'possible_fall':
        return 'Possible fall detected';
      default:
        return type;
    }
  }

  IconData get icon {
    switch (type) {
      case 'restricted_zone':
      case 'child_safety':
        return Icons.block;
      case 'blind_spot':
        return Icons.visibility_off;
      case 'camera_tamper':
        return Icons.videocam_off;
      case 'camera_health':
        return Icons.warning_amber;
      case 'crowd':
        return Icons.groups;
      case 'possible_fall':
        return Icons.personal_injury_outlined;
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
