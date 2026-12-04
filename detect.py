from ultralytics import YOLO

model = YOLO("yolov8n.pt")   # downloads automatically on first run
r = model("test.jpg", classes=[0])[0]
print("People found:", len(r.boxes))
r.show()