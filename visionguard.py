import cv2, json, math, os, sys, threading, time
import re
import tempfile
import numpy as np
import requests
from pathlib import Path
from datetime import datetime
from ultralytics import YOLO
from id_stitcher import IdStitcher
from camera_geometry import CameraProjector

# Usage: python visionguard.py videos/01.avi cam1
#        python visionguard.py videos/camera2.avi cam2
# Presentation day: python visionguard.py "rtsp://user:pass@IP:554/stream" cam1
SOURCE = sys.argv[1] if len(sys.argv) > 1 else "videos/01.avi"
EVENT_FILE = "events.jsonl"
SERVER_URL = "http://127.0.0.1:5000/event"   # set to None to disable sending
CAMERA_ID = sys.argv[2] if len(sys.argv) > 2 else "cam1"
name = os.path.splitext(os.path.basename(SOURCE))[0] if os.path.exists(SOURCE) else "live"
camera_suffix = name if CAMERA_ID == "cam1" else f"{name}_{CAMERA_ID}"
ZONE_FILE = f"zone_{camera_suffix}.json"       # restricted zone
BLIND_FILE = f"blind_{camera_suffix}.json"     # blind spot
FRAME_URL = f"{SERVER_URL.rsplit('/', 1)[0]}/frame/{CAMERA_ID}" if SERVER_URL else None
TRACK_URL = f"{SERVER_URL.rsplit('/', 1)[0]}/track/associate" if SERVER_URL else None
CROWD_URL = f"{SERVER_URL.rsplit('/', 1)[0]}/crowd/measurement" if SERVER_URL else None
CROSS_CAMERA_ENABLED = os.environ.get("VG_CROSS_CAMERA", "0").lower() in {"1", "true", "yes"}
CAMERA_NAME = Path(SOURCE).stem if os.path.isfile(SOURCE) else CAMERA_ID
SEQUENCE_ID = Path(SOURCE).parent.name if os.path.isfile(SOURCE) else "live"
SESSION_ID = os.environ.get("VG_SESSION_ID", "default")
PROJECTOR = CameraProjector(CAMERA_NAME)
LIVE_FPS = 8               # camera preview cap; AI sampling can remain lower

# blind spot
DISAPPEAR_SECONDS = max(1.0, float(os.environ.get("VG_BLIND_TIMEOUT_SECONDS", "300")))
ID_REAPPEAR_SECONDS = max(
    DISAPPEAR_SECONDS,
    float(os.environ.get("VG_ID_REAPPEAR_SECONDS", "220")),
)
BLIND_MODE = os.environ.get("VG_BLIND_MODE", "edge").strip().lower()
if BLIND_MODE not in {"edge", "polygon"}:
    raise SystemExit("VG_BLIND_MODE must be 'edge' or 'polygon'")
BLIND_EDGES = {edge.strip().lower() for edge in
               os.environ.get("VG_BLIND_EDGES", "bottom").split(",") if edge.strip()}
VALID_BLIND_EDGES = {"top", "bottom", "left", "right"}
if BLIND_MODE == "edge" and (not BLIND_EDGES or not BLIND_EDGES <= VALID_BLIND_EDGES):
    raise SystemExit("VG_BLIND_EDGES must contain top, bottom, left, and/or right")
BLIND_EDGE_MARGIN = min(0.25, max(0.0, float(os.environ.get("VG_BLIND_EDGE_MARGIN", "0"))))
MARGIN_PX = 40  # used only by optional polygon mode
ENABLE_RESTRICTED_ZONE = os.environ.get("VG_RESTRICTED_ZONE", "0").lower() in {"1", "true", "yes"}
ENABLE_CHILD_SAFETY = os.environ.get("VG_CHILD_SAFETY", "0").lower() in {"1", "true", "yes"}
ZONE_EVENT_TYPE = "child_safety" if ENABLE_CHILD_SAFETY else "restricted_zone"
# camera health
DARK_LEVEL = 20
COVERED_RATIO = 0.08          # separate a nearly textureless cover from ordinary defocus
BLUR_RATIO = 0.5
FROZEN_DIFF = 0.05          # a truly frozen feed gives ~0; live footage is higher
HOLD_SECONDS = 2
FROZEN_SECONDS = 3
BASELINE_SECONDS = 3
MOVE_PIXELS = 6            # camera shift (measured on a 320 px wide image) that counts as moved
MOVE_SECONDS = 2
# event flood control: video seconds between two events of the same type (0 = off)
COOLDOWN_SECONDS = {"restricted_zone": 10, "child_safety": 10, "blind_spot": 10, "crowd": 30,
                    "camera_tamper": 60, "camera_health": 60}
