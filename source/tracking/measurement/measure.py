"""Measures how far tracking/track finds a target that moved, and whether the frames it finds off lie below the least
confidence, on H.264 videos frames renders from scrolled stills, as document/MEASUREMENTS.md reports under "The reach
of the `planar` tracker" and "The `planar` tracker on rows drawn the same", and the confidence of the frames it tracks
on a recording of a screen, as it reports under "The confidence on a screen recording". Each FRAMES_HOME given has the
pack tracking installed, built from the tree measured.

  measure.py reach <frames> <home> <out dir> <pictures> <trackers>
      a run held still, the first frame, a change of speed and a steady speed, on each picture of the comma separated
      list (list, same, scatter) with each tracker of the comma separated list (planar, point)
  measure.py time <frames> <home>... <out dir>
      seconds to track a 1080p target over 108 frames, per home with planar and on the first home with point
  measure.py recording <frames> <home> <out dir> <recording> <top of the first bar>
      the frames tracked on each part of the scroll of the first list of a recording of recording.html, as recorded and
      made smaller by `frames transcode` at medium and low quality, with both trackers; the top of the first bar of the
      barcode is its y in the recording's pixels

A recording of recording.html is made on a Simulator: serve this folder (`python3 -m http.server 8765`), start
`xcrun simctl io <device> recordVideo --codec=h264 <path>`, open http://127.0.0.1:8765/recording.html in its Safari,
and once the page has scrolled both lists, end the recording with SIGINT, which finishes the file.
"""

import json
import math
import os
import statistics
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
# The rows of recording.html, the top of its barcode in the page's pixels, the barcode's centre from the recording's
# right edge, and the phases of each part of its scroll measured: held still, speeding up, steady, speeding up,
# steady, slowing, held still and the jump of one row after it, speeding up, steady, slowing, held still.
RECORDING_ROW = 130
RECORDING_CODE_TOP = 260
RECORDING_CODE_INSET = 43
RECORDING_PARTS = [[1], [2], [3], [4], [5], [6], [7, 8], [9], [10], [11], [12]]
LEAST = 0.91
TARGETS = {
    "list": [("line 46", [150, 798, 513, 46]), ("row 130", [20, 780, 1040, 130]), ("block 400", [20, 780, 1040, 400])],
    "same": [("line 46", [150, 798, 513, 46]), ("row 130", [20, 780, 1040, 130]), ("block 400", [20, 780, 1040, 400])],
    "scatter": [("strip 46", [150, 798, 513, 46]), ("strip 130", [20, 780, 1040, 130]), ("strip 400", [20, 780, 1040, 400])],
}


