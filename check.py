import cv2, os, glob
print("Running from:", os.getcwd())
for f in glob.glob("videos/**/*.*", recursive=True):
    print(f, "->", cv2.VideoCapture(f).isOpened())