import cv2, json, os, sys
import numpy as np
from datetime import datetime
from ultralytics import YOLO

# Usage: python zone.py videos/01.avi
# Presentation day: python zone.py "rtsp://user:pass@IP:554/stream"
SOURCE = sys.argv[1] if len(sys.argv) > 1 else "videos/01.avi"
name = os.path.splitext(os.path.basename(SOURCE))[0] if os.path.exists(SOURCE) else "live"
ZONE_FILE = f"zone_{name}.json"
EVENT_FILE = "events.jsonl"

model = YOLO("yolov8s.pt")
cap = cv2.VideoCapture(SOURCE)
ok, first = cap.read()
if not ok:
    raise SystemExit("Cannot open video - check SOURCE")

# ---- 1. define the restricted zone (click points on the first frame) ----
def pick_zone(frame):
    pts = []
    def on_click(event, x, y, flags, param):
        if event == cv2.EVENT_LBUTTONDOWN:
            pts.append([x, y])
    cv2.namedWindow("Define zone")
    cv2.setMouseCallback("Define zone", on_click)
    while True:
        img = frame.copy()
        for p in pts:
            cv2.circle(img, tuple(p), 4, (0, 0, 255), -1)
        if len(pts) > 1:
            cv2.polylines(img, [np.array(pts)], True, (0, 0, 255), 2)
        cv2.putText(img, "Click corners | ENTER = done | R = reset", (10, 25),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.6, (255, 255, 255), 2)
        cv2.imshow("Define zone", img)
        k = cv2.waitKey(20) & 0xFF
        if k == 13 and len(pts) >= 3:      # Enter
            break
        if k == ord("r"):
            pts.clear()
    cv2.destroyWindow("Define zone")
    return pts

if os.path.exists(ZONE_FILE):
    zone = json.load(open(ZONE_FILE))
else:
    zone = pick_zone(first)
    json.dump(zone, open(ZONE_FILE, "w"))
poly = np.array(zone, dtype=np.int32)

# ---- 2. run tracking + zone rule ----
cap.release()
cap = cv2.VideoCapture(SOURCE)
inside_ids = set()
log = open(EVENT_FILE, "a")

while True:
    ok, frame = cap.read()
    if not ok:
        break
    r = model.track(frame, classes=[0], conf=0.2, imgsz=800,
                    tracker="bytetrack_custom.yaml", persist=True, verbose=False)[0]
    cv2.polylines(frame, [poly], True, (0, 0, 255), 2)

    current_inside = set()
    if r.boxes.id is not None:
        for box, tid in zip(r.boxes.xyxy.cpu().numpy(), r.boxes.id.int().cpu().tolist()):
            x1, y1, x2, y2 = map(int, box)
            foot = (int((x1 + x2) / 2), y2)                 # feet position
            inside = cv2.pointPolygonTest(poly, foot, False) >= 0
            color = (0, 0, 255) if inside else (0, 255, 0)
            cv2.rectangle(frame, (x1, y1), (x2, y2), color, 2)
            cv2.putText(frame, f"ID {tid}", (x1, y1 - 6),
                        cv2.FONT_HERSHEY_SIMPLEX, 0.6, color, 2)
            if inside:
                current_inside.add(tid)
                if tid not in inside_ids:                   # new entry -> one event
                    ev = {"type": "restricted_zone", "track_id": tid,
                          "timestamp": datetime.now().isoformat(timespec="seconds"),
                          "severity": "high", "status": "new"}
                    log.write(json.dumps(ev) + "\n"); log.flush()
                    print("ALERT:", ev)
    inside_ids = current_inside        # leaving the zone re-arms the alert

    if current_inside:
        cv2.putText(frame, "ALERT: RESTRICTED ZONE", (10, 30),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.9, (0, 0, 255), 3)
    cv2.imshow("VisionGuard", frame)
    if cv2.waitKey(1) & 0xFF == ord("q"):
        break

cap.release(); log.close(); cv2.destroyAllWindows()