# crowd analytics: alert only for a large, spatially close group
CROWD_HOLD_SECONDS = max(0.5, float(os.environ.get("VG_CROWD_HOLD_SECONDS", "3")))
CROWD_CLUSTER_RADIUS_M = max(0.5, float(os.environ.get("VG_CROWD_CLUSTER_RADIUS_M", "2.0")))
CROWD_IMAGE_DISTANCE_HEIGHTS = max(0.5, float(os.environ.get("VG_CROWD_IMAGE_DISTANCE_HEIGHTS", "1.5")))
CROWD_CLUSTER_MIN_COUNT = max(2, int(os.environ.get("VG_CROWD_CLUSTER_MIN_COUNT", "10")))

ORANGE, RED, GREEN, WHITE = (0, 165, 255), (0, 0, 255), (0, 200, 0), (255, 255, 255)

# Tracker used for person IDs. botsort_reid.yaml remembers what people look like, so it keeps
# IDs better after occlusion. Set VG_TRACKER=bytetrack_custom.yaml (or edit here) to compare.
TRACKER_CONFIG = os.environ.get("VG_TRACKER", "botsort_reid.yaml")
FALLBACK_TRACKER = "bytetrack_custom.yaml"      # used automatically if the chosen tracker cannot start
TRACKER_NAME = os.path.splitext(os.path.basename(TRACKER_CONFIG))[0]

# CPU-friendly default. Use yolov8s.pt and a larger imgsz on a GPU machine.
IS_LIVE = SOURCE.lower().startswith(("rtsp://", "rtmp://", "http://", "https://")) or SOURCE.isdigit()

def open_source():
    return cv2.VideoCapture(int(SOURCE) if SOURCE.isdigit() else SOURCE)

def largest_connected_cluster(count, are_neighbours):
    """Largest connected group when each pair passes the supplied proximity rule."""
    if not count:
        return 0
    adjacent = [[] for _ in range(count)]
    for i in range(count):
        for j in range(i + 1, count):
            if are_neighbours(i, j):
                adjacent[i].append(j)
                adjacent[j].append(i)
    visited, largest = set(), 0
    for start in range(count):
        if start in visited:
            continue
        stack, size = [start], 0
        visited.add(start)
        while stack:
            current = stack.pop()
            size += 1
            for neighbour in adjacent[current]:
                if neighbour not in visited:
                    visited.add(neighbour)
                    stack.append(neighbour)
        largest = max(largest, size)
    return largest

def max_local_cluster(points, radius_m):
    """Largest connected cluster of calibrated floor points within radius_m."""
    if not points:
        return 0
    return largest_connected_cluster(
        len(points), lambda i, j: math.dist(points[i], points[j]) <= radius_m)

def max_image_cluster(people, height_factor):
    """Largest connected image-space group, scaled by each person's box height."""
    footpoints = [((x1 + x2) / 2, y2, max(1, y2 - y1))
                  for _, x1, y1, x2, y2 in people]
    return largest_connected_cluster(
        len(footpoints),
        lambda i, j: math.dist(footpoints[i][:2], footpoints[j][:2]) <=
        height_factor * (footpoints[i][2] + footpoints[j][2]) / 2.0)

def report_startup_error(detail):
    """Record a camera setup failure even when the video pipeline never starts."""
    ev = {"type": "camera_health", "detail": detail, "camera_id": CAMERA_ID,
          "severity": "high", "status": "new",
          "timestamp": datetime.now().isoformat(timespec="seconds")}
    with open(EVENT_FILE, "a", encoding="utf-8") as f:
        f.write(json.dumps(ev) + "\n")
    print("ALERT:", ev)
    if SERVER_URL:
        try:
            response = requests.post(SERVER_URL, json=ev, timeout=3)
            response.raise_for_status()
        except requests.RequestException as exc:
            print(f"WARNING: could not send startup camera alert ({type(exc).__name__})")

try:
    model = YOLO("yolov8s.pt")
except Exception as exc:
    report_startup_error(f"model_start_error:{type(exc).__name__}")
    raise SystemExit("VisionGuard model failed to load")

try:
    cap = open_source()
    ok, first = cap.read()
except Exception as exc:
    report_startup_error(f"source_error:{type(exc).__name__}")
    raise SystemExit("Camera source failed while opening")
for _ in range(10):                      # live streams can take a few seconds to start
    if ok or not IS_LIVE:
        break
    time.sleep(1)
    try:
        cap.release()
        cap = open_source()
        ok, first = cap.read()
    except Exception as exc:
        ok = False
        startup_error = f"source_error:{type(exc).__name__}"
if not ok:
    report_startup_error(locals().get("startup_error", "source_unavailable"))
    raise SystemExit("Cannot open video - check SOURCE")
