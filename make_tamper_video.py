import cv2, sys

SRC = sys.argv[1] if len(sys.argv) > 1 else "videos/15396176_1920_1080_25fps.mp4"
OUT = "videos/tamper_test.mp4"

cap = cv2.VideoCapture(SRC)
if not cap.isOpened():
    raise SystemExit("Cannot open source video - check path")
fps = cap.get(cv2.CAP_PROP_FPS) or 25
w, h = int(cap.get(cv2.CAP_PROP_FRAME_WIDTH)), int(cap.get(cv2.CAP_PROP_FRAME_HEIGHT))
out = cv2.VideoWriter(OUT, cv2.VideoWriter_fourcc(*"mp4v"), fps, (w, h))

# timeline in seconds: (start, end, effect)
TIMELINE = [(6, 10, "black"), (13, 18, "frozen"), (21, 26, "blurred"), (29, 34, "covered")]
TOTAL = 36

def effect_at(t):
    for s, e, name in TIMELINE:
        if s <= t < e:
            return name
    return None

last_good = None
for i in range(int(TOTAL * fps)):
    ok, frame = cap.read()
    if not ok:                                   # loop the source if it is shorter
        cap.set(cv2.CAP_PROP_POS_FRAMES, 0)
        ok, frame = cap.read()
    t = i / fps
    eff = effect_at(t)
    if eff is None:
        last_good = frame.copy()
    elif eff == "black":
        frame[:] = 0
    elif eff == "frozen":
        frame = last_good.copy()
    elif eff == "blurred":
        frame = cv2.GaussianBlur(frame, (0, 0), w * 0.0015)  # mild defocus, scales with resolution
    elif eff == "covered":
        frame[:] = (60, 50, 45)
    out.write(frame)

out.release()
print("Saved:", OUT)
print("black 6-10s | frozen 13-18s | blurred 21-26s | covered 29-34s")