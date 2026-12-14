import json, os, queue, re, sqlite3, subprocess, sys, threading, time, uuid, zipfile
from collections import deque
from datetime import datetime, timedelta
from urllib.parse import urlsplit
import cv2
import numpy as np
from flask import Flask, request, jsonify, send_from_directory, Response
from cross_camera import CrossCameraAssociator
from firebase_cloud import mirror_event, update_event_status

app = Flask(__name__)
cross_camera = CrossCameraAssociator()
BASE_DIR = os.path.dirname(os.path.abspath(__file__))
DB = os.path.join(BASE_DIR, "visionguard.db")
SNAP_DIR = os.path.join(BASE_DIR, "snapshots")
CLIP_DIR = os.path.join(BASE_DIR, "clips")
BACKUP_DIR = os.path.join(BASE_DIR, "backups")
BACKUP_RETENTION_DAYS = max(1, int(os.environ.get("VG_BACKUP_RETENTION_DAYS", "15")))
CLIP_PRE_SECONDS = 5
CLIP_POST_SECONDS = 5
CLIP_CAPTURE_FPS = 3
CLIP_JOBS = queue.Queue()
MAP_CONFIG_DIR = os.path.join(
    BASE_DIR, "datasets",
    "GTEC-UDC-citic-mtmc-dataset-7b2f3a6", "map_config")
os.makedirs(SNAP_DIR, exist_ok=True)
os.makedirs(CLIP_DIR, exist_ok=True)

def db():
    conn = sqlite3.connect(DB)
    conn.row_factory = sqlite3.Row
    return conn

with db() as c:
    c.execute("""CREATE TABLE IF NOT EXISTS events (
        id TEXT PRIMARY KEY, type TEXT, detail TEXT, camera_id TEXT,
        track_id INTEGER, severity TEXT, status TEXT, timestamp TEXT, snapshot TEXT,
        clip TEXT)""")
    event_columns = {row[1] for row in c.execute("PRAGMA table_info(events)")}
    if "clip" not in event_columns:
        c.execute("ALTER TABLE events ADD COLUMN clip TEXT")
    c.execute("""CREATE TABLE IF NOT EXISTS crowd_measurements (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        camera_id TEXT NOT NULL,
        timestamp TEXT NOT NULL,
        video_time REAL,
        people_count INTEGER NOT NULL,
        density_people_m2 REAL,
        image_occupancy REAL NOT NULL,
        cluster_count INTEGER NOT NULL,
        crowd_active INTEGER NOT NULL)""")
    c.execute("CREATE INDEX IF NOT EXISTS crowd_measurements_camera_time "
              "ON crowd_measurements(camera_id, id)")
    c.execute("""CREATE TABLE IF NOT EXISTS camera_configs (
        camera_id TEXT PRIMARY KEY, name TEXT NOT NULL, source TEXT NOT NULL,
        created_at TEXT NOT NULL)""")

CAMERA_PROCESSES = {}
CAMERA_PROCESS_LOCK = threading.Lock()
CAMERA_LOG_DIR = os.path.join(BASE_DIR, "camera_logs")

def camera_source_label(source):
    if source.isdigit():
        return f"Webcam index {source}"
    if source.lower().startswith(("rtsp://", "rtmp://", "http://", "https://")):
        try:
            parsed = urlsplit(source)
            host = parsed.hostname or "camera stream"
            return f"{parsed.scheme.upper()} stream · {host}"
        except ValueError:
            return "Camera stream"
    return os.path.basename(source.rstrip("/\\")) or "Video source"

def stop_camera_process(camera_id):
    with CAMERA_PROCESS_LOCK:
        record = CAMERA_PROCESSES.pop(camera_id, None)
    if not record:
        return False
    process, log_handle = record
    if process.poll() is None:
        process.terminate()
        try:
            process.wait(timeout=8)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait(timeout=3)
    try:
        log_handle.close()
    except Exception:
        pass
    return True