fps = cap.get(cv2.CAP_PROP_FPS) or 25
total_frames = int(cap.get(cv2.CAP_PROP_FRAME_COUNT)) if not IS_LIVE else 0
# The model cannot process every 25-FPS frame on this CPU. For saved demo videos,
# sample at 3 FPS (the dashboard's own update rate) and preserve source timestamps.
VIDEO_SAMPLE_FPS = max(0.5, float(os.environ.get("VG_VIDEO_FPS", "3")))
FRAME_STRIDE = max(1, round(fps / VIDEO_SAMPLE_FPS)) if not IS_LIVE else 1

_runtime_tracker_configs = []

def prepare_tracker_config(path):
    """Keep tracker's lost-frame buffer equivalent when sampling a file video."""
    if IS_LIVE or FRAME_STRIDE <= 1:
        return path
    try:
        with open(path, encoding="utf-8") as f:
            config_text = f.read()
    except OSError:
        return path  # let the normal tracker startup/fallback handle missing files
    match = re.search(r"(?m)^(\s*track_buffer\s*:\s*)(\d+)(\s*(?:#.*)?)$", config_text)
    if not match:
        return path
    scaled_buffer = max(1, round(int(match.group(2)) / FRAME_STRIDE))
    config_text = (config_text[:match.start()] + match.group(1) + str(scaled_buffer) +
                   match.group(3) + config_text[match.end():])
    handle = tempfile.NamedTemporaryFile(
        mode="w", suffix=".yaml", prefix=f"visionguard_{CAMERA_ID}_", delete=False,
        encoding="utf-8")
    with handle:
        handle.write(config_text)
    _runtime_tracker_configs.append(handle.name)
    return handle.name

TRACKER_RUNTIME_CONFIG = prepare_tracker_config(TRACKER_CONFIG)
FALLBACK_RUNTIME_CONFIG = prepare_tracker_config(FALLBACK_TRACKER)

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

zone_enabled = ENABLE_RESTRICTED_ZONE or ENABLE_CHILD_SAFETY
zone_title = "Child safety hazard zone" if ENABLE_CHILD_SAFETY else "Restricted zone"
zone_poly = (load_or_pick(ZONE_FILE, f"{zone_title} - {CAMERA_ID}", RED)
             if zone_enabled else None)
blind_poly = (load_or_pick(BLIND_FILE, f"Blind spot - {CAMERA_ID}", ORANGE)
              if BLIND_MODE == "polygon" else None)

def blind_exit_at(x, y, frame_shape, previous_points):
    """Require both border contact and recent outward movement to classify an exit."""
    h, w = frame_shape[:2]
    margin_x = max(1, int(w * BLIND_EDGE_MARGIN))
    margin_y = max(1, int(h * BLIND_EDGE_MARGIN))
    if BLIND_MODE == "polygon":
        return "marked blind-spot region" if blind_poly is not None and \
            cv2.pointPolygonTest(blind_poly, (x, y), True) >= -MARGIN_PX else None
    if "bottom" in BLIND_EDGES and y >= h - margin_y and any(
            old_y < h - margin_y and y - old_y >= max(2, int(h * 0.01))
            for _, _, old_y in previous_points):
        return "bottom edge"
    if "top" in BLIND_EDGES and y <= margin_y and any(
            old_y > margin_y and old_y - y >= max(2, int(h * 0.01))
            for _, _, old_y in previous_points):
        return "top edge"
    if "left" in BLIND_EDGES and x <= margin_x and any(
            old_x > margin_x and old_x - x >= max(2, int(w * 0.01))
            for _, old_x, _ in previous_points):
        return "left edge"
    if "right" in BLIND_EDGES and x >= w - margin_x and any(
            old_x < w - margin_x and x - old_x >= max(2, int(w * 0.01))
            for _, old_x, _ in previous_points):
        return "right edge"
    return None

def inside_selected_edge_band(x, y, frame_shape):
    """Keep an exit candidate active while the tracked person remains at the border."""
    h, w = frame_shape[:2]
    mx, my = max(1, int(w * BLIND_EDGE_MARGIN)), max(1, int(h * BLIND_EDGE_MARGIN))
    return (("bottom" in BLIND_EDGES and y >= h - my) or
            ("top" in BLIND_EDGES and y <= my) or
            ("left" in BLIND_EDGES and x <= mx) or
            ("right" in BLIND_EDGES and x >= w - mx))

def draw_blind_exit_bands(frame):
    """Show which image boundary bands count as exits in edge mode."""
    if BLIND_MODE != "edge":
        return
    h, w = frame.shape[:2]
    mx, my = max(1, int(w * BLIND_EDGE_MARGIN)), max(1, int(h * BLIND_EDGE_MARGIN))
    if "top" in BLIND_EDGES:
        cv2.line(frame, (0, my), (w, my), ORANGE, 2)
    if "bottom" in BLIND_EDGES:
        cv2.line(frame, (0, h - my), (w - 1, h - my), ORANGE, 2)
    if "left" in BLIND_EDGES:
        cv2.line(frame, (mx, 0), (mx, h), ORANGE, 2)
    if "right" in BLIND_EDGES:
        cv2.line(frame, (w - mx, 0), (w - mx, h), ORANGE, 2)

