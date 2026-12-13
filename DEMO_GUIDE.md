# VisionGuard demo runbook

## Start the two-camera sample

From PowerShell in the project folder, run:

```powershell
.\start_demo.ps1
```

The launcher starts the local API if it is not already running, opens the CITIC-MTMC `HallSeg` and `HallWide` videos as `cam1` and `cam2`, and starts the Flutter web dashboard in Chrome when Flutter is available on `PATH`. If zone setup windows appear, draw a polygon and press Enter, or press `S` to skip. The dashboard accepts any non-empty username and password on the demo login screen.

To keep the processes in VS Code's integrated terminal, use three terminal tabs instead of the launcher:

1. Stop an older `server.py` with Ctrl+C, then start the updated API: `.\venv\Scripts\python.exe server.py`.
2. In terminal 2, set `$env:VG_SESSION_ID = "hall-handoff-1"`, then run `.\venv\Scripts\python.exe visionguard.py ".\datasets\GTEC-UDC-citic-mtmc-dataset-7b2f3a6\capture1\HallSeg.mp4" cam1`.
3. In terminal 3, set the same `$env:VG_SESSION_ID = "hall-handoff-1"`, then run `.\venv\Scripts\python.exe visionguard.py ".\datasets\GTEC-UDC-citic-mtmc-dataset-7b2f3a6\capture1\HallWide.mp4" cam2`.

Start the two video commands close together and let both play at once. Use a new session value for each replay. This prevents IDs from a previous run being reused.

Saved-video analysis samples about 3 frames per second by default so the detector can keep close to the source video's playback duration on a CPU. The preview shows its current video time and sampling rate. Set `VG_VIDEO_FPS` before starting `visionguard.py` to change the sampling rate; higher values process more frames but may make playback take longer.

For single-camera disappearance handling, the default blind-spot alert waits 300 seconds (5 minutes) after a person last seen near the drawn blind-spot boundary. The local ID stitcher uses the included `yolo26n-reid.onnx` person-appearance model and keeps a lost track available for at least as long as this delay. If the model is unavailable, it falls back to clothing-color histograms. Both values use video time for saved clips. You can tune them in the camera terminal with `$env:VG_BLIND_TIMEOUT_SECONDS = "300"` and `$env:VG_ID_REAPPEAR_SECONDS = "300"` before starting `visionguard.py`; the ID recovery window is always kept at least as long as the alert delay.

Open **Cameras** in the dashboard to see both annotated feeds. Events appear in the dashboard and are stored in `visionguard.db`; the local JSON event log is `events.jsonl`. Press **Q** in each OpenCV preview to stop that video.

## What this demo shows

- Two video inputs processed independently with YOLO person detections and per-camera tracking IDs. Cross-camera ID matching is off by default while single-camera behavior is being tuned.
- Live annotated camera previews and feed online/offline state.
- Restricted-zone, blind-spot disappearance, camera-health, and crowd event paths already present in the video processor.
- Event history, snapshots, event counts, and acknowledgment in the dashboard/backend.

Camera health alerts distinguish a dark view, a likely blocked lens, camera movement, blur, frozen frames, stream errors, and video-processing errors. Image checks calibrate during the first few seconds; feed loss is reported after 10 seconds without frames. Repeats of the same health fault are limited to one event per minute per camera process.

Cross-camera association remains available for later testing by setting `$env:VG_CROSS_CAMERA = "1"` in both camera terminals. It is an experimental match based on CITIC floor calibration, approximate video time, and person-appearance embeddings; it has not been scored against ground truth. The pendant hardware path and real push notifications are also outside this sample-video demo.
