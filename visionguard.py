import cv2, json, os, sys, threading
import numpy as np
import requests
from datetime import datetime
from ultralytics import YOLO

# Usage: python visionguard.py videos/01.avi
# Presentation day: python visionguard.py "rtsp://user:pass@IP:554/stream"
SOURCE = sys.argv[1] if len(sys.argv) > 1 else "videos/01.avi"
name = os.path.splitext(os.path.basename(SOURCE))[0] if os.path.exists(SOURCE) else "live"
ZONE_FILE = f"zone_{name}.json"          # restricted zone
BLIND_FILE = f"blind_{name}.json"        # blind spot
EVENT_FILE = "events.jsonl"
SERVER_URL = "http://127.0.0.1:5000/event"   # set to None to disable sending
CAMERA_ID = "cam1"

# blind spot
DISAPPEAR_SECONDS = 5      # use 30-60 for real use
MARGIN_PX = 40
# camera health
DARK_LEVEL = 20
COVERED_RATIO = 0.2
BLUR_RATIO = 0.5
FROZEN_DIFF = 0.05          # a truly frozen feed gives ~0; live footage is higher
HOLD_SECONDS = 2
FROZEN_SECONDS = 3
BASELINE_SECONDS = 3

ORANGE, RED, GREEN, WHITE = (0, 165, 255), (0, 0, 255), (0, 200, 0), (255, 255, 255)

model = YOLO("yolov8s.pt")
cap = cv2.VideoCapture(SOURCE)
ok, first = cap.read()
if not ok:
    raise SystemExit("Cannot open video - check SOURCE")
fps = cap.get(cv2.CAP_PROP_FPS) or 25

# ---------------- zone definition ----------------
def pick_zone(frame, title, color):
    pts = []
    def on_click(event, x, y, flags, param):
        if event == cv2.EVENT_LBUTTONDOWN:
            pts.append([x, y])
    cv2.namedWindow(title)
    cv2.setMouseCallback(title, on_click)
    while True:
        img = frame.copy()
        for p in pts:
            cv2.circle(img, tuple(p), 4, color, -1)
        if len(pts) > 1:
            cv2.polylines(img, [np.array(pts)], True, color, 2)
        cv2.putText(img, f"{title}: click corners | ENTER done | R reset | S skip", (10, 25),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.6, WHITE, 2)
        cv2.imshow(title, img)
        k = cv2.waitKey(20) & 0xFF
        if k == 13 and len(pts) >= 3:
            break
        if k == ord("r"):
            pts.clear()
        if k == ord("s"):
            pts = []
            break
    cv2.destroyWindow(title)
    return pts

def load_or_pick(path, title, color):
    if os.path.exists(path):
        pts = json.load(open(path))
    else:
        pts = pick_zone(first, title, color)
        json.dump(pts, open(path, "w"))
    return np.array(pts, dtype=np.int32) if len(pts) >= 3 else None

zone_poly = load_or_pick(ZONE_FILE, "Restricted zone", RED)
blind_poly = load_or_pick(BLIND_FILE, "Blind spot", ORANGE)

# ---------------- events ----------------
log = open(EVENT_FILE, "a")
warned = False

def _post(ev, jpg):
    global warned
    try:
        requests.post(SERVER_URL, data={"event": json.dumps(ev)},
                      files={"snapshot": ("snap.jpg", jpg, "image/jpeg")}, timeout=5)
    except Exception:
        if not warned:
            warned = True
            print("WARNING: server not reachable - events are only saved to events.jsonl")

def emit(ev, frame):
    ev.update({"camera_id": CAMERA_ID, "status": "new",
               "timestamp": datetime.now().isoformat(timespec="seconds")})
    log.write(json.dumps(ev) + "\n"); log.flush()
    print("ALERT:", ev)
    if SERVER_URL:
        ok_, buf = cv2.imencode(".jpg", frame, [cv2.IMWRITE_JPEG_QUALITY, 80])
        if ok_:
            threading.Thread(target=_post, args=(ev, buf.tobytes()), daemon=True).start()

# ---------------- detection ----------------
def detect(frame):
    r = model.track(frame, classes=[0], conf=0.2, imgsz=800,
                    tracker="bytetrack_custom.yaml", persist=True, verbose=False)[0]
    if r.boxes.id is None:
        return []
    out = []
    for box, tid in zip(r.boxes.xyxy.cpu().numpy(), r.boxes.id.int().cpu().tolist()):
        x1, y1, x2, y2 = map(int, box)
        out.append((tid, x1, y1, x2, y2))
    return out

# ---------------- main loop ----------------
cap.release()
cap = cv2.VideoCapture(SOURCE)

EVENT_TYPE = {"dark": "camera_tamper", "covered": "camera_tamper",
              "frozen": "camera_health", "blurred": "camera_health"}
NEED = {"dark": HOLD_SECONDS, "covered": HOLD_SECONDS,
        "blurred": HOLD_SECONDS, "frozen": FROZEN_SECONDS}

prev_gray, baseline_vals, baseline = None, [], None
began, health_active = {}, set()
inside_ids = set()              # people currently in the restricted zone
last_seen, blind_alerted = {}, set()
frame_idx = 0                   # every frame
eff_idx = 0                     # only frames where the camera was healthy (blind-spot clock)

