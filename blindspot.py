import cv2, json, os, sys
import numpy as np
from datetime import datetime
from ultralytics import YOLO

# Usage: python blindspot.py videos/01.avi
SOURCE = sys.argv[1] if len(sys.argv) > 1 else "videos/01.avi"
name = os.path.splitext(os.path.basename(SOURCE))[0] if os.path.exists(SOURCE) else "live"
ZONE_FILE = f"blind_{name}.json"
EVENT_FILE = "events.jsonl"

DISAPPEAR_SECONDS = 5      # alert if someone vanishes in the blind spot this long (use 30-60 for real use)
MARGIN_PX = 40             # "near the blind spot" tolerance in pixels

model = YOLO("yolov8s.pt")
cap = cv2.VideoCapture(SOURCE)
ok, first = cap.read()
if not ok:
    raise SystemExit("Cannot open video - check SOURCE")
fps = cap.get(cv2.CAP_PROP_FPS) or 25

# ---- 1. define the blind-spot area (click points on the first frame) ----
def pick_zone(frame):
    pts = []
    def on_click(event, x, y, flags, param):
        if event == cv2.EVENT_LBUTTONDOWN:
            pts.append([x, y])
    cv2.namedWindow("Define blind spot")
    cv2.setMouseCallback("Define blind spot", on_click)
    while True:
        img = frame.copy()
        for p in pts:
            cv2.circle(img, tuple(p), 4, (0, 165, 255), -1)
        if len(pts) > 1:
            cv2.polylines(img, [np.array(pts)], True, (0, 165, 255), 2)
        cv2.putText(img, "Click blind-spot corners | ENTER = done | R = reset", (10, 25),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.6, (255, 255, 255), 2)
        cv2.imshow("Define blind spot", img)
        k = cv2.waitKey(20) & 0xFF
        if k == 13 and len(pts) >= 3:
            break
        if k == ord("r"):
            pts.clear()
    cv2.destroyWindow("Define blind spot")
    return pts

if os.path.exists(ZONE_FILE):
    zone = json.load(open(ZONE_FILE))
else:
    zone = pick_zone(first)
    json.dump(zone, open(ZONE_FILE, "w"))
poly = np.array(zone, dtype=np.int32)

# ---- 2. tracking + disappearance timer ----
cap.release()
cap = cv2.VideoCapture(SOURCE)
last_seen = {}       # track_id -> {"frame": last frame index, "near_blind": bool}
alerted = set()      # ids already alerted (cleared if the person reappears)
log = open(EVENT_FILE, "a")
frame_idx = 0

while True:
    ok, frame = cap.read()
    if not ok:
        break
    frame_idx += 1
    r = model.track(frame, classes=[0], conf=0.2, imgsz=800,
                    tracker="bytetrack_custom.yaml", persist=True, verbose=False)[0]
    cv2.polylines(frame, [poly], True, (0, 165, 255), 2)

    seen_now = set()
    if r.boxes.id is not None:
        for box, tid in zip(r.boxes.xyxy.cpu().numpy(), r.boxes.id.int().cpu().tolist()):
            x1, y1, x2, y2 = map(int, box)
            foot = (int((x1 + x2) / 2), y2)
            near_blind = cv2.pointPolygonTest(poly, foot, True) >= -MARGIN_PX
            seen_now.add(tid)
            last_seen[tid] = {"frame": frame_idx, "near_blind": near_blind}
            alerted.discard(tid)                           # person is back
            color = (0, 165, 255) if near_blind else (0, 255, 0)
            cv2.rectangle(frame, (x1, y1), (x2, y2), color, 2)
            cv2.putText(frame, f"ID {tid}", (x1, y1 - 6),
                        cv2.FONT_HERSHEY_SIMPLEX, 0.6, color, 2)

    # check everyone who is not visible right now
    hud_y = 30
    for tid, info in list(last_seen.items()):
        if tid in seen_now:
            continue
        gone_s = (frame_idx - info["frame"]) / fps
        if info["near_blind"]:
            if tid not in alerted:
                if gone_s >= DISAPPEAR_SECONDS:
                    ev = {"type": "blind_spot_disappearance", "track_id": tid,
                          "seconds_missing": round(gone_s, 1),
                          "timestamp": datetime.now().isoformat(timespec="seconds"),
                          "severity": "high", "status": "new"}
                    log.write(json.dumps(ev) + "\n"); log.flush()
                    print("ALERT:", ev)
                    alerted.add(tid)
                else:
                    cv2.putText(frame, f"ID {tid} missing {gone_s:.0f}s", (10, hud_y),
                                cv2.FONT_HERSHEY_SIMPLEX, 0.7, (0, 165, 255), 2)
                    hud_y += 28
        elif gone_s > DISAPPEAR_SECONDS:
            del last_seen[tid]                             # left normally, forget them

    for tid in alerted:
        cv2.putText(frame, f"ALERT: ID {tid} DISAPPEARED IN BLIND SPOT", (10, hud_y),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.7, (0, 0, 255), 2)
        hud_y += 28

    cv2.imshow("VisionGuard - Blind spot", frame)
    if cv2.waitKey(1) & 0xFF == ord("q"):
        break

cap.release(); log.close(); cv2.destroyAllWindows()