# ---------------- events ----------------
log = open(EVENT_FILE, "a")
warned = False
track_api_warned = False

def associate_global_ids(frame, people, timestamp):
    """Ask the local server to join calibrated tracks across camera views."""
    global track_api_warned
    if not CROSS_CAMERA_ENABLED or not TRACK_URL or not PROJECTOR.calibrated or not people:
        return {}
    observations = []
    for tid, x1, y1, x2, y2 in people:
        foot = (int((x1 + x2) / 2), y2)
        observations.append({
            "local_id": str(tid),
            "world": PROJECTOR.project(foot, frame.shape),
            "appearance": stitcher.appearance_for(tid),
        })
    try:
        response = requests.post(TRACK_URL, json={
            "sequence_id": f"{SEQUENCE_ID}:{SESSION_ID}",
            "camera_id": CAMERA_ID,
            "camera_name": CAMERA_NAME,
            "video_time": timestamp,
            "observations": observations,
        }, timeout=0.5)
        response.raise_for_status()
        track_api_warned = False
        return response.json().get("global_ids", {})
    except (requests.RequestException, ValueError) as exc:
        if not track_api_warned:
            print(f"Cross-camera ID matching unavailable; showing local IDs ({exc})")
            track_api_warned = True
        return {}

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


# ---------------- live preview for the app ----------------
_last_sent, _sending = 0.0, False
crowd_api_warned = False

def _post_frame(jpg):
    global _sending
    try:
        requests.post(FRAME_URL, data=jpg, headers={"Content-Type": "image/jpeg"}, timeout=3)
    except Exception:
        pass
    finally:
        _sending = False

def send_frame(frame):
    global _last_sent, _sending
    if not FRAME_URL or _sending or time.time() - _last_sent < 1.0 / LIVE_FPS:
        return
    if frame.shape[1] > 640:
        frame = cv2.resize(frame, (640, int(frame.shape[0] * 640 / frame.shape[1])))
    ok_, buf = cv2.imencode(".jpg", frame, [cv2.IMWRITE_JPEG_QUALITY, 60])
    if ok_:
        _last_sent, _sending = time.time(), True
        threading.Thread(target=_post_frame, args=(buf.tobytes(),), daemon=True).start()

def post_crowd_measurement(payload):
    global crowd_api_warned
    if not CROWD_URL:
        return
    try:
        response = requests.post(CROWD_URL, json=payload, timeout=2)
        response.raise_for_status()
        crowd_api_warned = False
    except requests.RequestException as exc:
        if not crowd_api_warned:
            print(f"WARNING: crowd history is not being saved ({type(exc).__name__})")
            crowd_api_warned = True

def save_crowd_measurement(payload):
    threading.Thread(target=post_crowd_measurement, args=(payload,), daemon=True).start()

# ---------------- detection ----------------
def run_tracker(frame):
    # conf=0.1 lets the tracker use low-score boxes to keep partly hidden people (trees, poles)
    return model.track(frame, classes=[0], conf=0.1, imgsz=960,
                       tracker=TRACKER_RUNTIME_CONFIG, persist=True, verbose=False)[0]

def detect(frame):
    global TRACKER_CONFIG, TRACKER_RUNTIME_CONFIG
    try:
        r = run_tracker(frame)
    except Exception as exc:
        if TRACKER_CONFIG == FALLBACK_TRACKER:
            raise
        print(f"WARNING: tracker {TRACKER_CONFIG} could not run ({type(exc).__name__}: {exc}). "
              f"Falling back to {FALLBACK_TRACKER}.")
        TRACKER_CONFIG = FALLBACK_TRACKER
        TRACKER_RUNTIME_CONFIG = FALLBACK_RUNTIME_CONFIG
        r = run_tracker(frame)
    if r.boxes.id is None:
        return []
    out = []
    for box, tid in zip(r.boxes.xyxy.cpu().numpy(), r.boxes.id.int().cpu().tolist()):
        x1, y1, x2, y2 = map(int, box)
        out.append((tid, x1, y1, x2, y2))
    return out

# ---------------- main loop ----------------
cap.release()
cap = open_source()

EVENT_TYPE = {"dark": "camera_tamper", "covered": "camera_tamper", "moved": "camera_tamper",
              "frozen": "camera_health", "blurred": "camera_health"}
NEED = {"dark": HOLD_SECONDS, "covered": HOLD_SECONDS, "moved": MOVE_SECONDS,
        "blurred": HOLD_SECONDS, "frozen": FROZEN_SECONDS}

