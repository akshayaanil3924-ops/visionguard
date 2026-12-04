import cv2, glob
from ultralytics import YOLO

model = YOLO("yolov8n.pt")
for path in sorted(glob.glob("videos/*.*")):
    cap = cv2.VideoCapture(path)
    frames = with_people = 0
    i = 0
    while True:
        ok, frame = cap.read()
        if not ok:
            break
        i += 1
        if i % 10:            # check every 10th frame
            continue
        frames += 1
        r = model(frame, classes=[0], conf=0.15, imgsz=960, verbose=False)[0]
        if len(r.boxes):
            with_people += 1
    cap.release()
    print(f"{path}: people in {with_people}/{frames} sampled frames")