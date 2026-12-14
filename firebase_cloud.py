"""Optional Firestore/FCM bridge for VisionGuard's local Python backend."""
import os
import threading
from datetime import datetime, timezone

_lock = threading.Lock()
_initialized = False
_db = None
_messaging = None
_owner_uid = os.environ.get("FIREBASE_OWNER_UID", "").strip()


def _client():
    global _initialized, _db, _messaging
    if _initialized:
        return _db, _messaging
    with _lock:
        if _initialized:
            return _db, _messaging
        _initialized = True
        if not _owner_uid or not os.environ.get("GOOGLE_APPLICATION_CREDENTIALS"):
            print("Firebase cloud sync is off: set FIREBASE_OWNER_UID and GOOGLE_APPLICATION_CREDENTIALS.")
            return None, None
        try:
            import firebase_admin
            from firebase_admin import credentials, firestore, messaging

            project_id = os.environ.get("FIREBASE_PROJECT_ID", "").strip()
            options = {"projectId": project_id} if project_id else None
            try:
                firebase_admin.get_app()
            except ValueError:
                firebase_admin.initialize_app(credentials.ApplicationDefault(), options)
            _db = firestore.client()
            _messaging = messaging
        except Exception as exc:
            print(f"WARNING: Firebase cloud sync unavailable ({type(exc).__name__}: {exc})")
    return _db, _messaging


def mirror_event(event):
    """Write event metadata to the signed-in owner's events collection and send push."""
    database, messaging = _client()
    if database is None:
        return
    try:
        event_id = str(event["id"])
        payload = {
            "id": event_id,
            "type": event.get("type", "unknown"),
            "detail": event.get("detail"),
            "camera_id": event.get("camera_id", "cam1"),
            "track_id": event.get("track_id"),
            "severity": event.get("severity", "medium"),
            "status": event.get("status", "new"),
            "timestamp": event.get("timestamp") or datetime.now(timezone.utc).isoformat(),
            "media_storage": "local",
        }
        database.collection("users").document(_owner_uid).collection("events").document(event_id).set(payload)
        _send_push(database, messaging, payload)
    except Exception as exc:
        print(f"WARNING: Firebase event sync failed ({type(exc).__name__}: {exc})")


def update_event_status(event_id, status):
    database, _ = _client()
    if database is None:
        return
    try:
        database.collection("users").document(_owner_uid).collection("events").document(str(event_id)).update({"status": status})
    except Exception as exc:
        print(f"WARNING: Firebase event status sync failed ({type(exc).__name__}: {exc})")


def _send_push(database, messaging, event):
    if messaging is None:
        return
    try:
        device_docs = database.collection("users").document(_owner_uid).collection("devices").stream()
        tokens = [doc.get("token") for doc in device_docs if doc.get("token")]
        if not tokens:
            return
        title = f"VisionGuard: {event['type'].replace('_', ' ').title()}"
        body = f"{event.get('camera_id', 'cam1')} · {event.get('detail') or event.get('severity', 'medium') }"
        message = messaging.MulticastMessage(
            tokens=tokens,
            notification=messaging.Notification(title=title, body=body),
            data={"event_id": event["id"], "type": str(event["type"])},
            webpush=messaging.WebpushConfig(
                notification=messaging.WebpushNotification(title=title, body=body)
            ),
        )
        messaging.send_each_for_multicast(message)
    except Exception as exc:
        print(f"WARNING: Firebase push send failed ({type(exc).__name__}: {exc})")
