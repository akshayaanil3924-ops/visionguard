"""Compare ID tracking quality from the trace files written by visionguard.py.

Usage:
    python score_tracks.py stitch_trace_cam1_bytetrack_custom.csv stitch_trace_cam1_botsort_reid.csv
    python score_tracks.py trace_a.csv trace_b.csv --people 4      # you counted 4 real people in the video

Only compare runs of the SAME video. Fewer new IDs after the warm-up = more stable IDs.
"""
import argparse, csv, statistics
from collections import defaultdict

def load(path):
    persons, events = [], []
    with open(path, newline="") as f:
        for row in csv.reader(f):
            if not row or row[0] == "kind":
                continue
            if row[0] == "person":
                persons.append((float(row[1]), int(row[2]), int(row[3])))       # t, tracker id, stable id
            elif row[0] == "event":
                events.append(row[-1])
    return persons, events

def lifetimes(pairs):
    first, last = {}, {}
    for t, i in pairs:
        first.setdefault(i, t); last[i] = t
    return first, {i: last[i] - first[i] for i in first}

def score(path, warmup, short, people):
    persons, events = load(path)
    if not persons:
        return None
    duration = max(t for t, _, _ in persons)
    raw_first, raw_life = lifetimes([(t, r) for t, r, _ in persons])
    st_first, st_life = lifetimes([(t, s) for t, _, s in persons])
    per_frame = defaultdict(set)
    for t, _, s in persons:
        per_frame[t].add(s)
    minutes = max((duration - warmup) / 60.0, 1e-9)
    births = sum(1 for t in st_first.values() if t > warmup)
    out = {
        "video length (s)": round(duration, 1),
        "avg people per frame": round(statistics.mean(len(v) for v in per_frame.values()), 2),
        "tracker IDs used": len(raw_first),
        "stable IDs used": len(st_first),
        f"new stable IDs after {warmup:.0f}s": births,
        "new stable IDs per minute": round(births / minutes, 1),
        f"short stable tracks (<{short:.0f}s)": sum(1 for v in st_life.values() if v < short),
        "median stable lifetime (s)": round(statistics.median(st_life.values()), 1),
        "IDs re-attached by stitcher": sum("re-attached" in e for e in events),
        "swaps repaired": sum("swap repaired" in e for e in events),
    }
    if people:
        out[f"extra IDs vs {people} real people"] = len(st_first) - people
    return out

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("traces", nargs="+")
    ap.add_argument("--warmup", type=float, default=10.0, help="seconds ignored while people first appear")
    ap.add_argument("--short", type=float, default=2.0, help="tracks shorter than this are counted as junk")
    ap.add_argument("--people", type=int, default=0, help="real number of different people in the video")
    a = ap.parse_args()
    results = [(p, score(p, a.warmup, a.short, a.people)) for p in a.traces]
    results = [(p, r) for p, r in results if r]
    if not results:
        raise SystemExit("No person rows found - did visionguard.py run on a video with people?")
    keys = list(results[0][1].keys())
    w = max(len(k) for k in keys) + 2
    names = [p.replace("stitch_trace_", "").replace(".csv", "")[:26] for p, _ in results]
    print(" " * w + "".join(f"{n:>28}" for n in names))
    for k in keys:
        print(f"{k:<{w}}" + "".join(f"{str(r[k]):>28}" for _, r in results))
    if len(results) > 1:
        key = "new stable IDs per minute"
        best = min(results, key=lambda pr: pr[1][key])
        print(f"\nFewest ID changes: {best[0]}  ({best[1][key]} new IDs/min after warm-up)")
        print("Lower is better. Compare runs of the same video only.")