prev_gray, baseline_vals, baseline = None, [], None
began, health_active = {}, set()
inside_ids = set()              # people currently in the restricted zone
last_seen, blind_alerted = {}, set()
recent_positions = {}  # recent footpoints, used to confirm movement toward a selected edge
edge_candidates = {}   # confirmed edge exit, retained while the person remains at the border
crowd_since = None
crowd_alert_active = False
last_frame, stream_down, proc_error = None, False, False
read_error_reported = False
reconnect_error_reported = False
last_crowd_sample_second = -1
ref_stack, ref_img, hann, move_now, calib_start = [], None, None, False, 0
last_emit = {}
# keeps each person's ID stable; writes every ID decision to stitch_trace.csv
TRACE_FILE = f"stitch_trace_{CAMERA_ID}_{TRACKER_NAME}.csv"
stitcher = IdStitcher(max_gap_s=ID_REAPPEAR_SECONDS, debug=True, trace=TRACE_FILE)
print(f"Tracker: {TRACKER_CONFIG} | ID stitcher ON | trace file: {TRACE_FILE}")
if BLIND_MODE == "edge":
    print(f"Blind-spot exits: {', '.join(sorted(BLIND_EDGES))} edge(s), "
          f"inner margin {BLIND_EDGE_MARGIN:.0%}; alert after {DISAPPEAR_SECONDS:.0f}s missing")
else:
    print(f"Blind-spot mode: marked polygon; alert after {DISAPPEAR_SECONDS:.0f}s missing")
print(f"Local ID recovery window: {ID_REAPPEAR_SECONDS:.0f}s | "
      f"restricted zone: {'ON' if ENABLE_RESTRICTED_ZONE else 'OFF'} | "
      f"child safety: {'ON (person entry alerts; age is not classified)' if ENABLE_CHILD_SAFETY else 'OFF'}")
print(f"Cross-camera matching: {'ON' if CROSS_CAMERA_ENABLED else 'OFF'}")
print(f"Crowd alert: {CROWD_CLUSTER_MIN_COUNT}+ people in one close group for "
      f"{CROWD_HOLD_SECONDS:.1f}s ({CROWD_CLUSTER_RADIUS_M:.1f}m if floor-calibrated)")
frame_idx = 0                   # source-frame index for files; processed-frame count for live streams
eff_idx = 0                     # only frames where the camera was healthy (blind-spot clock)
last_source_frame_idx = 0
playback_started = time.perf_counter()
preview_tracks = []
preview_hud = []
exit_requested = False
if not IS_LIVE:
    print(f"Video duration: {total_frames / fps:.1f}s | source: {fps:.1f} FPS | "
          f"AI sample: {fps / FRAME_STRIDE:.2f} FPS")

