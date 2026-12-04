import cv2
from ultralytics import YOLO

SOURCE = "videos/01.avi"   # change to your exact file name

model = YOLO("yolov8s.pt") 
cap = cv2.VideoCapture(SOURCE)
print("Opened:", cap.isOpened())

while True:
    ok, frame = cap.read()
    if not ok:
        break
  r = model.track(frame, classes=[0], conf=0.15, imgsz=960,
                tracker="bytetrack.yaml", persist=True, verbose=False)[0]
    cv2.imshow("VisionGuard", r.plot())
    if cv2.waitKey(1) & 0xFF == ord("q"):
        break

cap.release()
cv2.destroyAllWindows()