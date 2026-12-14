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

## Backend database backups

Every time `server.py` starts, it creates a new timestamped archive in `backups\`; it then creates another archive every 24 hours while running. Each ZIP contains a consistent SQLite backup, event snapshots from `snapshots\`, and generated event clips from `clips\`. Archives older than 15 days are removed, and `/backup/status` reports the configured retention and latest archive. Change the retention period by setting `VG_BACKUP_RETENTION_DAYS` before starting the server. Source videos are not archived.

The backend keeps a short rolling buffer of annotated frames per camera. When an event arrives, it queues a clip with up to 5 seconds before and 5 seconds after the event. Once ready, the event record includes a `clip_url` served from `/clips/<event-id>.mp4`. Clips use the dashboard preview cadence (about 3 frames per second); they provide context for the alert, not full-frame-rate evidence.

## What this demo shows

- Two video inputs processed independently with YOLO person detections and per-camera tracking IDs. Cross-camera ID matching is off by default while single-camera behavior is being tuned.
- Live annotated camera previews and feed online/offline state.
- Restricted-zone, blind-spot disappearance, camera-health, and crowd event paths already present in the video processor.
- Event history, snapshots, event counts, and acknowledgment in the dashboard/backend.

## Child-safety hazard zone demo

Set `VG_CHILD_SAFETY=1` in the PowerShell terminal before launching `visionguard.py`. On the first run for a video/camera, click the corners of a hazardous area (for example, a pool edge or stair landing) and press Enter. VisionGuard saves that polygon in the matching `zone_*.json` file and raises a high-severity `Child safety hazard zone entry` event when a tracked person enters it. The event appears in the Alerts page. Press `S` during zone setup to skip drawing.

This is a prototype proximity alarm: the current YOLO person class does not distinguish children from adults, so it alerts for any person entering the configured hazard area. Do not use it as a standalone safety system. Age classification would require a suitable child/adult dataset, model, and validation; zone entry can be tested now with the existing CITIC video or other people footage.

Camera health alerts distinguish a dark view, a likely blocked lens, camera movement, blur, frozen frames, stream errors, and video-processing errors. Image checks calibrate during the first few seconds; feed loss is reported after 10 seconds without frames. Repeats of the same health fault are limited to one event per minute per camera process.

Cross-camera association remains available for later testing by setting `$env:VG_CROSS_CAMERA = "1"` in both camera terminals. It is an experimental match based on CITIC floor calibration, approximate video time, and person-appearance embeddings; it has not been scored against ground truth. The pendant hardware path and real push notifications are also outside this sample-video demo.