def backup_files():
    if not os.path.isdir(BACKUP_DIR):
        return []
    return sorted(
        os.path.join(BACKUP_DIR, name)
        for name in os.listdir(BACKUP_DIR)
        if name.startswith("visionguard_") and name.endswith(".zip")
        and os.path.isfile(os.path.join(BACKUP_DIR, name)))

def create_backup():
    """Atomically archive the SQLite database, event snapshots, and event clips."""
    os.makedirs(BACKUP_DIR, exist_ok=True)
    stamp = datetime.now().strftime("%Y-%m-%d_%H-%M-%S_%f")
    target = os.path.join(BACKUP_DIR, f"visionguard_{stamp}.zip")
    temp_db = os.path.join(BACKUP_DIR, f".visionguard_{stamp}.sqlite3.tmp")
    temp_zip = target + ".tmp"
    source = destination = None
    try:
        source = sqlite3.connect(DB, timeout=10)
        destination = sqlite3.connect(temp_db, timeout=10)
        source.backup(destination)
        destination.close()
        destination = None
        source.close()
        source = None

        with zipfile.ZipFile(temp_zip, "w", compression=zipfile.ZIP_DEFLATED) as archive:
            archive.write(temp_db, arcname="visionguard.db")
            if os.path.isdir(SNAP_DIR):
                for root, _, names in os.walk(SNAP_DIR):
                    for name in names:
                        full_path = os.path.join(root, name)
                        relative = os.path.relpath(full_path, BASE_DIR)
                        archive.write(full_path, arcname=relative)
            if os.path.isdir(CLIP_DIR):
                for root, _, names in os.walk(CLIP_DIR):
                    for name in names:
                        if name.startswith(".") or not name.lower().endswith(".mp4"):
                            continue
                        full_path = os.path.join(root, name)
                        relative = os.path.relpath(full_path, BASE_DIR)
                        archive.write(full_path, arcname=relative)
        os.replace(temp_zip, target)

        cutoff = datetime.now() - timedelta(days=BACKUP_RETENTION_DAYS)
        for path in backup_files():
            modified = datetime.fromtimestamp(os.path.getmtime(path))
            if modified < cutoff:
                os.remove(path)
        return target
    finally:
        if source is not None:
            source.close()
        if destination is not None:
            destination.close()
        for path in (temp_db, temp_zip):
            if os.path.exists(path):
                os.remove(path)

def backup_worker():
    while True:
        time.sleep(24 * 60 * 60)
        try:
            path = create_backup()
            print(f"Database backup ready: {os.path.basename(path)}")
        except Exception as exc:
            print(f"WARNING: database backup failed ({type(exc).__name__}: {exc})")

@app.get("/backup/status")
def backup_status():
    files = backup_files()
    latest = os.path.basename(files[-1]) if files else None
    return jsonify({"retention_days": BACKUP_RETENTION_DAYS,
                    "backup_count": len(files), "latest_backup": latest})

@app.after_request
def allow_cors(resp):                      # lets Flutter web / other devices call the API
    resp.headers["Access-Control-Allow-Origin"] = "*"
    resp.headers["Access-Control-Allow-Methods"] = "GET, POST, PATCH, DELETE, OPTIONS"
    resp.headers["Access-Control-Allow-Headers"] = "Content-Type"
    return resp

def row_to_dict(row):
    d = dict(row)
    snap = d.pop("snapshot")
    clip = d.pop("clip", None)
    d["snapshot_url"] = f"{request.host_url}snapshots/{snap}" if snap else None
    d["clip_url"] = f"{request.host_url}clips/{clip}" if clip else None
    return d

