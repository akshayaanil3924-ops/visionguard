import json, os, sqlite3, uuid
from datetime import datetime
from flask import Flask, request, jsonify, send_from_directory

app = Flask(__name__)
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

@app.get("/snapshots/<name>")
def snapshot(name):
    return send_from_directory(SNAP_DIR, name)

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)      # 0.0.0.0 so a phone on the same Wi-Fi can reach it