def plan():
    runs, offsets = [], []

    def add(kind, value, run):
        runs.append({"kind": kind, "value": value, "start": len(offsets), "offsets": run})
        offsets.extend(run)

    add("still", 0, [200] * 10)
    for distance in range(2, 202, 2):
        add("first", distance, [200, 200 + distance])
    for acceleration in range(2, 82, 2):
        count = max(k for k in range(1, 9) if acceleration * k * (k + 1) // 2 <= 700 or k == 1)
        add("speed", acceleration, [200 + acceleration * k * (k + 1) // 2 for k in range(count + 1)])
    for speed, keep in [(40, 20), (80, 10), (120, 3)]:
        position, velocity, run = 200, 0, [200]
        while velocity < speed:
            velocity = min(velocity + 8, speed)
            position += velocity
            run.append(position)
        for _ in range(keep):
            position += speed
            run.append(position)
        add("steady", speed, run)

    return runs, offsets


def draw(out):
    path = os.path.join(out, "draw")
    os.makedirs(out, exist_ok=True)
    subprocess.run(["swiftc", "-O", os.path.join(HERE, "draw.swift"), "-o", path], check=True)

    return path


def video(frames, home, name, kind, width, height, still, offsets, out):
    folder = os.path.join(out, name)
    os.makedirs(folder, exist_ok=True)
    with open(os.path.join(folder, "offsets.txt"), "w") as file:
        file.write("\n".join(str(offset) for offset in offsets))
    subprocess.run([draw(out), kind, str(width), str(height), str(still), os.path.join(folder, "offsets.txt"),
                    os.path.join(folder, "frames")], check=True)
    document = {
        "kind": "sequence", "format": {"size": [width, height], "fps": 30},
        "storyline": [{"id": "still", "kind": "media",
                       "media": {"kind": "imageSequence", "directory": os.path.join(folder, "frames"), "fps": 30}}],
    }
    with open(os.path.join(folder, "doc.json"), "w") as file:
        json.dump(document, file)
    path = os.path.join(folder, "video.mp4")
    subprocess.run([frames, "render", os.path.join(folder, "doc.json"), "-o", path, "--progress", "none"],
                   check=True, env=dict(os.environ, FRAMES_HOME=home), stdout=subprocess.DEVNULL)
    probe = subprocess.run([frames, "probe", "--frames", "--json", path], check=True, capture_output=True, text=True,
                           env=dict(os.environ, FRAMES_HOME=home))
    times = frame_times(json.loads(probe.stdout))
    assert len(times) == len(offsets), (len(times), len(offsets))
    print(f"{name}: {len(offsets)} frames, {os.path.getsize(path) * 8 / (len(offsets) / 30) / 1e6:.1f} Mbit/s",
          flush=True)

    return path, times


def frame_times(probe):
    return probe["frames"]


def track(frames, home, path, at, to, area, tracker):
    arguments = [frames, "tracking/track", path, "--at", f"{at:.6f}", "--area", json.dumps(area), "--tracker", tracker,
                 "--print", "report"]
    if to is not None:
        arguments += ["--to", f"{to:.6f}"]
    result = subprocess.run(arguments, capture_output=True, text=True, env=dict(os.environ, FRAMES_HOME=home))
    if result.returncode != 0:
        return None

    return json.loads(result.stdout)


def judge(report, times, run, area):
    """'.' where every frame of the run is tracked within 1 pixel at the least confidence or above, 'c' where every
    frame is tracked within 1 pixel and some below the least, 'L' where it is lost before the run's end with every frame
    tracked within 1 pixel, 'f<n>' where the frames off by more than 1 pixel, the largest by n, are all below the
    least, and 'x<n>' where one of them is at the least or above."""
    spans = [] if report is None else report["motion"]["spans"][0]
    samples = [sample for sample in spans if sample["time"] >= times[run["start"]] - 1e-4]
    low = [] if report is None else report["lowConfidence"]
    errors = []
    for index, sample in enumerate(samples[:len(run["offsets"])]):
        moved = run["offsets"][index] - run["offsets"][0]
        expected = (area[0] + area[2] / 2, area[1] + area[3] / 2 - moved)
        error = math.hypot(sample["position"][0] - expected[0], sample["position"][1] - expected[1])
        errors.append((error, any(first - 1e-4 <= sample["time"] <= last + 1e-4 for first, last in low)))
    off = [(error, below) for error, below in errors if error > 1]
    if off:
        return f"{'f' if all(below for _, below in off) else 'x'}{max(error for error, _ in off):.0f}"
    if len(samples) < len(run["offsets"]):
        return "L"

    return "c" if any(below for _, below in errors) else "."


def reach(frames, home, out, pictures, trackers):
    runs, offsets = plan()
    results = {}
    for picture in pictures:
        path, times = video(frames, home, picture, picture, 1080, 1920, 3980, offsets, out)
        jobs = []
        for run in runs:
            for target, area in TARGETS[picture]:
                if run["kind"] == "steady":
                    area = [area[0], area[1] + 650, area[2], area[3]]
                for tracker in trackers:
                    last = run["start"] + len(run["offsets"]) - 1
                    jobs.append((run, target, area, tracker, times[run["start"]] + 0.001, times[last] + 0.001))
        with ThreadPoolExecutor(4) as pool:
            marks = list(pool.map(
                lambda job: judge(track(frames, home, path, job[4], job[5], job[2], job[3]), times, job[0], job[2]),
                jobs))
        for job, mark in zip(jobs, marks):
            key = f"{picture} | {job[1]} | {job[3]} | {job[0]['kind']}"
            results.setdefault(key, []).append((job[0]["value"], mark))
    with open(os.path.join(out, f"reach-{'-'.join(pictures)}.json"), "w") as file:
        json.dump(results, file, indent=1)
    for key, marks in results.items():
        largest = 0
        for value, mark in marks:
            if mark != ".":
                break
            largest = value
        print(f"{key}: {largest} | " + " ".join(f"{value}{mark}" for value, mark in marks), flush=True)


def timing(frames, homes, out):
    offsets = [4 * index for index in range(108)]
    path, times = video(frames, homes[0], "timing", "scatter", 1920, 1080, 1080 + 4 * 108, offsets, out)
    area = [600, 600, 640, 200]
    for round in range(3):
        for home in homes:
            for tracker in ("point", "planar"):
                if tracker == "point" and home != homes[0]:
                    continue
                begin = time.monotonic()
                motion = track(frames, home, path, times[0] + 0.001, None, area, tracker)
                seconds = time.monotonic() - begin
                count = 0 if motion is None else len(motion["spans"][0])
                print(f"round {round} {os.path.basename(home)} {tracker}: {seconds:.2f} s, {count} frames",
                      flush=True)


def recording_lists(truth):
    """The frames of each list the page scrolled, each part of the scroll measured, as {time, offset, phase}."""
    lists, current, previous = [], None, None
    for row in truth:
        if row["phase"] is None:
            previous = None
            continue
        if row["phase"] == 1 and previous == 0:
            current = []
            lists.append(current)
        if current is not None and row["phase"] not in (0, 15):
            current.append(row)
        previous = row["phase"]

    return lists


def recording(frames, home, out, path, bar_top):
    os.makedirs(out, exist_ok=True)
    decode = os.path.join(out, "decode")
    subprocess.run(["swiftc", "-O", os.path.join(HERE, "decode.swift"), "-o", decode], check=True)
    env = dict(os.environ, FRAMES_HOME=home)
    videos = [("as recorded", path)]
    for quality in ("medium", "low"):
        smaller = os.path.join(out, f"{quality}.mp4")
        subprocess.run([frames, "transcode", path, "-o", smaller, "--quality", quality, "--codec", "h264"], check=True,
                       env=env, stdout=subprocess.DEVNULL)
        videos.append((quality, smaller))
    probe = json.loads(subprocess.run([frames, "probe", "--json", path], check=True, capture_output=True, text=True,
                                      env=env).stdout)
    width = probe["size"][0]
    page_top = bar_top - RECORDING_CODE_TOP
    for name, video in videos:
        lines = subprocess.run([decode, video, str(bar_top), str(width - RECORDING_CODE_INSET)], check=True,
                               capture_output=True, text=True).stdout.splitlines()
        parts = recording_lists([json.loads(line) for line in lines])[0]
        jobs = []
        for phases in RECORDING_PARTS:
            samples = [row for row in parts if row["phase"] in phases]
            first, last = samples[0]["offset"], samples[-1]["offset"]
            row = math.ceil((min(300 + last - first, 2250) - page_top + first) / RECORDING_ROW)
            top = page_top + RECORDING_ROW * row - first
            for target, area in [("row", [20, top, 1080, RECORDING_ROW]), ("line", [150, top + 20, 420, 52])]:
                for tracker in ("planar", "point"):
                    if (target, tracker) != ("row", "point"):
                        jobs.append((target, area, tracker, samples))

        def work(job):
            target, area, tracker, samples = job
            report = track(frames, home, video, samples[0]["time"] + 0.001, samples[-1]["time"] + 0.001, area,
                           tracker)
            offsets = {round(row["time"], 4): row["offset"] for row in samples}
            tracked = []
            if report is not None:
                motion = [sample for span in report["motion"]["spans"] for sample in span]
                for sample, confidence in zip(motion, report["confidence"]):
                    offset = offsets.get(round(sample["time"], 4))
                    if offset is None or abs(sample["time"] - samples[0]["time"]) < 1e-3:
                        continue
                    moved = offset - samples[0]["offset"]
                    error = math.hypot(sample["position"][0] - area[0] - area[2] / 2,
                                       sample["position"][1] - area[1] - area[3] / 2 + moved)
                    tracked.append((error, confidence))

            return tracker, len(samples) - 1, tracked

        with ThreadPoolExecutor(4) as pool:
            results = list(pool.map(work, jobs))
        for tracker in ("planar", "point"):
            ran = [(count, tracked) for kind, count, tracked in results if kind == tracker]
            asked = sum(count for count, _ in ran)
            right = [confidence for _, tracked in ran for error, confidence in tracked if error <= 3]
            off = [confidence for _, tracked in ran for error, confidence in tracked if error > 3]
            print(f"{name} | {tracker} | {len(right)} of {asked} | lowest {min(right):.3f} | "
                  f"below {LEAST}: {sum(confidence < LEAST for confidence in right)} | off {len(off)}", flush=True)


if __name__ == "__main__":
    if sys.argv[1] == "reach":
        reach(sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5].split(","), sys.argv[6].split(","))
    elif sys.argv[1] == "recording":
        recording(sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5], int(sys.argv[6]))
    else:
        timing(sys.argv[2], sys.argv[3:-1], sys.argv[-1])