@app.post("/event")
def add_event():
    # JSON body, or multipart with 'event' (JSON string) + 'snapshot' (jpg file)
    ev = request.get_json() if request.is_json else json.loads(request.form["event"])
    if "type" not in ev:
        return jsonify({"error": "type is required"}), 400
    eid = "evt_" + uuid.uuid4().hex[:8]
    snap = None
    f = request.files.get("snapshot")
    if f:
        snap = eid + ".jpg"
        f.save(os.path.join(SNAP_DIR, snap))
    event_timestamp = ev.get("timestamp") or datetime.now().isoformat(timespec="seconds")
    event_record = {**ev, "id": eid, "status": "new", "timestamp": event_timestamp}
    with db() as c:
        c.execute("""INSERT INTO events
            (id, type, detail, camera_id, track_id, severity, status, timestamp, snapshot, clip)
            VALUES (?,?,?,?,?,?,?,?,?,NULL)""", (
            eid, ev["type"], ev.get("detail"), ev.get("camera_id", "cam1"),
            ev.get("track_id"), ev.get("severity", "medium"), "new",
            event_timestamp, snap))
    mirror_event(event_record)
    queue_event_clip(eid, ev.get("camera_id", "cam1"))
    return jsonify({"id": eid}), 201

@app.get("/events")
def list_events():
    q, args = "SELECT * FROM events WHERE 1=1", []
    for col in ("type", "status", "camera_id"):
        if request.args.get(col):
            q += f" AND {col}=?"; args.append(request.args[col])
    q += " ORDER BY timestamp DESC, rowid DESC LIMIT ?"
    args.append(int(request.args.get("limit", 50)))
    with db() as c:
        return jsonify([row_to_dict(r) for r in c.execute(q, args)])

@app.get("/events/<eid>")
def get_event(eid):
    with db() as c:
        row = c.execute("SELECT * FROM events WHERE id=?", (eid,)).fetchone()
    return (jsonify(row_to_dict(row)), 200) if row else (jsonify({"error": "not found"}), 404)

@app.patch("/events/<eid>/ack")
def ack_event(eid):
    with db() as c:
        n = c.execute("UPDATE events SET status='acknowledged' WHERE id=?", (eid,)).rowcount
    if n:
        update_event_status(eid, "acknowledged")
    return (jsonify({"id": eid, "status": "acknowledged"}), 200) if n else (jsonify({"error": "not found"}), 404)

@app.get("/stats")
def stats():
    today = datetime.now().strftime("%Y-%m-%d")
    with db() as c:
        rows = c.execute("SELECT type, COUNT(*) n FROM events WHERE timestamp LIKE ? GROUP BY type", (today + "%",))
        by_type = {r["type"]: r["n"] for r in rows}
        new = c.execute("SELECT COUNT(*) FROM events WHERE status='new'").fetchone()[0]
    return jsonify({"today_by_type": by_type, "unacknowledged": new})

@app.post("/crowd/measurement")
def add_crowd_measurement():
    payload = request.get_json(silent=True)
    if not isinstance(payload, dict):
        return jsonify({"error": "JSON body is required"}), 400
    try:
        camera_id = str(payload.get("camera_id", "cam1"))[:80]
        people_count = int(payload["people_count"])
        occupancy = float(payload["image_occupancy"])
        cluster_count = int(payload.get("cluster_count", 0))
        video_time = float(payload.get("video_time", 0.0))
        density = payload.get("density_people_m2")
        density = None if density is None else float(density)
        crowd_active = 1 if bool(payload.get("crowd_active", False)) else 0
        if people_count < 0 or cluster_count < 0 or not 0.0 <= occupancy <= 1.0:
            raise ValueError("measurement is outside its allowed range")
        if density is not None and density < 0:
            raise ValueError("density cannot be negative")
    except (KeyError, TypeError, ValueError) as exc:
        return jsonify({"error": f"invalid crowd measurement: {exc}"}), 400

    timestamp = datetime.now().isoformat(timespec="seconds")
    with db() as c:
        cursor = c.execute("""INSERT INTO crowd_measurements
            (camera_id, timestamp, video_time, people_count, density_people_m2,
             image_occupancy, cluster_count, crowd_active)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)""",
            (camera_id, timestamp, video_time, people_count, density,
             occupancy, cluster_count, crowd_active))
        measurement_id = cursor.lastrowid
    return jsonify({"id": measurement_id, "timestamp": timestamp}), 201