while True:
    ok, frame = cap.read()
    if not ok:
        break
    frame_idx += 1
    pending, hud = [], []

    # ---- camera health ----
    small = cv2.resize(frame, (320, int(frame.shape[0] * 320 / frame.shape[1])))
    gray = cv2.cvtColor(small, cv2.COLOR_BGR2GRAY)
    brightness = float(gray.mean())
    sharp = float(cv2.Laplacian(gray, cv2.CV_64F).var())
    diff = float(cv2.absdiff(gray, prev_gray).mean()) if prev_gray is not None else 99.0
    prev_gray = gray
    if baseline is None:
        if brightness > DARK_LEVEL:
            baseline_vals.append(sharp)
        if frame_idx >= BASELINE_SECONDS * fps and baseline_vals:
            baseline = max(float(np.mean(baseline_vals)), 1.0)
    conds = set()
    if baseline is not None:
        if brightness < DARK_LEVEL:
            conds.add("dark")
        elif sharp < COVERED_RATIO * baseline:
            conds.add("covered")
        elif sharp < BLUR_RATIO * baseline:
            conds.add("blurred")
        elif diff < FROZEN_DIFF:
            conds.add("frozen")
    for c in ("dark", "covered", "blurred", "frozen"):
        if c in conds:
            began.setdefault(c, frame_idx)
            if c not in health_active and (frame_idx - began[c]) / fps >= NEED[c]:
                pending.append({"type": EVENT_TYPE[c], "detail": c,
                                "severity": "high" if EVENT_TYPE[c] == "camera_tamper" else "medium"})
                health_active.add(c)
        else:
            began.pop(c, None)
            health_active.discard(c)

    if baseline is None:
        hud.append(("Calibrating camera...", WHITE))

    pause = conds & {"dark", "covered", "blurred"}
    if pause:
        # picture is unusable: skip people logic and pause the blind-spot clock
        hud.append(("CAMERA PROBLEM: " + ", ".join(sorted(pause)).upper(), RED))
    else:
        eff_idx += 1
        people = detect(frame)
        seen_now = set()
        current_inside = set()
        for tid, x1, y1, x2, y2 in people:
            foot = (int((x1 + x2) / 2), y2)
            in_zone = zone_poly is not None and cv2.pointPolygonTest(zone_poly, foot, False) >= 0
            near_blind = blind_poly is not None and cv2.pointPolygonTest(blind_poly, foot, True) >= -MARGIN_PX
            seen_now.add(tid)
            last_seen[tid] = {"frame": eff_idx, "near_blind": near_blind}
            blind_alerted.discard(tid)
            color = RED if in_zone else (ORANGE if near_blind else GREEN)
            cv2.rectangle(frame, (x1, y1), (x2, y2), color, 2)
            cv2.putText(frame, f"ID {tid}", (x1, y1 - 6), cv2.FONT_HERSHEY_SIMPLEX, 0.6, color, 2)
            if in_zone:
                current_inside.add(tid)
                if tid not in inside_ids:
                    pending.append({"type": "restricted_zone", "track_id": tid, "severity": "high"})
        inside_ids = current_inside
        if current_inside:
            hud.append(("ALERT: RESTRICTED ZONE", RED))

        # ---- blind-spot disappearance ----
        for tid, info in list(last_seen.items()):
            if tid in seen_now:
                continue
            gone_s = (eff_idx - info["frame"]) / fps
            if info["near_blind"]:
                if tid not in blind_alerted:
                    if gone_s >= DISAPPEAR_SECONDS:
                        pending.append({"type": "blind_spot", "track_id": tid, "severity": "high",
                                        "detail": f"missing {gone_s:.0f}s"})
                        blind_alerted.add(tid)
                    else:
                        hud.append((f"ID {tid} missing {gone_s:.0f}s", ORANGE))
            elif gone_s > DISAPPEAR_SECONDS:
                del last_seen[tid]
        for tid in blind_alerted:
            hud.append((f"ALERT: ID {tid} DISAPPEARED IN BLIND SPOT", RED))

    if health_active:
        hud.append(("CAMERA ALERT: " + ", ".join(sorted(health_active)).upper(), RED))
    if not hud:
        hud.append(("Camera OK", GREEN))

    # ---- draw, send events, show ----
    if zone_poly is not None:
        cv2.polylines(frame, [zone_poly], True, RED, 2)
    if blind_poly is not None:
        cv2.polylines(frame, [blind_poly], True, ORANGE, 2)
    for i, (text, col) in enumerate(hud):
        cv2.putText(frame, text, (10, 30 + 30 * i), cv2.FONT_HERSHEY_SIMPLEX, 0.8, col, 2)
    if frame.shape[1] > 960:
        frame = cv2.resize(frame, (960, int(frame.shape[0] * 960 / frame.shape[1])))
    for ev in pending:
        emit(ev, frame)
    cv2.imshow("VisionGuard", frame)
    if cv2.waitKey(1) & 0xFF == ord("q"):
        break

cap.release(); log.close(); cv2.destroyAllWindows()
