"""Conservative, server-shared association of local IDs across camera views."""

import math
import threading


class CrossCameraAssociator:
    """Join local tracks only when time, floor position, and appearance agree."""

    def __init__(self, sync_window_s=4.0, max_floor_distance_m=2.5,
                 min_color_similarity=0.35, same_camera_guard_s=1.0):
        self.sync_window_s = sync_window_s
        self.max_floor_distance_m = max_floor_distance_m
        self.min_color_similarity = min_color_similarity
        self.same_camera_guard_s = same_camera_guard_s
        self.lock = threading.Lock()
        self.local_to_global = {}
        self.tracks = {}
        self.next_id = 1

    @staticmethod
    def _similarity(a, b):
        if not a or not b or len(a) != len(b):
            return None
        if len(a) == 512:
            norm_a = math.sqrt(sum(v * v for v in a))
            norm_b = math.sqrt(sum(v * v for v in b))
            if norm_a <= 0 or norm_b <= 0:
                return None
            return sum(x * y for x, y in zip(a, b)) / (norm_a * norm_b)
        total_a, total_b = sum(a), sum(b)
        if total_a <= 0 or total_b <= 0:
            return None
        # Histograms are normalized again to tolerate rounding in the HTTP payload.
        a = [v / total_a for v in a]
        b = [v / total_b for v in b]
        return sum(min(x, y) for x, y in zip(a, b))

    def _candidate(self, sequence, camera_id, local_id, timestamp, world, appearance, used):
        choices = []
        for gid, track in self.tracks.items():
            if track["sequence"] != sequence or gid in used:
                continue

            # A global ID cannot represent two simultaneous people in one view.
            same_camera = [o for o in track["observations"] if o["camera_id"] == camera_id]
            if any(o["local_id"] != local_id
                   and abs(timestamp - o["time"]) <= self.same_camera_guard_s
                   for o in same_camera):
                continue

            cross_view = [o for o in track["observations"] if o["camera_id"] != camera_id]
            if not cross_view:
                continue
            prior = min(cross_view, key=lambda o: abs(timestamp - o["time"]))
            dt = abs(timestamp - prior["time"])
            if dt > self.sync_window_s:
                continue
            if world is None or prior["world"] is None:
                continue
            distance = math.dist(world, prior["world"])
            if distance > self.max_floor_distance_m:
                continue

            similarity = self._similarity(appearance, prior["appearance"])
            if similarity is None or similarity < self.min_color_similarity:
                continue
            score = 0.65 * (distance / self.max_floor_distance_m) + 0.35 * (1.0 - similarity)
            choices.append((score, gid))
        return min(choices)[1] if choices else None

    def associate(self, payload):
        sequence = str(payload.get("sequence_id", "default"))
        camera_id = str(payload.get("camera_id", "cam1"))
        camera_name = str(payload.get("camera_name", camera_id))
        timestamp = float(payload.get("video_time", 0.0))
        observations = payload.get("observations", [])
        result = {}

        with self.lock:
            used = set()
            for item in observations:
                local_id = str(item["local_id"])
                key = (sequence, camera_id, local_id)
                gid = self.local_to_global.get(key)
                if gid is None:
                    gid = self._candidate(
                        sequence, camera_id, local_id, timestamp, item.get("world"),
                        item.get("appearance"), used)
                if gid is None:
                    gid = f"G{self.next_id}"
                    self.next_id += 1
                    self.tracks[gid] = {
                        "sequence": sequence,
                        "observations": [],
                        "current_local": {},
                    }
                self.local_to_global[key] = gid
                used.add(gid)
                track = self.tracks[gid]
                track["current_local"][camera_id] = local_id
                track["observations"].append({
                    "camera_id": camera_id,
                    "camera_name": camera_name,
                    "local_id": local_id,
                    "time": timestamp,
                    "world": item.get("world"),
                    "appearance": item.get("appearance"),
                })
                # Keep enough recent observations for asynchronous camera handoffs.
                track["observations"] = track["observations"][-24:]
                result[local_id] = gid

        return result