@app.get("/crowd/measurements")
def list_crowd_measurements():
    limit = min(1000, max(1, int(request.args.get("limit", 200))))
    camera_id = request.args.get("camera_id")
    query = "SELECT * FROM crowd_measurements"
    args = []
    if camera_id:
        query += " WHERE camera_id=?"
        args.append(camera_id)
    query += " ORDER BY id DESC LIMIT ?"
    args.append(limit)
    with db() as c:
        rows = [dict(row) for row in c.execute(query, args)]
    rows.reverse()
    for row in rows:
        row["crowd_active"] = bool(row["crowd_active"])
    return jsonify(rows)

@app.get("/coverage/config")
def coverage_config():
    """Return calibrated CITIC camera footprints and floor-plan scale for the map UI."""
    room_map_path = os.path.join(MAP_CONFIG_DIR, "room_map.json")
    if not os.path.isfile(room_map_path):
        return jsonify({"error": "floor map configuration is unavailable"}), 404

    with open(room_map_path, encoding="utf-8") as f:
        room_map = json.load(f)
    image = room_map.get("image", {})
    cameras = []
    for filename in sorted(os.listdir(MAP_CONFIG_DIR)):
        if not filename.startswith("Node") or not filename.endswith(".json"):
            continue
        with open(os.path.join(MAP_CONFIG_DIR, filename), encoding="utf-8") as f:
            node = json.load(f)
        polygon = node.get("visibility_polygon")
        position = node.get("position")
        if polygon and position:
            cameras.append({"name": node.get("name", filename[4:-5]),
                            "position": position[:2], "polygon": polygon})

    width_px = int(image.get("width", 765))
    height_px = int(image.get("height", 405))
    pix_per_m = float(image.get("pix_per_m", 25))
    return jsonify({
        "image_url": f"{request.host_url.rstrip('/')}/coverage/floorplan.png",
        "image_width": width_px,
        "image_height": height_px,
        "width_m": width_px / pix_per_m,
        "height_m": height_px / pix_per_m,
        "pix_per_m": pix_per_m,
        "normal_y_axis": bool(image.get("normal_y_axis", True)),
        "cameras": cameras,
    })

@app.get("/coverage/floorplan.png")
def coverage_floorplan():
    """Serve the floor plan image used by the coverage map."""
    room_map_path = os.path.join(MAP_CONFIG_DIR, "room_map.json")
    if not os.path.isfile(room_map_path):
        return jsonify({"error": "floor map configuration is unavailable"}), 404
    with open(room_map_path, encoding="utf-8") as f:
        image_name = json.load(f).get("image", {}).get("file", "citic_map_765x405_cps.png")
    return send_from_directory(MAP_CONFIG_DIR, image_name, mimetype="image/png")


# ---------------- live video (one latest frame per camera) ----------------
LIVE = {}
LIVE_LOCK = threading.Lock()
FEED_TIMEOUT = 10          # seconds without frames = feed lost

def store_frame(camera_id):
    jpg = request.get_data()
    with LIVE_LOCK:
        state = LIVE.setdefault(camera_id, {
            "jpg": None, "t": 0.0, "lost_reported": False,
            "frames": deque(maxlen=120),
        })
        state.update({"jpg": jpg, "t": time.time(), "lost_reported": False, "stopped": False})
        state.setdefault("frames", deque(maxlen=120)).append((time.monotonic(), jpg))
    return "", 204

@app.post("/frame")
def push_default_frame():
    return store_frame(request.args.get("camera_id", "cam1"))

@app.post("/frame/<camera_id>")
def push_camera_frame(camera_id):
    return store_frame(camera_id)

