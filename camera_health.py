import cv2, json, os, sys
import numpy as np
from datetime import datetime

# Usage: python camera_health.py videos/tamper_test.mp4
SOURCE = sys.argv[1] if len(sys.argv) > 1 else "videos/tamper_test.mp4"
EVENT_FILE = "events.jsonl"

DARK_LEVEL = 20          # mean brightness below this = black / lens dark
COVERED_RATIO = 0.2      # sharpness below 20% of normal = lens covered
BLUR_RATIO = 0.5         # sharpness below 50% of normal = blurred / defocused
FROZEN_DIFF = 0.2        # frame-to-frame change below this = frozen picture
HOLD_SECONDS = 2         # problem must last this long before an alert
FROZEN_SECONDS = 3
BASELINE_SECONDS = 3     # first seconds are assumed healthy (calibration)

cap = cv2.VideoCapture(SOURCE)
if not cap.isOpened():
    raise SystemExit("Cannot open video - check SOURCE")
fps = cap.get(cv2.CAP_PROP_FPS) or 25
log = open(EVENT_FILE, "a")

EVENT_TYPE = {"dark": "camera_tamper", "covered": "camera_tamper",
              "frozen": "camera_health", "blurred": "camera_health"}
NEED = {"dark": HOLD_SECONDS, "covered": HOLD_SECONDS,
        "blurred": HOLD_SECONDS, "frozen": FROZEN_SECONDS}

prev = None
baseline_vals, baseline = [], None
began = {}        # condition -> frame index when it started
active = set()    # conditions already alerted
frame_idx = 0

while True:
    ok, frame = cap.read()
    if not ok:
        break
    frame_idx += 1
    small = cv2.resize(frame, (320, int(frame.shape[0] * 320 / frame.shape[1])))
    gray = cv2.cvtColor(small, cv2.COLOR_BGR2GRAY)
    brightness = float(gray.mean())
    sharp = float(cv2.Laplacian(gray, cv2.CV_64F).var())
    diff = float(cv2.absdiff(gray, prev).mean()) if prev is not None else 99.0
    prev = gray

    # calibration: learn what "normal" sharpness looks like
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
            if c not in active and (frame_idx - began[c]) / fps >= NEED[c]:
                ev = {"type": EVENT_TYPE[c], "detail": c, "camera_id": "cam1",
                      "timestamp": datetime.now().isoformat(timespec="seconds"),
                      "severity": "high" if EVENT_TYPE[c] == "camera_tamper" else "medium",
                      "status": "new"}
                log.write(json.dumps(ev) + "\n"); log.flush()
                print("ALERT:", ev)
                active.add(c)
        else:
            began.pop(c, None)
            active.discard(c)

    # on-screen status
    ratio = sharp / baseline if baseline else 0
    if baseline is None:
        status, color = "Calibrating...", (255, 255, 255)
    elif active:
        status, color = "ALERT: " + ", ".join(sorted(active)).upper(), (0, 0, 255)
    else:
        status, color = "Camera OK", (0, 200, 0)
    show = cv2.resize(frame, (960, int(frame.shape[0] * 960 / frame.shape[1])))
    cv2.putText(show, status, (10, 30), cv2.FONT_HERSHEY_SIMPLEX, 0.9, color, 3)
    cv2.putText(show, f"brightness {brightness:.0f} | sharpness {ratio:.2f}x | motion {diff:.2f}",
                (10, 60), cv2.FONT_HERSHEY_SIMPLEX, 0.55, (255, 255, 255), 2)
    cv2.imshow("VisionGuard - Camera health", show)
    if cv2.waitKey(1) & 0xFF == ord("q"):
        break

cap.release(); log.close(); cv2.destroyAllWindows()