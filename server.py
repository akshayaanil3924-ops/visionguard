import json, os, sqlite3, threading, time, uuid
from datetime import datetime
from flask import Flask, request, jsonify, send_from_directory, Response
from cross_camera import CrossCameraAssociator

app = Flask(__name__)
cross_camera = CrossCameraAssociator()
DB = "visionguard.db"
SNAP_DIR = "snapshots"
os.makedirs(SNAP_DIR, exist_ok=True)

def db():
    conn = sqlite3.connect(DB)
    conn.row_factory = sqlite3.Row
    return conn

with db() as c:
    c.execute("""CREATE TABLE IF NOT EXISTS events (
        id TEXT PRIMARY KEY, type TEXT, detail TEXT, camera_id TEXT,
        track_id INTEGER, severity TEXT, status TEXT, timestamp TEXT, snapshot TEXT)""")

@app.after_request
def allow_cors(resp):                      # lets Flutter web / other devices call the API
    resp.headers["Access-Control-Allow-Origin"] = "*"
    resp.headers["Access-Control-Allow-Methods"] = "GET, POST, PATCH, OPTIONS"
    resp.headers["Access-Control-Allow-Headers"] = "Content-Type"
    return resp

def row_to_dict(row):
    d = dict(row)
    snap = d.pop("snapshot")
    d["snapshot_url"] = f"{request.host_url}snapshots/{snap}" if snap else None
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
    with db() as c:
        c.execute("INSERT INTO events VALUES (?,?,?,?,?,?,?,?,?)", (
            eid, ev["type"], ev.get("detail"), ev.get("camera_id", "cam1"),
            ev.get("track_id"), ev.get("severity", "medium"), "new",
            ev.get("timestamp") or datetime.now().isoformat(timespec="seconds"), snap))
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
    return (jsonify({"id": eid, "status": "acknowledged"}), 200) if n else (jsonify({"error": "not found"}), 404)

@app.get("/stats")
def stats():
    today = datetime.now().strftime("%Y-%m-%d")
    with db() as c:
        rows = c.execute("SELECT type, COUNT(*) n FROM events WHERE timestamp LIKE ? GROUP BY type", (today + "%",))
        by_type = {r["type"]: r["n"] for r in rows}
        new = c.execute("SELECT COUNT(*) FROM events WHERE status='new'").fetchone()[0]
    return jsonify({"today_by_type": by_type, "unacknowledged": new})


# ---------------- live video (one latest frame per camera) ----------------
LIVE = {}
LIVE_LOCK = threading.Lock()
FEED_TIMEOUT = 10          # seconds without frames = feed lost

def store_frame(camera_id):
    jpg = request.get_data()
    with LIVE_LOCK:
        state = LIVE.setdefault(camera_id, {"jpg": None, "t": 0.0, "lost_reported": False})
        state.update({"jpg": jpg, "t": time.time(), "lost_reported": False})
    return "", 204

@app.post("/frame")
def push_default_frame():
    return store_frame(request.args.get("camera_id", "cam1"))

@app.post("/frame/<camera_id>")
def push_camera_frame(camera_id):
    return store_frame(camera_id)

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
            "last_frame_age": round(age, 1) if age is not None else None}

@app.get("/camera/status")
def camera_default_status():
    return jsonify(camera_state("cam1"))

@app.get("/camera/status/<camera_id>")
def camera_named_status(camera_id):
    return jsonify(camera_state(camera_id))

@app.get("/cameras")
def list_cameras():
    with LIVE_LOCK:
        camera_ids = sorted(set(LIVE) | {"cam1"})
    return jsonify([camera_state(camera_id) for camera_id in camera_ids])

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
    with db() as c:
        c.execute("INSERT INTO events VALUES (?,?,?,?,?,?,?,?,?)", (
            eid, ev["type"], ev.get("detail"), ev.get("camera_id", "cam1"),
            ev.get("track_id"), ev.get("severity", "medium"), "new",
            ev.get("timestamp") or datetime.now().isoformat(timespec="seconds"), None))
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

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)      # 0.0.0.0 so a phone on the same Wi-Fi can reach it