@app.post("/camera/stop/<camera_id>")
def stop_camera(camera_id):
    """Mark an intentionally stopped video/process offline without a feed-loss alert."""
    with LIVE_LOCK:
        state = LIVE.setdefault(camera_id, {"jpg": None, "t": 0.0, "lost_reported": True})
        state.update({"jpg": None, "t": 0.0, "lost_reported": True, "stopped": True})
    return jsonify({"camera_id": camera_id, "online": False}), 200

def live_response(camera_id):
    with LIVE_LOCK:
        state = LIVE.get(camera_id)
        jpg = state["jpg"] if state else None
    if not jpg:
        return jsonify({"error": "no frame yet", "camera_id": camera_id}), 404
    resp = Response(jpg, mimetype="image/jpeg")
    resp.headers["Cache-Control"] = "no-store"
    return resp

@app.get("/live.jpg")
def live_default_jpg():
    return live_response("cam1")

@app.get("/live/<camera_id>.jpg")
def live_camera_jpg(camera_id):
    return live_response(camera_id)

def camera_state(camera_id):
    with LIVE_LOCK:
        state = LIVE.get(camera_id)
        age = time.time() - state["t"] if state and state["t"] else None
    return {"camera_id": camera_id,
            "online": age is not None and age < FEED_TIMEOUT,
            "last_frame_age": round(age, 1) if age is not None else None,
            "stopped": bool(state and state.get("stopped", False))}

def queue_event_clip(event_id, camera_id):
    triggered = time.monotonic()
    with LIVE_LOCK:
        state = LIVE.get(camera_id) or {}
        history = list(state.get("frames", ()))
    pre_roll = [(stamp, jpg) for stamp, jpg in history
                if triggered - CLIP_PRE_SECONDS <= stamp <= triggered]
    CLIP_JOBS.put((event_id, camera_id, triggered, pre_roll))

def write_event_clip(event_id, camera_id, triggered, pre_roll):
    frames = {stamp: jpg for stamp, jpg in pre_roll}
    deadline = triggered + CLIP_POST_SECONDS
    while time.monotonic() < deadline:
        with LIVE_LOCK:
            state = LIVE.get(camera_id) or {}
            history = list(state.get("frames", ()))
        for stamp, jpg in history:
            if triggered <= stamp <= deadline:
                frames[stamp] = jpg
        time.sleep(0.15)

    with LIVE_LOCK:
        state = LIVE.get(camera_id) or {}
        history = list(state.get("frames", ()))
    for stamp, jpg in history:
        if triggered <= stamp <= deadline:
            frames[stamp] = jpg

    decoded = []
    for _, jpg in sorted(frames.items()):
        frame = cv2.imdecode(np.frombuffer(jpg, dtype=np.uint8), cv2.IMREAD_COLOR)
        if frame is not None:
            decoded.append(frame)
    if len(decoded) < 2:
        print(f"WARNING: not enough camera frames to create event clip {event_id}")
        return

    height, width = decoded[0].shape[:2]
    filename = f"{event_id}.mp4"
    final_path = os.path.join(CLIP_DIR, filename)
    temp_path = os.path.join(CLIP_DIR, f".{event_id}.tmp.mp4")
    writer = cv2.VideoWriter(temp_path, cv2.VideoWriter_fourcc(*"mp4v"),
                             CLIP_CAPTURE_FPS, (width, height))
    try:
        try:
            if not writer.isOpened():
                raise RuntimeError("MP4 writer could not be opened")
            for frame in decoded:
                if frame.shape[1] != width or frame.shape[0] != height:
                    frame = cv2.resize(frame, (width, height))
                writer.write(frame)
        finally:
            writer.release()
        if not os.path.isfile(temp_path) or os.path.getsize(temp_path) == 0:
            raise RuntimeError("MP4 writer produced an empty clip")
        os.replace(temp_path, final_path)
    except Exception:
        if os.path.exists(temp_path):
            os.remove(temp_path)
        raise
    with db() as c:
        c.execute("UPDATE events SET clip=? WHERE id=?", (filename, event_id))
    print(f"Event clip ready: {filename} ({len(decoded)} frames)")

