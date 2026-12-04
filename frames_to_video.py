
import cv2
import glob
import os
import sys

# Folder containing your JPEG images
FOLDER = r"C:\Users\User\Downloads\shanghaitech\testing\frames\12_0148"

# Output MP4 video
OUT = r"C:\visionguard\videos\shanghai1.mp4"

FPS = 25

# Find all JPEG images
files = sorted(
    glob.glob(os.path.join(FOLDER, "*.jpg")) +
    glob.glob(os.path.join(FOLDER, "*.jpeg"))
)

print("Frames found:", len(files))

if not files:
    sys.exit("No JPEG images found. Check folder path.")

# Read first image
first = cv2.imread(files[0])

if first is None:
    sys.exit("Cannot read first image.")

height, width = first.shape[:2]

# Create output folder
os.makedirs(os.path.dirname(OUT), exist_ok=True)

# Create video
fourcc = cv2.VideoWriter_fourcc(*"mp4v")
video = cv2.VideoWriter(OUT, fourcc, FPS, (width, height))

for file in files:
    frame = cv2.imread(file)

    if frame is not None:
        video.write(frame)

video.release()

print("Video created successfully!")
print("Saved at:", OUT)
