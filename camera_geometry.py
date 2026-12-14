"""Project person footpoints into the CITIC building's shared floor map."""

import json
from pathlib import Path

import numpy as np


DATA_ROOT = (
    Path(__file__).resolve().parent
    / "datasets"
    / "GTEC-UDC-citic-mtmc-dataset-7b2f3a6"
    / "map_config"
)


class CameraProjector:
    def __init__(self, camera_name):
        self.camera_name = camera_name
        self.image_width = None
        self.image_height = None
        self.image_to_floor = None
        self.visibility_polygon = None
        self.coverage_area_m2 = None
        node_path = DATA_ROOT / f"Node{camera_name}.json"
        if not node_path.is_file():
            return

        with node_path.open(encoding="utf-8") as f:
            node = json.load(f)
        if node.get("visibility_polygon"):
            self.visibility_polygon = np.asarray(node["visibility_polygon"], dtype=np.float64)
            polygon = self.visibility_polygon
            self.coverage_area_m2 = abs(float(np.dot(polygon[:, 0], np.roll(polygon[:, 1], 1)) -
                                               np.dot(polygon[:, 1], np.roll(polygon[:, 0], 1))) / 2.0)
        dims = node.get("image", {})
        self.image_width = dims.get("width")
        self.image_height = dims.get("height")
        calibration = node.get("calibration", {})

        if "homography" in calibration:
            # HallSeg provides the direct image-pixel to floor-map transform.
            self.image_to_floor = np.asarray(calibration["homography"], dtype=np.float64)
        elif all(k in calibration for k in ("intr_mtx", "R_t_mat")):
            # Other CITIC nodes provide camera intrinsics and world-to-camera pose.
            # Restrict projection to the floor plane (z=0), then invert it.
            intrinsics = np.asarray(calibration["intr_mtx"], dtype=np.float64)
            pose = np.asarray(calibration["R_t_mat"], dtype=np.float64)
            floor_to_image = intrinsics @ pose[:, [0, 1, 3]]
            self.image_to_floor = np.linalg.inv(floor_to_image)

    @property
    def calibrated(self):
        return self.image_to_floor is not None

    def project(self, pixel, frame_shape):
        """Return (x, y) in floor-map metres, or None when not calibrated."""
        if not self.calibrated:
            return None
        u, v = map(float, pixel)
        frame_height, frame_width = frame_shape[:2]
        if self.image_width and self.image_height:
            u *= self.image_width / frame_width
            v *= self.image_height / frame_height

        floor = self.image_to_floor @ np.asarray([u, v, 1.0], dtype=np.float64)
        if abs(floor[2]) < 1e-9:
            return None
        x, y = float(floor[0] / floor[2]), float(floor[1] / floor[2])
        # Reject points projecting outside the building map or far behind a camera.
        if not (-1.0 <= x <= 32.0 and -1.0 <= y <= 18.0):
            return None
        return [x, y]