def clip_worker():
    while True:
        event_id, camera_id, triggered, pre_roll = CLIP_JOBS.get()
        try:
            write_event_clip(event_id, camera_id, triggered, pre_roll)
        except Exception as exc:
            print(f"WARNING: event clip failed for {event_id} ({type(exc).__name__}: {exc})")
        finally:
            CLIP_JOBS.task_done()

@app.get("/camera/status")
def camera_default_status():
    return jsonify(camera_state("cam1"))

@app.get("/camera/status/<camera_id>")
def camera_named_status(camera_id):
    return jsonify(camera_state(camera_id))

@app.get("/cameras")
def list_cameras():
    with db() as c:
        configured = {row["camera_id"]: dict(row)
                      for row in c.execute("SELECT * FROM camera_configs")}
    with LIVE_LOCK:
        camera_ids = set(LIVE)
    camera_ids.update(configured)
    camera_ids.add("cam1")
    result = []
    for camera_id in sorted(camera_ids):
        row = camera_state(camera_id)
        config = configured.get(camera_id)
        row.update({"name": config["name"] if config else camera_id,
                    "source_label": camera_source_label(config["source"]) if config else None,
                    "configured": config is not None})
        with CAMERA_PROCESS_LOCK:
            process_record = CAMERA_PROCESSES.get(camera_id)
            row["processing"] = bool(process_record and process_record[0].poll() is None)
        result.append(row)
    return jsonify(result)

@app.post("/cameras")
def add_camera():
    payload = request.get_json(silent=True)
    if not isinstance(payload, dict):
        return jsonify({"error": "JSON body is required"}), 400
    camera_id = str(payload.get("camera_id", "")).strip()
    name = str(payload.get("name", "")).strip()
    source = str(payload.get("source", "")).strip()
    if not re.fullmatch(r"[A-Za-z0-9_-]{1,40}", camera_id):
        return jsonify({"error": "Camera ID may contain only letters, numbers, _ and - (up to 40 characters)."}), 400
    if not name or len(name) > 80:
        return jsonify({"error": "Camera name is required and must be 80 characters or fewer."}), 400
    if not source or len(source) > 1000:
        return jsonify({"error": "Camera source is required and must be 1000 characters or fewer."}), 400
    timestamp = datetime.now().isoformat(timespec="seconds")
    try:
        with db() as c:
            c.execute("INSERT INTO camera_configs(camera_id, name, source, created_at) VALUES (?, ?, ?, ?)",
                      (camera_id, name, source, timestamp))
    except sqlite3.IntegrityError:
        return jsonify({"error": f"Camera ID '{camera_id}' already exists."}), 409
    return jsonify({"camera_id": camera_id, "name": name,
                    "created_at": timestamp, "configured": True, "online": False}), 201