while True:
    try:
        ok, frame = cap.read()
    except Exception as exc:
        ok, frame = False, None
        if not IS_LIVE:
            fallback = last_frame if last_frame is not None else np.zeros((360, 640, 3), np.uint8)
            emit({"type": "camera_health", "severity": "high",
                  "detail": f"read_error:{type(exc).__name__}"}, fallback)
            break
        if not read_error_reported:
            fallback = last_frame if last_frame is not None else np.zeros((360, 640, 3), np.uint8)
            emit({"type": "camera_health", "severity": "high",
                  "detail": f"read_error:{type(exc).__name__}"}, fallback)
            read_error_reported = True
    if not ok:
        if not IS_LIVE:
            # Keep the demo duration aligned with the source even when the final
            # sampled frame falls slightly before the file's last frame.
            remaining = playback_started + total_frames / fps - time.perf_counter()
            if remaining > 0:
                time.sleep(remaining)
            break
        # live stream dropped: report once, then keep trying to reconnect
        if not stream_down:
            stream_down = True
            fallback = last_frame if last_frame is not None else np.zeros((360, 640, 3), np.uint8)
            emit({"type": "camera_health", "detail": "stream_error", "severity": "high"}, fallback)
        if cv2.waitKey(1) & 0xFF == ord("q"):
            break
        time.sleep(2)
        try:
            cap.release()
            cap = open_source()
            if not cap.isOpened():
                raise RuntimeError("camera source did not reopen")
            reconnect_error_reported = False
        except Exception as exc:
            if not reconnect_error_reported:
                emit({"type": "camera_health", "severity": "high",
                      "detail": f"reconnect_error:{type(exc).__name__}"}, fallback)
                reconnect_error_reported = True
        continue
    stream_down = False
    read_error_reported = False
    reconnect_error_reported = False
    last_frame = frame
    if IS_LIVE:
        frame_idx += 1
    else:
        # CAP_PROP_POS_FRAMES points to the next frame after a successful read.
        frame_idx = max(frame_idx + 1, int(cap.get(cv2.CAP_PROP_POS_FRAMES)) - 1)
    source_delta = max(0, frame_idx - last_source_frame_idx)
    last_source_frame_idx = frame_idx
    pending, hud = [], []
    preview_tracks = []
    if not IS_LIVE and total_frames > 0:
        elapsed = min(frame_idx / fps, total_frames / fps)
        hud.append((f"Video {elapsed:.0f}/{total_frames / fps:.0f}s | AI {VIDEO_SAMPLE_FPS:.1f} FPS", WHITE))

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
            if frame_idx % 3 == 0 and len(ref_stack) < 30:
                ref_stack.append(gray)
        if frame_idx - calib_start >= BASELINE_SECONDS * fps and baseline_vals and ref_stack:
            baseline = max(float(np.mean(baseline_vals)), 1.0)
            ref_img = np.median(np.stack(ref_stack), axis=0).astype(np.float32)
            hann = cv2.createHanningWindow((gray.shape[1], gray.shape[0]), cv2.CV_32F)
    if ref_img is not None and frame_idx % 3 == 0 and brightness >= DARK_LEVEL:
        cur = gray.astype(np.float32)
        (dx, dy), resp = cv2.phaseCorrelate(ref_img.copy(), cur.copy(), hann)   # it modifies its inputs
        move_now = False
        if (dx * dx + dy * dy) ** 0.5 > MOVE_PIXELS and resp > 0.05:
            # confirm: undoing the shift must clearly improve the match with the reference
            # (rejects false peaks caused by crowds or noise)
            h_, w_ = cur.shape
            d0 = float(np.abs(cur - ref_img).mean())
            d1 = min(
                float(np.abs(cv2.warpAffine(cur, np.float32([[1, 0, sx * dx], [0, 1, sx * dy]]), (w_, h_),
                                            borderMode=cv2.BORDER_REPLICATE) - ref_img).mean())
                for sx in (-1, 1))
            move_now = d0 > 4 and d1 < 0.6 * d0
    conds = set()
    if baseline is not None:
        if brightness < DARK_LEVEL:
            conds.add("dark")
        elif sharp < COVERED_RATIO * baseline:
            conds.add("covered")
        elif sharp < BLUR_RATIO * baseline:
            conds.add("blurred")
        elif move_now:
            conds.add("moved")
        elif diff < FROZEN_DIFF:
            conds.add("frozen")
    for c in ("dark", "covered", "blurred", "moved", "frozen"):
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

    pause = conds & {"dark", "covered", "blurred", "moved"}
    if pause:
        # picture is unusable: skip people logic and pause the blind-spot clock
        hud.append(("CAMERA PROBLEM: " + ", ".join(sorted(pause)).upper(), RED))
        if "moved" in pause:
            hud.append(("Press R once the camera is back in position", ORANGE))
    else:
        # Keep tracking and blind-spot clocks in source-video time, even though
        # some frames are deliberately skipped for real-time playback.
        eff_idx += source_delta
        try:
            people = stitcher.update(frame, detect(frame), eff_idx / fps)
            proc_error = False
            global_ids = associate_global_ids(frame, people, eff_idx / fps)
        except Exception as exc:
            people = []
            if not proc_error:
                proc_error = True
                pending.append({"type": "camera_health", "severity": "high",
                                "detail": f"processing_error: {type(exc).__name__}"})
        seen_now = set()
        current_inside = set()
        box_area = 0
        floor_points = []
        for tid, x1, y1, x2, y2 in people:
            box_area += max(0, x2 - x1) * max(0, y2 - y1)
            foot = (int((x1 + x2) / 2), y2)
            projected = PROJECTOR.project(foot, frame.shape)
            if projected is not None:
                floor_points.append(projected)
            in_zone = zone_poly is not None and cv2.pointPolygonTest(zone_poly, foot, False) >= 0
            history = recent_positions.setdefault(tid, [])
            history = [(f, px, py) for f, px, py in history if eff_idx - f <= 2 * fps]
            exit_region = blind_exit_at(foot[0], foot[1], frame.shape, history)
            if exit_region is not None:
                edge_candidates[tid] = exit_region
            elif BLIND_MODE == "edge":
                if not inside_selected_edge_band(foot[0], foot[1], frame.shape):
                    edge_candidates.pop(tid, None)
                exit_region = edge_candidates.get(tid)
            history.append((eff_idx, foot[0], foot[1]))
            recent_positions[tid] = history
            near_blind = exit_region is not None
            seen_now.add(tid)
            last_seen[tid] = {"frame": eff_idx, "near_blind": near_blind,
                              "exit_region": exit_region}
            blind_alerted.discard(tid)
            color = RED if in_zone else (ORANGE if near_blind else GREEN)
            cv2.rectangle(frame, (x1, y1), (x2, y2), color, 2)
            # "ID 3 (t9)": ID 3 is the stable id, t9 is the raw tracker id behind it
            gid = global_ids.get(str(tid))
            label = f"{gid} / ID {tid}" if gid else f"ID {tid}"
            preview_tracks.append((x1, y1, x2, y2, color,
                                   f"{label} (t{stitcher.raw_of.get(tid, '?')})"))
            cv2.putText(frame, f"{label} (t{stitcher.raw_of.get(tid, '?')})", (x1, y1 - 6),
                        cv2.FONT_HERSHEY_SIMPLEX, 0.6, color, 2)
            if in_zone:
                current_inside.add(tid)
                if tid not in inside_ids:
                    detail = ("person entered the configured child-safety hazard zone; "
                              "the current detector does not classify age"
                              if ZONE_EVENT_TYPE == "child_safety" else None)
                    pending.append({"type": ZONE_EVENT_TYPE, "track_id": tid,
                                    "severity": "high", "detail": detail})
        inside_ids = current_inside
        if current_inside:
            hud.append(("ALERT: CHILD SAFETY HAZARD ZONE" if ENABLE_CHILD_SAFETY
                        else "ALERT: RESTRICTED ZONE", RED))

        # ---- crowd count, calibrated density, and gathering detection ----
        frame_area = max(1, frame.shape[0] * frame.shape[1])
        image_occupancy = min(1.0, box_area / frame_area)
        scene_area = PROJECTOR.coverage_area_m2
        if scene_area and scene_area > 0 and (floor_points or not people):
            floor_density = len(floor_points) / scene_area
        else:
            floor_density = None
        if PROJECTOR.calibrated and floor_points:
            max_cluster = max_local_cluster(floor_points, CROWD_CLUSTER_RADIUS_M)
        else:
            max_cluster = max_image_cluster(people, CROWD_IMAGE_DISTANCE_HEIGHTS)
        crowd_condition = max_cluster >= CROWD_CLUSTER_MIN_COUNT
        if floor_density is None:
            hud.append((f"People: {len(people)} | largest close group: {max_cluster} | "
                        f"image occupancy: {image_occupancy:.0%}", WHITE))
        else:
            hud.append((f"People: {len(people)} | largest close group: {max_cluster} | "
                        f"density: {floor_density:.2f} people/m2", WHITE))
        if crowd_condition:
            if crowd_since is None:
                crowd_since = eff_idx
            held_seconds = (eff_idx - crowd_since) / fps
            if held_seconds >= CROWD_HOLD_SECONDS and not crowd_alert_active:
                density_text = (f"estimated average density {floor_density:.2f} people/m2"
                                if floor_density is not None else
                                f"image occupancy {image_occupancy:.0%}")
                cluster_text = (f"largest group {max_cluster} within {CROWD_CLUSTER_RADIUS_M:.1f}m"
                                if PROJECTOR.calibrated and floor_points else
                                f"largest nearby group {max_cluster} (image-space estimate)")
                pending.append({
                    "type": "crowd",
                    "detail": f"{len(people)} people; {density_text}; {cluster_text}",
                    "severity": "high",
                })
                crowd_alert_active = True
            if crowd_alert_active:
                hud.append(("ALERT: UNUSUAL GATHERING", RED))
        else:
            crowd_since = None
            crowd_alert_active = False

        sample_second = int(eff_idx / fps)
        if sample_second > last_crowd_sample_second:
            save_crowd_measurement({
                "camera_id": CAMERA_ID,
                "video_time": round(eff_idx / fps, 2),
                "people_count": len(people),
                "density_people_m2": round(floor_density, 4) if floor_density is not None else None,
                "image_occupancy": round(image_occupancy, 4),
                "cluster_count": max_cluster,
                "crowd_active": crowd_alert_active,
            })
            last_crowd_sample_second = sample_second

        # ---- blind-spot disappearance ----
        for tid, info in list(last_seen.items()):
            if tid in seen_now:
                continue
            gone_s = (eff_idx - info["frame"]) / fps
            if info["near_blind"]:
                if tid not in blind_alerted:
                    if gone_s >= DISAPPEAR_SECONDS:
                        pending.append({"type": "blind_spot", "track_id": tid, "severity": "high",
                                        "detail": f"exited {info.get('exit_region') or 'blind-spot area'}; "
                                                  f"missing {gone_s:.0f}s"})
                        blind_alerted.add(tid)
                    else:
                        region = info.get("exit_region") or "blind-spot area"
                        hud.append((f"ID {tid} exited {region}; missing {gone_s:.0f}s", ORANGE))
            elif gone_s > DISAPPEAR_SECONDS:
                del last_seen[tid]
                recent_positions.pop(tid, None)
                edge_candidates.pop(tid, None)
        for tid in blind_alerted:
            region = last_seen.get(tid, {}).get("exit_region") or "blind-spot area"
            hud.append((f"ALERT: ID {tid} EXITED {region.upper()}", RED))

    if health_active:
        hud.append(("CAMERA ALERT: " + ", ".join(sorted(health_active)).upper(), RED))
    if not hud:
        hud.append(("Camera OK", GREEN))

    # ---- draw, send events, show ----
    if zone_poly is not None:
        cv2.polylines(frame, [zone_poly], True, RED, 2)
    if blind_poly is not None:
        cv2.polylines(frame, [blind_poly], True, ORANGE, 2)
    else:
        draw_blind_exit_bands(frame)
    for i, (text, col) in enumerate(hud):
        cv2.putText(frame, text, (10, 30 + 30 * i), cv2.FONT_HERSHEY_SIMPLEX, 0.8, col, 2)
    preview_hud = list(hud)
    if frame.shape[1] > 960:
        frame = cv2.resize(frame, (960, int(frame.shape[0] * 960 / frame.shape[1])))
    t_now = frame_idx / fps
    for ev in pending:
        cd = COOLDOWN_SECONDS.get(ev["type"], 0)
        cooldown_key = ev["type"]
        if ev["type"] in {"blind_spot", "child_safety", "restricted_zone"}:
            cooldown_key = f"{ev['type']}:{ev.get('track_id', 'unknown')}"
        if ev["type"] in {"camera_tamper", "camera_health"}:
            cooldown_key = f"{ev['type']}:{ev.get('detail', '')}"
        if cd and t_now - last_emit.get(cooldown_key, -1e9) < cd:
            continue                                   # same kind of event just reported
        last_emit[cooldown_key] = t_now
        emit(ev, frame)
    send_frame(frame)
    cv2.imshow(f"VisionGuard - {CAMERA_ID}", frame)
    key = cv2.waitKey(1) & 0xFF
    if key == ord("q"):
        break
    if key == ord("r"):             # accept the current camera position as the new normal
        baseline, baseline_vals, ref_stack, ref_img, move_now = None, [], [], None, False
        calib_start = frame_idx
        began.clear(); health_active.clear()

    # Send intermediate source frames to the app between slower AI samples. Track
    # boxes remain from the latest inference frame, keeping preview motion smooth
    # without making YOLO process every source frame.
    if not IS_LIVE:
        next_frame_idx = min(frame_idx + FRAME_STRIDE, max(total_frames - 1, 0))
        for skipped_idx in range(frame_idx + 1, next_frame_idx):
            preview_ok, preview_frame = cap.read()
            if not preview_ok:
                break
            due = playback_started + skipped_idx / fps
            remaining = due - time.perf_counter()
            if remaining > 0:
                time.sleep(remaining)
            if zone_poly is not None:
                cv2.polylines(preview_frame, [zone_poly], True, RED, 2)
            if blind_poly is not None:
                cv2.polylines(preview_frame, [blind_poly], True, ORANGE, 2)
            else:
                draw_blind_exit_bands(preview_frame)
            for x1, y1, x2, y2, color, label in preview_tracks:
                cv2.rectangle(preview_frame, (x1, y1), (x2, y2), color, 2)
                cv2.putText(preview_frame, label, (x1, y1 - 6),
                            cv2.FONT_HERSHEY_SIMPLEX, 0.6, color, 2)
            for hud_idx, (text, col) in enumerate(preview_hud):
                if text.startswith("Video "):
                    text = (f"Video {skipped_idx / fps:.0f}/{total_frames / fps:.0f}s | "
                            f"AI {VIDEO_SAMPLE_FPS:.1f} FPS")
                cv2.putText(preview_frame, text, (10, 30 + 30 * hud_idx),
                            cv2.FONT_HERSHEY_SIMPLEX, 0.8, col, 2)
            if preview_frame.shape[1] > 960:
                preview_frame = cv2.resize(
                    preview_frame,
                    (960, int(preview_frame.shape[0] * 960 / preview_frame.shape[1])))
            send_frame(preview_frame)
            cv2.imshow(f"VisionGuard - {CAMERA_ID}", preview_frame)
            if cv2.waitKey(1) & 0xFF == ord("q"):
                exit_requested = True
                break
        if exit_requested:
            break

cap.release()
if SERVER_URL:
    deadline = time.time() + 3
    while _sending and time.time() < deadline:
        time.sleep(0.05)
    try:
        requests.post(f"{SERVER_URL.rsplit('/', 1)[0]}/camera/stop/{CAMERA_ID}", timeout=2)
    except requests.RequestException:
        pass
log.close(); cv2.destroyAllWindows()
for path in _runtime_tracker_configs:
    try:
        os.remove(path)
    except OSError:
        pass
