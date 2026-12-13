import cv2
import numpy as np
from pathlib import Path


class IdStitcher:
    """Keeps each person's ID stable on top of the tracker.

    ByteTrack only uses motion, so it fails in two ways:
      1. A person is lost for a moment and comes back with a NEW id.
         -> we re-attach the new id to a recently lost person when they reappear
            in a plausible place and their clothing colours match.
      2. Two people walk past each other and the tracker SWAPS their ids.
         -> we compare each person's colours with what we learned about each id
            while they were alone, and swap the ids back when the colours say so.

    Very small (far away) detections are ignored: they flicker and create junk ids.
    Set debug=True to print why an id was (not) re-attached.
    """

    def __init__(self, max_gap_s=8.0, speed=1.5, min_similarity=0.55, solo_similarity=0.60,
                 edge_similarity=0.70, min_height_frac=0.06, swap_margin=0.5, debug=False, trace=None):
        self.max_gap_s = max_gap_s              # forget people lost for longer than this
        self.speed = speed                      # walking speed in body-heights per second
        self.min_similarity = min_similarity    # appearance match needed when several people are possible
        self.solo_similarity = solo_similarity  # appearance match needed when there is only one candidate
        self.edge_similarity = edge_similarity  # strong appearance match needed after a long gap or edge return
        self.min_height_frac = min_height_frac  # ignore people shorter than this fraction of the frame (0 = off)
        self.swap_margin = swap_margin          # how much better the swapped colours must match
        self.debug = debug
        self._trace = open(trace, "w") if trace else None      # optional CSV log of every decision
        if self._trace:
            self._trace.write("kind,t,tracker_id,stable_id,x1,y1,x2,y2,note\n")
        self.alias = {}                         # tracker id -> stable id
        self.active = {}                        # stable id -> {"box", "hist", "t", "edge"}
        self.near_t = {}                        # (tracker id, tracker id) -> last time they were close
        self.raw_of = {}                        # stable id -> tracker id it has right now (for on-screen debugging)
        self.next_id = 1
        self.reid_session = None
        self.reid_input = None
        reid_path = Path(__file__).resolve().with_name("yolo26n-reid.onnx")
        if reid_path.is_file():
            try:
                import onnxruntime as ort
                options = ort.SessionOptions()
                options.intra_op_num_threads = 1
                self.reid_session = ort.InferenceSession(
                    str(reid_path), sess_options=options, providers=["CPUExecutionProvider"])
                self.reid_input = self.reid_session.get_inputs()[0].name
                if self.debug:
                    print("ID stitcher: using yolo26n-reid.onnx appearance embeddings")
            except Exception as exc:
                if self.debug:
                    print(f"ID stitcher: ReID model unavailable; using color histograms ({exc})")

    def _log(self, t, msg, raw="", sid=""):
        if self.debug:
            print(f"[stitch t={t:5.1f}s] {msg}")
        if self._trace:
            self._trace.write(f'event,{t:.2f},{raw},{sid},,,,,"{msg}"\n')

    # ---------------- helpers ----------------
    @staticmethod
    def _smooth(h):
        """Blur the histogram a little so small colour shifts (light, noise) still overlap."""
        h = 0.5 * h + 0.25 * np.roll(h, 1, 0) + 0.25 * np.roll(h, -1, 0)      # hue wraps around
        for ax in (1, 2):
            pad = [(1, 1) if k == ax else (0, 0) for k in range(3)]
            p = np.pad(h, pad, mode="edge")
            def cut(a, b):
                return p[tuple(slice(a, b) if k == ax else slice(None) for k in range(3))]
            h = 0.25 * cut(0, -2) + 0.5 * cut(1, -1) + 0.25 * cut(2, None)
        return h / max(float(h.sum()), 1e-9)

    def _hist(self, frame, box):
        """Compute a person-ReID embedding, falling back to a torso color histogram."""
        x1, y1, x2, y2 = box
        h, w = y2 - y1, x2 - x1
        if h < 20 or w < 8:
            return None
        patch = frame[max(0, y1):min(frame.shape[0], y2),
                      max(0, x1):min(frame.shape[1], x2)]
        if patch.size == 0:
            return None
        if self.reid_session is not None:
            target = 448
            scale = min(target / patch.shape[1], target / patch.shape[0])
            rw = max(1, int(round(patch.shape[1] * scale)))
            rh = max(1, int(round(patch.shape[0] * scale)))
            resized = cv2.resize(patch, (rw, rh), interpolation=cv2.INTER_LINEAR)
            canvas = np.full((target, target, 3), 114, dtype=np.uint8)
            ox, oy = (target - rw) // 2, (target - rh) // 2
            canvas[oy:oy + rh, ox:ox + rw] = resized
            rgb = cv2.cvtColor(canvas, cv2.COLOR_BGR2RGB)
            tensor = np.transpose(rgb.astype(np.float32) / 255.0, (2, 0, 1))[None]
            try:
                embedding = self.reid_session.run(None, {self.reid_input: tensor})[0][0]
                norm = float(np.linalg.norm(embedding))
                if norm > 1e-9:
                    return (embedding / norm).astype(np.float32)
            except Exception as exc:
                if self.debug:
                    print(f"ID stitcher: ReID inference failed; using color histogram ({exc})")
        patch = frame[max(0, y1 + int(0.2 * h)):max(0, y1 + int(0.6 * h)),
                      max(0, x1 + int(0.25 * w)):max(0, x2 - int(0.25 * w))]
        if patch.shape[0] < 4 or patch.shape[1] < 3:
            return None
        hsv = cv2.cvtColor(patch, cv2.COLOR_BGR2HSV)
        hist = cv2.calcHist([hsv], [0, 1, 2], None, [8, 4, 4], [0, 180, 0, 256, 0, 256])
        hist = hist / max(float(hist.sum()), 1e-9)
        return self._smooth(hist.astype(np.float32))

    @staticmethod
    def _sim(a, b):
        """Cosine similarity for ReID embeddings or intersection for color histograms."""
        if a is None or b is None or a.shape != b.shape:
            return None
        if len(a) == 512 and len(b) == 512:
            return float(np.dot(a, b) / max(float(np.linalg.norm(a) * np.linalg.norm(b)), 1e-9))
        return float(np.minimum(a, b).sum())

    def _best_similarity(self, appearance, info):
        """Compare with several clear views so pose/scale changes don't erase an ID."""
        candidates = info.get("gallery") or [info.get("hist")]
        scores = [self._sim(appearance, sample) for sample in candidates]
        scores = [score for score in scores if score is not None]
        return max(scores) if scores else None

    @staticmethod
    def _center(box):
        return (box[0] + box[2]) / 2.0, (box[1] + box[3]) / 2.0

    @staticmethod
    def _near(a, b, e=0.15):
        """True if the two boxes touch or overlap (each grown by 15 %)."""
        aw, ah, bw, bh = a[2] - a[0], a[3] - a[1], b[2] - b[0], b[3] - b[1]
        return not (a[2] + e * aw < b[0] - e * bw or b[2] + e * bw < a[0] - e * aw or
                    a[3] + e * ah < b[1] - e * bh or b[3] + e * bh < a[1] - e * ah)

    @staticmethod
    def _at_edge(box, shape, m=0.02):
        H, W = shape[:2]
        return box[0] <= m * W or box[2] >= (1 - m) * W or box[1] <= m * H or box[3] >= (1 - m) * H

    def _remember(self, sid, box, hist, t, learn, edge):
        old = self.active.get(sid)
        if old is None or old["hist"] is None:
            new_hist = hist
        elif (learn and hist is not None and old["hist"].shape == hist.shape and
              (self._sim(hist, old["hist"]) or 0.0) >= 0.50):
            new_hist = 0.7 * old["hist"] + 0.3 * hist     # adapt slowly; only learn when alone
            if len(new_hist) == 512:
                new_hist = new_hist / max(float(np.linalg.norm(new_hist)), 1e-9)
        else:
            new_hist = old["hist"]
        gallery = list(old.get("gallery", [])) if old else []
        gallery_t = old.get("gallery_t", -1e9) if old else -1e9
        if hist is not None and (not gallery or (learn and t - gallery_t >= 1.5)):
            if not gallery or gallery[-1].shape == hist.shape:
                gallery.append(hist.copy())
                gallery_t = t
                if len(gallery) > 220:
                    gallery = [gallery[0]] + gallery[-219:]
        vel = (0.0, 0.0)                                   # walking velocity in px/s
        if old is not None:
            vel = old["vel"]
            dt = t - old["t"]
            if 0 < dt <= 0.5:                              # seen on consecutive frames: update the estimate
                (cx, cy), (ox, oy) = self._center(box), self._center(old["box"])
                vel = (0.6 * vel[0] + 0.4 * (cx - ox) / dt, 0.6 * vel[1] + 0.4 * (cy - oy) / dt)
        self.active[sid] = {"box": box, "hist": new_hist, "gallery": gallery,
                            "gallery_t": gallery_t, "t": t, "edge": edge, "vel": vel}

    def appearance_for(self, stable_id):
        """Return the current ReID embedding or fallback color histogram as JSON-safe values."""
        info = self.active.get(stable_id)
        if info is None or info.get("hist") is None:
            return None
        return info["hist"].reshape(-1).astype(float).tolist()

    # ---------------- main entry ----------------
    def update(self, frame, people, t):
        """people: [(tracker_id, x1, y1, x2, y2)]  ->  same list with stable ids.
        t: current time in seconds (video time)."""
        min_h = self.min_height_frac * frame.shape[0]
        recs = []
        for tid, x1, y1, x2, y2 in people:
            if (y2 - y1) < min_h:
                continue
            box = (x1, y1, x2, y2)
            recs.append({"raw": tid, "box": box, "hist": self._hist(frame, box), "sid": None,
                         "edge": self._at_edge(box, frame.shape)})
        for r in recs:
            r["crowded"] = any(self._near(r["box"], o["box"]) for o in recs if o is not r)

        # 1) ids the tracker kept
        seen, fresh = set(), []
        for r in recs:
            sid = self.alias.get(r["raw"])
            info = self.active.get(sid) if sid is not None else None
            gap = t - info["t"] if info is not None else float("inf")
            similarity = self._best_similarity(r["hist"], info) if info is not None else None
            # A tracker can recycle or switch a raw ID after a long loss. Keep an
            # established ID for continuous tracks, but verify appearance after gaps.
            alias_is_valid = (info is not None and (
                (gap <= 2.0 and (similarity is None or similarity >= 0.35)) or
                 (2.0 < gap <= 8.0 and similarity is not None and
                 similarity >= self.min_similarity) or
                (gap > 8.0 and similarity is not None and
                 similarity >= self.edge_similarity)
            ))
            if sid is not None and sid not in seen and alias_is_valid:
                r["sid"] = sid
                seen.add(sid)
            else:
                if sid is not None and not alias_is_valid:
                    self._log(t, f"tracker id {r['raw']} appearance no longer fits ID {sid}; checking as a new track",
                              r["raw"], sid)
                fresh.append(r)

        # 2) new tracker ids: could this be someone who was lost a moment ago?
        lost = {sid: info for sid, info in self.active.items()
                if sid not in seen and 0 < t - info["t"] <= self.max_gap_s}
        feasible = {}                                   # fresh index -> list of candidate dicts
        long_gap_scores = {}                            # require one clearly best ReID match
        why_not = {}
        for i, r in enumerate(fresh):
            cx, cy = self._center(r["box"])
            h_new = r["box"][3] - r["box"][1]
            feasible[i], why_not[i] = [], []
            for sid, info in lost.items():
                lx, ly = self._center(info["box"])
                h_old = info["box"][3] - info["box"][1]
                gap = t - info["t"]
                similarity = self._best_similarity(r["hist"], info)
                if similarity is None:
                    why_not[i].append(f"ID {sid}: appearance unavailable")
                    continue
                size_ratio = h_new / max(h_old, 1)
                if gap <= 8.0 and not 0.4 <= size_ratio <= 2.5:
                    why_not[i].append(f"ID {sid}: size changed too much")
                    continue
                if gap > 8.0 and not 0.15 <= size_ratio <= 8.0:
                    why_not[i].append(f"ID {sid}: size changed too much")
                    continue
                same_edge = bool(info["edge"] and r["edge"])
                if gap > 8.0:
                    adjusted_similarity = similarity + (0.12 if same_edge else 0.0)
                    long_gap_scores.setdefault(i, []).append((adjusted_similarity, similarity, sid))
                    long_gap_floor = 0.40 if same_edge else 0.52
                else:
                    long_gap_floor = self.edge_similarity
                if gap > 8.0 and similarity < long_gap_floor:
                    why_not[i].append(f"ID {sid}: long-gap appearance match too weak "
                                      f"({similarity:.2f} < {long_gap_floor:.2f})")
                    continue
                allowed = max(h_new, h_old) * (1.5 + self.speed * min(gap, 8.0))
                dist = ((cx - lx) ** 2 + (cy - ly) ** 2) ** 0.5
                jump = dist > allowed
                if jump and not (info["edge"] and r["edge"]) and gap <= 8.0:
                    why_not[i].append(f"ID {sid}: too far ({dist:.0f}px > {allowed:.0f}px after {gap:.1f}s)")
                    continue
                px = lx + info["vel"][0] * min(gap, 4.0)         # where they should be if they kept walking
                py = ly + info["vel"][1] * min(gap, 4.0)
                pred = ((cx - px) ** 2 + (cy - py) ** 2) ** 0.5
                pred_scale = max(h_new, h_old) * (0.7 + 0.5 * gap)
                feasible[i].append({"sid": sid, "sim": similarity, "dist": dist,
                                    "allowed": allowed, "gap": gap, "jump": jump,
                                    "same_edge": same_edge,
                                    "pred": min(pred / pred_scale, 1.0)})
        for i, scores in long_gap_scores.items():
            ranked = sorted(scores, reverse=True)
            if not ranked or ranked[0][0] < 0.52 or (
                    len(ranked) > 1 and ranked[0][0] - ranked[1][0] < 0.04):
                feasible[i] = [c for c in feasible.get(i, []) if c["gap"] <= 8.0]
                why_not[i].append("long-gap appearance match is not distinctive enough")
            else:
                best_sid = ranked[0][2]
                feasible[i] = [c for c in feasible.get(i, [])
                                if c["gap"] <= 8.0 or c["sid"] == best_sid]
        per_lost = {}
        for i in feasible:
            for c in feasible[i]:
                per_lost[c["sid"]] = per_lost.get(c["sid"], 0) + 1

        pairs = []
        for i, cands in feasible.items():
            for c in cands:
                solo = len(cands) == 1 and per_lost[c["sid"]] == 1
                if c["gap"] > 8.0:
                    need = 0.40 if c["same_edge"] else 0.52
                else:
                    need = self.solo_similarity if solo else self.min_similarity
                if c["jump"] and c["gap"] <= 8.0:
                    need = max(need, self.edge_similarity)        # came back via a different edge
                if c["sim"] is None:
                    why_not[i].append(f"ID {c['sid']}: appearance unavailable; keeping a new ID")
                    continue
                sim = c["sim"]
                if sim < need:
                    why_not[i].append(f"ID {c['sid']}: appearance differs ({sim:.2f} < {need:.2f})")
                    continue
                pairs.append((sim - 0.1 * min(c["dist"] / c["allowed"], 1.0) - 0.3 * c["pred"], i, c))
        pairs.sort(key=lambda p: p[0], reverse=True)
        used_new, used_sid = set(), set()
        for score, i, c in pairs:
            if i in used_new or c["sid"] in used_sid:
                continue
            used_new.add(i); used_sid.add(c["sid"])
            fresh[i]["sid"] = c["sid"]
            self.alias[fresh[i]["raw"]] = c["sid"]
            seen.add(c["sid"])
            sim_txt = "n/a" if c["sim"] is None else f"{c['sim']:.2f}"
            self._log(t, f"tracker id {fresh[i]['raw']} re-attached to ID {c['sid']} "
                         f"(gap {c['gap']:.1f}s, moved {c['dist']:.0f}px, appearance {sim_txt})",
                      fresh[i]["raw"], c["sid"])

        # 3) nobody matched: genuinely new person
        for i, r in enumerate(fresh):
            if i in used_new:
                continue
            r["sid"] = self.next_id
            self.alias[r["raw"]] = self.next_id
            seen.add(self.next_id)
            reasons = "; ".join(why_not[i]) if why_not[i] else ("nobody was lost in the last %.0fs" % self.max_gap_s
                                                               if not lost else "no candidate")
            self._log(t, f"NEW ID {self.next_id} for tracker id {r['raw']}: {reasons}", r["raw"], self.next_id)
            self.next_id += 1

        # 4) undo id swaps between people who were recently next to each other
        for i in range(len(recs)):
            for j in range(i + 1, len(recs)):
                a, b = recs[i], recs[j]
                key = tuple(sorted((a["raw"], b["raw"])))
                if self._near(a["box"], b["box"]):
                    self.near_t[key] = t
                if t - self.near_t.get(key, -1e9) > 2.0:
                    continue
                ra, rb = self.active.get(a["sid"]), self.active.get(b["sid"])
                if ra is None or rb is None:
                    continue
                s_aa, s_bb = self._sim(a["hist"], ra["hist"]), self._sim(b["hist"], rb["hist"])
                s_ab, s_ba = self._sim(a["hist"], rb["hist"]), self._sim(b["hist"], ra["hist"])
                if None in (s_aa, s_bb, s_ab, s_ba):
                    continue
                if (s_ab + s_ba) - (s_aa + s_bb) > self.swap_margin and min(s_ab, s_ba) > self.min_similarity:
                    self._log(t, f"swap repaired: IDs {a['sid']} and {b['sid']}", a["raw"], a["sid"])
                    a["sid"], b["sid"] = b["sid"], a["sid"]
                    self.alias[a["raw"]], self.alias[b["raw"]] = a["sid"], b["sid"]

        # 5) remember and output
        out = []
        for r in recs:
            self._remember(r["sid"], r["box"], r["hist"], t, learn=not r["crowded"], edge=r["edge"])
            out.append((r["sid"], *r["box"]))
        self.raw_of = {r["sid"]: r["raw"] for r in recs}
        if self._trace:
            for r in recs:
                self._trace.write(f"person,{t:.2f},{r['raw']},{r['sid']},{r['box'][0]},{r['box'][1]},"
                                  f"{r['box'][2]},{r['box'][3]},{'crowded' if r['crowded'] else ''}\n")
            self._trace.flush()
        for sid in [s for s, info in self.active.items() if t - info["t"] > self.max_gap_s]:
            del self.active[sid]
        self.near_t = {k: v for k, v in self.near_t.items() if t - v <= 2.0}
        return out