@app.post("/cameras/<camera_id>/start")
def start_camera_process(camera_id):
    with db() as c:
        camera = c.execute("SELECT * FROM camera_configs WHERE camera_id=?", (camera_id,)).fetchone()
    if not camera:
        return jsonify({"error": "Camera is not configured yet."}), 404
    with CAMERA_PROCESS_LOCK:
        current = CAMERA_PROCESSES.get(camera_id)
        if current and current[0].poll() is None:
            return jsonify({"camera_id": camera_id, "processing": True, "already_running": True}), 200
        if current:
            CAMERA_PROCESSES.pop(camera_id, None)
            try:
                current[1].close()
            except Exception:
                pass
    os.makedirs(CAMERA_LOG_DIR, exist_ok=True)
    log_path = os.path.join(CAMERA_LOG_DIR, f"{camera_id}.log")
    log_handle = open(log_path, "a", encoding="utf-8", errors="replace")
    try:
        process = subprocess.Popen(
            [sys.executable, os.path.join(BASE_DIR, "visionguard.py"), camera["source"], camera_id],
            cwd=BASE_DIR, stdout=log_handle, stderr=subprocess.STDOUT,
            creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    except Exception as exc:
        log_handle.close()
        return jsonify({"error": f"Could not start camera processing: {exc}"}), 500
    with CAMERA_PROCESS_LOCK:
        CAMERA_PROCESSES[camera_id] = (process, log_handle)
    return jsonify({"camera_id": camera_id, "processing": True, "pid": process.pid}), 202

@app.post("/cameras/<camera_id>/stop")
def stop_camera_processing(camera_id):
    stopped = stop_camera_process(camera_id)
    with LIVE_LOCK:
        state = LIVE.setdefault(camera_id, {"jpg": None, "t": 0.0, "lost_reported": True})
        state.update({"jpg": None, "t": 0.0, "lost_reported": True, "stopped": True})
    return jsonify({"camera_id": camera_id, "processing": False, "stopped": stopped}), 200

@app.delete("/cameras/<camera_id>")
def delete_camera(camera_id):
    stop_camera_process(camera_id)
    with db() as c:
        changed = c.execute("DELETE FROM camera_configs WHERE camera_id=?", (camera_id,)).rowcount
    return (jsonify({"camera_id": camera_id, "deleted": True}), 200) if changed else (jsonify({"error": "Camera not found"}), 404)

@app.post("/track/associate")
def associate_tracks():
    payload = request.get_json(silent=True)
    if not isinstance(payload, dict) or not isinstance(payload.get("observations", []), list):
        return jsonify({"error": "JSON observations list is required"}), 400
    try:
        return jsonify({"global_ids": cross_camera.associate(payload)})
    except (KeyError, TypeError, ValueError) as exc:
        return jsonify({"error": f"invalid tracking payload: {exc}"}), 400

def insert_event(ev):
    eid = "evt_" + uuid.uuid4().hex[:8]
    event_timestamp = ev.get("timestamp") or datetime.now().isoformat(timespec="seconds")
    event_record = {**ev, "id": eid, "status": "new", "timestamp": event_timestamp}
    with db() as c:
        c.execute("""INSERT INTO events
            (id, type, detail, camera_id, track_id, severity, status, timestamp, snapshot, clip)
            VALUES (?,?,?,?,?,?,?,?,NULL,NULL)""", (
            eid, ev["type"], ev.get("detail"), ev.get("camera_id", "cam1"),
            ev.get("track_id"), ev.get("severity", "medium"), "new",
            event_timestamp))
    mirror_event(event_record)
    queue_event_clip(eid, ev.get("camera_id", "cam1"))
    return eid

def watchdog():
    # video feed loss: frames were arriving and then stopped
    while True:
        time.sleep(2)
        lost = []
        now = time.time()
        with LIVE_LOCK:
            for camera_id, state in LIVE.items():
                if state["t"] and not state["lost_reported"] and now - state["t"] > FEED_TIMEOUT:
                    state["lost_reported"] = True
                    lost.append(camera_id)
        for camera_id in lost:
            insert_event({"type": "camera_health", "detail": "feed_lost",
                          "camera_id": camera_id, "severity": "high"})

threading.Thread(target=watchdog, daemon=True).start()

@app.get("/snapshots/<name>")
def snapshot(name):
    return send_from_directory(SNAP_DIR, name)

@app.get("/clips/<name>")
def event_clip(name):
    return send_from_directory(CLIP_DIR, name, mimetype="video/mp4")

if __name__ == "__main__":
    try:
        path = create_backup()
        print(f"Startup database backup ready: {os.path.basename(path)}")
    except Exception as exc:
        print(f"WARNING: startup database backup failed ({type(exc).__name__}: {exc})")
    threading.Thread(target=clip_worker, daemon=True).start()
    threading.Thread(target=backup_worker, daemon=True).start()
    app.run(host="0.0.0.0", port=5000)      # 0.0.0.0 so a phone on the same Wi-Fi can reach it
