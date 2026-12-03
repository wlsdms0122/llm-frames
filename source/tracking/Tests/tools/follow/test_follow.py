"""Checks the tool tracking/follow of the pack `tracking` against frames output recorded in `fixtures/`, so it
runs without frames and without the tracker.

Run from the repository root: python3 -m unittest discover -s source/tracking/Tests/tools/follow

The documents of `fixtures/` name their media under `/media`, and each `*.calls.json` holds the frames commands the
tool ran on its document, `timeline`, `probe --frames` and `tracking/track` among them, with what each printed, the
document it asks about written as `<document>`, and each `*.expected.json` the document as the tool filled it. They
are recorded from the real frames and the real tool by `source/tool-support/recording/record.sh`, which renders the
media from the documents of `source/tool-support/recording/media/`: `moving.mp4`, a 3 second 640 by 360 video at 25
frames a second of an orange card with a white stroke, labelled `Card`, that moves right over a dark solid, under a
title `Total 42,000` that is hidden from 1.6 to 1.88 seconds and from 2.12 to 2.4, `moving-frames`, an image sequence
of its 75 frames, read at 25 frames a second, and `board.png`, a still. The `point` tracker tracks the card to the
first and to the last frame, and the title's area, written on the frame at 2 seconds, only from 1.88 to 2.08, since
it loses a target on the first frame that does not show it. The video fixture is recorded with no tracker and with
each tracker as the tracker of the run, and holds an `ocr/find-text` request beside the `tracking/follow` ones, which
the tool leaves as written.
"""

import contextlib
import copy
import io
import json
import math
import os
import shlex
import shutil
import stat
import sys
import tempfile
import unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
GAPS = ("hide", "hold", "interpolate")
FIXTURES = os.path.join(HERE, "fixtures")
PROGRAM = os.path.join(HERE, os.pardir, os.pardir, os.pardir, os.pardir, os.pardir, "packs", "tracking", "tools", "follow", "follow")
sys.path.insert(0, os.path.join(HERE, os.pardir, os.pardir, os.pardir, os.pardir, "tool-support", "recording"))
import recording
import tool_support
tool = recording.load(PROGRAM, "frames_follow")
Replay = recording.replay(tool.Frames)


def fixture(name):
    with open(os.path.join(FIXTURES, name), encoding="utf-8") as file:
        return json.load(file)


def samples(motion):
    """The samples of motion data, in time order."""
    return [sample for span in motion["spans"] for sample in span]


def sample_at(motion, time):
    return next(sample for sample in samples(motion) if sample["time"] == time)


class Case(unittest.TestCase):
    def setUp(self):
        self.original = tool.Frames
        tool.Frames = Replay
        Replay.log = []
        Replay.lines = []

    def tearDown(self):
        tool.Frames = self.original

    def run_document(self, document, calls, *options):
        return self.run_with_report(document, calls, *options)[0]

    def run_with_report(self, document, calls, *options):
        """The filled document and the report of each request filled."""
        Replay.calls = calls
        path = os.path.join(self.directory(), "document.json")
        with open(path, "w", encoding="utf-8") as file:
            json.dump(document, file)
        filled, _, report = tool.run([path, *options], "frames")
        return filled, report

    def directory(self):
        directory = tempfile.mkdtemp(prefix="follow-test-")
        self.addCleanup(shutil.rmtree, directory, True)
        return directory

    def stop(self, document, calls=None):
        with self.assertRaises(tool.Stop) as raised:
            self.run_document(document, calls or [])
        return str(raised.exception)

    def commands(self, name):
        return [arguments for arguments in Replay.log if arguments[0] == name]


class Recorded(Case):
    def setUp(self):
        super().setUp()
        self.result = self.run_document(fixture("video.json"), fixture("video.calls.json"))
        self.clips = {clip["id"]: clip for clip in self.result["storyline"][0]["connected"]}

    def test_video(self):
        # Given a shot with a box, a title, a corner pin and a rect whose motions are requests, a ocr/find-text request,
        # and an image sequence
        # When the tool runs
        # Then every motion request is the motion data frames printed, and nothing else of the document changes
        self.assertEqual(self.result, fixture("video.expected.json"))

    def test_own_area_on_instant(self):
        # Given a box from 0.4 seconds whose motion request names its area as the target
        box = self.clips["box"]["motion"]

        # Then its own area is tracked from the frame its instant shows, to the first and to the last frame tracked, in
        # one span whose sample on that frame is the area's centroid, its scale 1 and its rotation 0, with no quad
        self.assertEqual(box["time"], 0.4)
        self.assertEqual(sample_at(box, 0.4), {"time": 0.4, "position": [188, 246], "scale": 1, "rotation": 0})
        self.assertEqual(len(box["spans"]), 1)
        self.assertIn(["timeline", "<document>", "--at", "0.4", "--json"], Replay.log)
        tracks = [arguments for arguments in self.commands("tracking/track") if "[124, 202, 128, 88]" in arguments and "/media/moving.mp4" in arguments]
        self.assertEqual([arguments[arguments.index("--to") + 1] for arguments in tracks], ["0", "2.96"])
        times = [sample["time"] for sample in samples(box)]
        self.assertEqual(times, sorted(set(times)))
        self.assertEqual((times[0], times[-1], len(times)), (0, 2.96, 75))

    def test_area_request(self):
        # Given a title whose motion request's target is an area, the same one the box writes
        # Then it is tracked as the box's area is, with one run of tracking/track for both
        self.assertEqual(self.clips["label"]["motion"], self.clips["box"]["motion"])
        self.assertEqual(len(self.commands("tracking/track")), 8)

    def test_corner_pin(self):
        # Given a clip from 1 second whose motion request names its corner pin as the target
        pin = self.clips["pin"]["motion"]

        # Then its quadrilateral is tracked with --quad from the frame its instant shows, and with the point tracker its
        # samples hold no quad
        self.assertEqual(pin["time"], 1)
        self.assertIn(["timeline", "<document>", "--at", "1", "--json"], Replay.log)
        self.assertIn(
            ["tracking/track", "/media/moving.mp4", "--at", "1", "--quad", "[[192, 192], [328, 194], [326, 288], [194, 286]]", "--to", "0", "--print", "report"],
            Replay.log
        )
        self.assertEqual(sample_at(pin, 1), {"time": 1, "position": [260, 240], "scale": 1, "rotation": 0})
        self.assertTrue(all("quad" not in sample for sample in samples(pin)))

    def test_area_on_instant(self):
        # Given a rect from 2 seconds whose motion request's target is an area
        total = self.clips["total"]["motion"]

        # Then the area is tracked from the frame its instant shows, each instant asked for once
        self.assertEqual(total["time"], 2)
        self.assertEqual(
            [arguments[3] for arguments in self.commands("timeline") if "--at" in arguments],
            ["0.4", "1", "2", "3.4"]
        )

    def test_motion_data_kept(self):
        # Given motion data already written, on a rect whose area is a ocr/find-text request
        written = fixture("video.json")["storyline"][0]["connected"][4]

        # Then both are kept as written
        self.assertEqual((self.clips["kept"]["motion"], self.clips["kept"]["area"]), (written["motion"], written["area"]))

    def test_image_sequence(self):
        # Given an image sequence from 3 seconds whose motion request names its own crop, keyframed at clip time 0.4
        sequence = self.result["storyline"][1]["motion"]

        # Then it is tracked in the directory at the rate its entry reports, as --fps, from the frame its keyframe shows
        self.assertEqual(sequence["time"], 0.4)
        self.assertIn(["timeline", "<document>", "--at", "3.4", "--json"], Replay.log)
        self.assertIn(
            ["tracking/track", "/media/moving-frames", "--fps", "25", "--at", "0.4", "--area", "[124, 202, 128, 88]", "--to", "2", "--print", "report"],
            Replay.log
        )

    def test_lost_target_reported(self):
        # Given the title's area, which the tracker loses before 1.88 and after 2.08 and tracks at 2.08 below the least
        # confidence, and the box's, tracked to both ends
        _, report = self.run_with_report(fixture("video.json"), fixture("video.calls.json"))
        entries = {entry["place"]: entry for entry in report}

        # Then each request is reported in the order of the document with the frames asked and the spans tracked
        self.assertEqual([entry["place"] for entry in report], [
            "storyline[0]#shot.connected[0]#box", "storyline[0]#shot.connected[1]#label", "storyline[0]#shot.connected[2]#pin",
            "storyline[0]#shot.connected[3]#total", "storyline[1]#seq"
        ])
        self.assertEqual(entries["storyline[0]#shot.connected[3]#total"], {
            "place": "storyline[0]#shot.connected[3]#total",
            "request": {"tool": "tracking/follow", "target": [252, 106, 188, 46]},
            "media": "/media/moving.mp4",
            "time": 2,
            "asked": [0, 2.96],
            "tracked": [[1.88, 2.08]],
            "lost": [[0, 1.84], [2.12, 2.96]],
            "lowConfidence": [[2.08, 2.08]]
        })
        self.assertEqual((entries["storyline[0]#shot.connected[0]#box"]["tracked"], entries["storyline[0]#shot.connected[0]#box"]["lost"]), ([[0, 2.96]], []))
        self.assertEqual(entries["storyline[1]#seq"]["media"], "/media/moving-frames")
        self.assertEqual((entries["storyline[1]#seq"]["asked"], entries["storyline[1]#seq"]["tracked"]), ([0, 2], [[0, 2]]))

    def test_lost_target_told(self):
        # Given the report of the title lost on both sides and of the box tracked to both ends
        _, report = self.run_with_report(fixture("video.json"), fixture("video.calls.json"))

        # When each is told
        lines = [tool.lost_text(entry) for entry in report]

        # Then only the title has a line, which names its place, the spans tracked and the frames asked it is lost on
        self.assertEqual(lines, [None, None, None, (
            "storyline[0]#shot.connected[3]#total: motion: the target is tracked in /media/moving.mp4 from 1.88 to 2.08, "
            "and lost from 0 to 1.84 and from 2.12 to 2.96"
        ), None])

    def test_low_confidence_frame_told(self):
        # Given the report of the recorded video, whose point tracker tracks the title at 2.08, the last frame before it
        # loses it, below the least confidence
        _, report = self.run_with_report(fixture("video.json"), fixture("video.calls.json"))

        # When each is told
        lines = [tool.low_confidence_text(entry) for entry in report]

        # Then only the title has a line, which names its place, its media and that frame
        self.assertEqual(lines, [None, None, None, (
            "storyline[0]#shot.connected[3]#total: motion: the target is tracked in /media/moving.mp4 with a confidence "
            "below the least asked at 2.08, where it may lie off the target"
        ), None])

    def test_frame_times_probed(self):
        # Then the times of the frames of each medium tracked are asked once, an image sequence's at its rate
        self.assertEqual(self.commands("probe"), [
            ["probe", "/media/moving.mp4", "--frames", "--json"], ["probe", "/media/moving-frames", "--frames", "--fps", "25", "--json"]
        ])

    def test_probe_without_requests(self):
        # Then frames is asked only for reports, about the document with a value in the place of each request
        self.assertEqual(self.commands("evaluate") + self.commands("render") + self.commands("resolve"), [])
        probe = tool.TOOL.probe_document(fixture("video.json"))
        clips = {clip["id"]: clip for clip in probe["storyline"][0]["connected"]}
        self.assertEqual(["motion" in clip for clip in clips.values()], [False, False, False, False, True])
        self.assertEqual(clips["kept"]["area"], tool_support.PLACEHOLDER)


class Keyframed(Case):
    """`fixtures/keyframed.json`: a shot after a half second solid, from media second 0.2 at half speed, so its clock
    is `origin 0.1, speed 0.5`, with a box and a corner pin whose keyframes write their targets."""

    def setUp(self):
        super().setUp()
        self.result = self.run_document(fixture("keyframed.json"), fixture("keyframed.calls.json"))
        self.clips = {clip["id"]: clip for clip in self.result["storyline"][1]["connected"]}

    def test_keyframed(self):
        # Given motion requests that name keyframed keys as their targets
        # When the tool runs
        # Then every request is the motion data frames printed, and nothing else of the document changes
        self.assertEqual(self.result, fixture("keyframed.expected.json"))

    def test_first_keyframe_on_its_clock(self):
        # Given a box whose first keyframe writes its area at clip time 0.6
        box = self.clips["box"]["motion"]

        # Then the frame is the one timeline --at shows at 0.1 + 0.6 / 0.5, and the first keyframe's area is tracked
        self.assertIn(["timeline", "<document>", "--at", "1.3", "--json"], Replay.log)
        self.assertEqual(box["time"], 0.6)
        self.assertIn(
            ["tracking/track", "/media/moving.mp4", "--at", "0.6", "--area", "[148, 200, 128, 88]", "--to", "0.2", "--print", "report"],
            Replay.log
        )
        self.assertEqual(sample_at(box, 0.6), {"time": 0.6, "position": [212, 244], "scale": 1, "rotation": 0})

    def test_earliest_keyframe_written_last(self):
        # Given a corner pin keyframed at clip time 1, and twice at 0.6, written out of time order
        # Then the quadrilateral tracked is the one written last at the earliest time
        self.assertEqual(self.clips["pin"]["motion"]["time"], 0.6)
        self.assertIn(
            ["tracking/track", "/media/moving.mp4", "--at", "0.6", "--quad", "[[148, 200], [276, 200], [276, 288], [148, 288]]", "--to", "2.96", "--print", "report"],
            Replay.log
        )


class Targets(Case):
    """`fixtures/targets.json`: a 640 by 360 shot conformed to a 1280 by 720 sequence, so its media pixels are half the
    output's, with requests whose targets are clips in output pixels (a rect, the same rect turned by 20 degrees, a
    rect on a corner pin), a rect that names itself, a half size media clip whose target is its ellipse mask, an
    adjustment clip without a box, and a compound clip whose nested storyline clip from media second 0.5 holds a rect
    that names itself, from nested time 0.4, so at its instant -0.1 on the nested clock."""

    def setUp(self):
        super().setUp()
        self.document = fixture("targets.json")
        self.calls = fixture("targets.calls.json")
        self.result = self.run_document(copy.deepcopy(self.document), self.calls)
        self.clips = {clip["id"]: clip for clip in self.result["storyline"][0]["connected"]}

    def tracked_targets(self, media_time):
        """The --quad or --area value of each tracking/track run from the frame at a media time, from the log."""
        tracks = [arguments for arguments in self.commands("tracking/track") if arguments[arguments.index("--at") + 1] == media_time]
        return [json.loads(arguments[arguments.index("--to") - 1]) for arguments in tracks]

    def test_targets(self):
        # Given requests whose targets are clips and a mask, in the document and in a compound clip
        # When the tool runs
        # Then every request is the motion data frames printed, and nothing else of the document changes
        self.assertEqual(self.result, fixture("targets.expected.json"))

    def test_clip_in_output_pixels(self):
        # Given a rect parented to the shot whose target is a rect written in output pixels over the same place
        # Then the target is the rect's quad carried into the shot's media pixels, tracked from the frame at 0.4
        self.assertIn(
            ["tracking/track", "/media/moving.mp4", "--at", "0.4", "--quad", "[[160, 194.5], [296, 194.5], [296, 290.5], [160, 290.5]]", "--to", "0", "--print", "report"],
            Replay.log
        )
        self.assertNotIn("motion", self.clips["outline"])
        self.assertEqual(self.clips["cover"]["motion"]["time"], 0.4)

    def test_turned_clip(self):
        # Given a title whose target is a rect turned by 20 degrees about its centre
        quad = self.tracked_targets("1")[0]

        # Then its quadrilateral is tracked, the rect's corners turned about the centre of its area in media pixels
        centre = (278, 233)
        for point, corner in zip(quad, [(210, 185), (346, 185), (346, 281), (210, 281)]):
            x, y = corner[0] - centre[0], corner[1] - centre[1]
            self.assertAlmostEqual(point[0], centre[0] + x * 0.9396926 - y * 0.3420201, places=4)
            self.assertAlmostEqual(point[1], centre[1] + x * 0.3420201 + y * 0.9396926, places=4)

    def test_corner_pinned_clip(self):
        # Given a rect whose target is a rect placed by its corner pin in output pixels
        # Then the corner pin is tracked as the quadrilateral it covers in media pixels
        self.assertEqual(self.tracked_targets("1.2"), [[[220, 180], [360, 190], [355, 280], [225, 275]]] * 2)

    def test_itself(self):
        # Given a rect whose target names itself
        # Then what it covers is tracked, its own area in the shot's media pixels
        quads = [json.loads(arguments[5]) for arguments in self.commands("tracking/track") if arguments[4] == "--quad"]
        self.assertIn([[160, 194], [296, 194], [296, 290], [160, 290]], quads)

    def test_mask(self):
        # Given a media clip tracked in its own media whose target is its ellipse mask, shown at half size
        # Then the rectangle that bounds the mask is tracked in its media pixels, from the frame its instant shows
        self.assertIn(
            ["tracking/track", "/media/moving.mp4", "--at", "0", "--area", "[130, 170, 160, 130]", "--to", "0.4", "--print", "report"],
            Replay.log
        )

    def test_nested(self):
        # Given a rect inside a compound clip whose instant on the nested clock is -0.1
        nested = self.result["clips"][0]["media"]["storyline"][0]["connected"][0]

        # Then it is read from the nested sequence's report on its own clock and its motion data is written in place
        self.assertIn(["timeline", "<document>", "--nested", "clips[0]#inner", "--json"], Replay.log)
        self.assertIn(["timeline", "<document>", "--nested", "clips[0]#inner", "--at", "-0.1", "--json"], Replay.log)
        self.assertIn(
            ["tracking/track", "/media/moving.mp4", "--at", "0.4", "--quad", "[[124, 202], [252, 202], [252, 290], [124, 290]]", "--to", "0.48", "--print", "report"],
            Replay.log
        )
        self.assertEqual(nested["motion"]["time"], 0.4)

    def test_unknown_clip(self):
        # Given a clip target whose id no clip has, and one inside the compound clip that names a clip outside it
        document = copy.deepcopy(self.document)
        document["storyline"][0]["connected"][1]["motion"]["target"] = {"clip": "nobody"}
        inside = copy.deepcopy(self.document)
        inside["clips"][0]["media"]["storyline"][0]["connected"][0]["motion"]["target"] = {"clip": "outline"}

        # Then each stops, naming the id
        self.assertEqual(
            self.stop(document, self.calls),
            'storyline[0]#shot.connected[1]#cover: motion.target: no clip of the sequence has the id "nobody"'
        )
        self.assertEqual(
            self.stop(inside, self.calls),
            'clips[0]#inner.media.storyline[0]#innerShot.connected[0]#innerBox: motion.target: no clip of the sequence has the id "outline"'
        )

    def test_frame_before_asked(self):
        # Given the rect inside the compound clip, tracked from media time 0.4 where its clip is tracked from 0.48
        _, report = self.run_with_report(copy.deepcopy(self.document), self.calls)
        nested = report[-1]

        # Then its span reaches past the first frame asked, and it is told as tracked over every frame asked
        self.assertEqual((nested["time"], nested["asked"], nested["tracked"]), (0.4, [0.48, 2.96], [[0.4, 2.96]]))
        self.assertEqual([tool.lost_text(entry) for entry in report], [None] * len(report))

    def test_id_outside_ascii(self):
        # Given a clip target whose id is written in Hangul
        document = copy.deepcopy(self.document)
        document["storyline"][0]["connected"][1]["motion"]["target"] = {"clip": "표지"}

        # Then the stop names the id as written
        self.assertEqual(
            self.stop(document, self.calls),
            'storyline[0]#shot.connected[1]#cover: motion.target: no clip of the sequence has the id "표지"'
        )

    def test_clip_without_box(self):
        # Given a clip target naming an adjustment clip
        document = copy.deepcopy(self.document)
        document["storyline"][0]["connected"][1]["motion"]["target"] = {"clip": "wash"}

        # Then it stops, since an adjustment clip has no box
        self.assertEqual(
            self.stop(document, self.calls),
            "storyline[0]#shot.connected[1]#cover: motion.target: storyline[0]#shot.connected[8]#wash has no box to track"
        )


class Parts(Case):
    """`fixtures/video.json` with `parts` written on the request of the title, whose target is the box's area."""

    def setUp(self):
        super().setUp()
        self.document = fixture("video.json")
        self.expected = fixture("video.expected.json")

    def with_parts(self, parts):
        document = copy.deepcopy(self.document)
        document["storyline"][0]["connected"][1]["motion"]["parts"] = parts
        return document

    def test_position_alone(self):
        # Given the title's request asking for the position of its target alone
        result, report = self.run_with_report(self.with_parts(["position"]), fixture("video.calls.json"))
        motion = result["storyline"][0]["connected"][1]["motion"]
        expected = self.expected["storyline"][0]["connected"][1]["motion"]

        # Then each sample is the centroid of the target there, with scale 1 and rotation 0
        self.assertEqual(motion["time"], expected["time"])
        self.assertEqual(motion["spans"], [
            [dict(sample, scale=1, rotation=0) for sample in span] for span in expected["spans"]
        ])
        self.assertNotEqual(motion, expected)

        # And frames is asked what it is asked without parts, the box that follows the same target takes the whole
        # motion, and the report gives the request as written
        self.assertEqual(len(self.commands("tracking/track")), 8)
        self.assertEqual(result["storyline"][0]["connected"][0], self.expected["storyline"][0]["connected"][0])
        self.assertEqual(report[1]["request"], {"tool": "tracking/follow", "target": [124, 202, 128, 88], "parts": ["position"]})

    def test_parts_without_position(self):
        # Given the title's request asking for the scale and rotation of its target and not its position
        result = self.run_document(self.with_parts(["rotation", "scale"]), fixture("video.calls.json"))
        motion = result["storyline"][0]["connected"][1]["motion"]
        expected = self.expected["storyline"][0]["connected"][1]["motion"]

        # Then each sample stands at the target's position on the reference frame, with the scale and the rotation
        # fitted to the frame, so the clip scales and turns about where it is written
        reference = sample_at(expected, expected["time"])["position"]
        self.assertEqual(motion["spans"], [[dict(sample, position=reference) for sample in span] for span in expected["spans"]])

    def test_rotation_alone(self):
        # Given the title's request asking for the rotation of its target alone
        result = self.run_document(self.with_parts(["rotation"]), fixture("video.calls.json"))
        motion = result["storyline"][0]["connected"][1]["motion"]
        expected = self.expected["storyline"][0]["connected"][1]["motion"]

        # Then each sample keeps the rotation fitted and writes the reference position and scale 1
        reference = sample_at(expected, expected["time"])["position"]
        self.assertEqual(motion["spans"], [
            [dict(sample, position=reference, scale=1) for sample in span] for span in expected["spans"]
        ])

    def test_whole_motion_without_parts(self):
        # Given the document without parts
        result = self.run_document(copy.deepcopy(self.document), fixture("video.calls.json"))

        # Then every motion is the data frames printed, to the byte
        self.assertEqual(json.dumps(result), json.dumps(self.expected))

    def test_invalid_parts(self):
        # Given parts that are no list, empty, with a name that is no part, and with a part twice
        cases = [
            ("position", 'storyline[0]#shot.connected[1]#label: motion.parts: the parts of the motion the clip takes are a list of names drawn from position, scale, rotation'),
            ([], 'storyline[0]#shot.connected[1]#label: motion.parts: the parts of the motion the clip takes are a list of names drawn from position, scale, rotation'),
            (["position", "move"], 'storyline[0]#shot.connected[1]#label: motion.parts[1]: "move" is none of the parts of a motion: position, scale, rotation'),
            (["position", 1], 'storyline[0]#shot.connected[1]#label: motion.parts[1]: 1 is none of the parts of a motion: position, scale, rotation'),
            (["position", "scale", "position"], 'storyline[0]#shot.connected[1]#label: motion.parts[2]: "position" is listed twice'),
        ]

        # Then each stops before frames runs, naming the parts
        for parts, message in cases:
            self.assertEqual(self.stop(self.with_parts(parts)), message)
        self.assertEqual(Replay.log, [])

    def test_motion_key_in_request(self):
        # Given the title's request writing the parts it takes under the key motion
        document = copy.deepcopy(self.document)
        document["storyline"][0]["connected"][1]["motion"]["motion"] = ["position"]

        # Then it stops before frames runs, since a request takes no key motion
        self.assertEqual(self.stop(document), (
            'storyline[0]#shot.connected[1]#label: motion: unknown key "motion" in a tracking/follow request. '
            "Allowed: gaps, keyframes, parts, target, tool, tracker"
        ))
        self.assertEqual(Replay.log, [])

    def test_request_at_track(self):
        # Given the title's request written at a clip's key track
        document = copy.deepcopy(self.document)
        clip = document["storyline"][0]["connected"][1]
        clip["track"] = clip.pop("motion")

        # Then it stops before frames runs, since a request of the tool stands as a clip's motion
        self.assertEqual(
            self.stop(document),
            "storyline[0]#shot.connected[1]#label: track: a tracking/follow request stands as a clip's motion"
        )
        self.assertEqual(Replay.log, [])


class Tracker(Case):
    """`fixtures/video.json` with a `tracker` written on the request of the title, whose target is the box's area,
    tracked from the frame at 0.4. The recording holds each `tracking/track` run without a tracker and with each of
    the two, so these check the command lines run and what is written of what each printed."""

    BOX = ["tracking/track", "/media/moving.mp4", "--at", "0.4", "--area", "[124, 202, 128, 88]", "--to"]
    PIN = ["tracking/track", "/media/moving.mp4", "--at", "1", "--quad", "[[192, 192], [328, 194], [326, 288], [194, 286]]", "--to"]

    def setUp(self):
        super().setUp()
        self.document = fixture("video.json")
        self.calls = fixture("video.calls.json")

    def with_request(self, index=1, document=None, **keys):
        document = copy.deepcopy(document or self.document)
        document["storyline"][0]["connected"][index]["motion"].update(keys)
        return document

    def box_lines(self, options, tracker):
        """The command lines that track the box's area to the first and to the last frame with a tracker, run with
        the global options."""
        return [options + self.BOX + [end, "--tracker", tracker, "--print", "report"] for end in ("0", "2.96")]

    def printed(self, target, tracker):
        """The samples the recorded `tracking/track` printed for a target tracked to the first and to the last frame
        with a tracker, each frame once, in time order."""
        lines = [target + [end, "--tracker", tracker, "--print", "report"] for end in ("0", "2.96")]
        runs = [call["output"]["motion"] for call in self.calls if call["arguments"] in lines]
        frames = {sample["time"]: sample for data in runs for sample in samples(data)}
        return [frames[time] for time in sorted(frames)]

    def test_request_tracker(self):
        # Given the title's request naming the planar tracker, run with global options
        options = ["--memory", "4GB"]
        self.run_document(self.with_request(tracker="planar"), self.calls, *options)
        named = [line for line in Replay.lines if "--tracker" in line]

        # Then the title's tracking/track commands run with --tracker planar after their own arguments, and each with
        # --print report last
        self.assertEqual(named, self.box_lines(options, "planar"))

        # And every command, the timeline and probe commands among them, runs with the global options as given
        self.assertEqual(Replay.lines, [options + arguments for arguments in Replay.log])
        self.assertIn(options + ["timeline", "<document>", "--at", "0.4", "--json"], Replay.lines)
        self.assertIn(options + ["probe", "/media/moving.mp4", "--frames", "--json"], Replay.lines)

    def test_request_tracker_over_run_tracker(self):
        # Given the title's request naming the planar tracker, run with the tracker of the run point
        self.run_document(self.with_request(tracker="planar"), self.calls, "--tracker", "point")
        tracks = [arguments for arguments in Replay.log if arguments[0] == "tracking/track"]

        # Then the title's commands track with planar and every other request's with point, the box's among them,
        # and no other command takes a tracker
        self.assertEqual([arguments for arguments in tracks if arguments[:len(self.BOX)] == self.BOX], self.box_lines([], "point") + self.box_lines([], "planar"))
        self.assertEqual({tuple(arguments[-4:-2]) for arguments in tracks}, {("--tracker", "planar"), ("--tracker", "point")})
        self.assertEqual([arguments for arguments in Replay.log if arguments[0] != "tracking/track" and "--tracker" in arguments], [])

    def test_one_target_two_trackers(self):
        # Given the box and the title, whose requests track one area from one frame, naming two trackers, and then one
        document = self.with_request(0, self.with_request(tracker="planar"), tracker="point")
        self.run_document(document, self.calls)
        two = [arguments for arguments in Replay.log if arguments[:len(self.BOX)] == self.BOX]
        Replay.log = []
        self.run_document(self.with_request(0, self.with_request(tracker="planar"), tracker="planar"), self.calls)
        one = [arguments for arguments in Replay.log if arguments[:len(self.BOX)] == self.BOX]

        # Then two trackers track it with two commands each, and one tracker with the two the area takes
        self.assertEqual(two, self.box_lines([], "point") + self.box_lines([], "planar"))
        self.assertEqual(one, self.box_lines([], "planar"))

    def test_without_tracker(self):
        # Given the document without tracker, run without the tracker of the run
        result = self.run_document(copy.deepcopy(self.document), self.calls)
        log = Replay.log
        Replay.lines, Replay.log = [], []

        # Then no command takes a tracker, so tracking/track tracks with its default, and the document is filled
        self.assertEqual([arguments for arguments in log if "--tracker" in arguments], [])
        self.assertEqual(json.dumps(result), json.dumps(fixture("video.expected.json")))
        self.assertEqual(len([arguments for arguments in log if arguments[0] == "tracking/track"]), 8)

        # And with the tracker of the run planar, every tracking/track command takes it, as does a request naming it
        self.run_document(copy.deepcopy(self.document), self.calls, "--tracker", "planar")
        run = Replay.log
        Replay.log = []
        self.run_document(self.with_request(tracker="planar"), self.calls, "--tracker", "planar")
        self.assertEqual(run, [
            arguments[:-2] + ["--tracker", "planar"] + arguments[-2:] if arguments[0] == "tracking/track" else arguments
            for arguments in log
        ])
        self.assertEqual(Replay.log, run)

    def test_tracker_with_parts(self):
        # Given the title's request naming the planar tracker and the position of its target alone
        result, report = self.run_with_report(self.with_request(tracker="planar", parts=["position"]), self.calls)
        named = [arguments for arguments in Replay.log if "--tracker" in arguments]

        # Then its tracking/track commands run with the planar tracker, its motion data takes the position alone of what
        # they print, and the report gives the request as written
        self.assertEqual(named, self.box_lines([], "planar"))
        self.assertEqual(samples(result["storyline"][0]["connected"][1]["motion"]), [
            {"time": sample["time"], "position": sample["position"], "scale": 1, "rotation": 0} for sample in self.printed(self.BOX, "planar")
        ])
        self.assertEqual(result["storyline"][0]["connected"][0], fixture("video.expected.json")["storyline"][0]["connected"][0])
        self.assertEqual(report[1]["request"], {"tool": "tracking/follow", "target": [124, 202, 128, 88], "tracker": "planar", "parts": ["position"]})

    def test_invalid_tracker(self):
        # Given trackers that are no string or empty
        message = "storyline[0]#shot.connected[1]#label: motion.tracker: a request names the tracker that tracks its target as tracking/track takes it in --tracker, a string that is not empty"

        # Then each stops before frames runs, naming the tracker
        for tracker in (1, True, None, ["planar"], {"name": "planar"}, ""):
            self.assertEqual(self.stop(self.with_request(tracker=tracker)), message)
        self.assertEqual(Replay.log, [])

    def test_quads_on_corner_pin(self):
        # Given the corner pin's request naming the planar tracker, whose tracking/track prints a quad on each sample
        result = self.run_document(self.with_request(2, tracker="planar"), self.calls)
        motion = result["storyline"][0]["connected"][2]["motion"]

        # Then each sample is the one printed for its frame, with its quad, the corner pin itself on the reference frame
        self.assertEqual(samples(motion), self.printed(self.PIN, "planar"))
        self.assertTrue(all("quad" in sample for sample in samples(motion)))
        self.assertEqual(sample_at(motion, 1)["quad"], [[192, 192], [328, 194], [326, 288], [194, 286]])

    def test_no_quads_without_corner_pin(self):
        # Given the title's request naming the planar tracker, on a title, which has no corner pin
        result = self.run_document(self.with_request(tracker="planar"), self.calls)
        motion = result["storyline"][0]["connected"][1]["motion"]

        # Then its samples are those the planar tracker printed without their quads, since only a corner pin takes one
        self.assertEqual(samples(motion), [
            {key: value for key, value in sample.items() if key != "quad"} for sample in self.printed(self.BOX, "planar")
        ])
        self.assertTrue(all("quad" in sample for sample in self.printed(self.BOX, "planar")))

    def test_no_quads_with_parts(self):
        # Given the corner pin's request naming the planar tracker and the position of its target alone
        result = self.run_document(self.with_request(2, tracker="planar", parts=["position"]), self.calls)
        motion = result["storyline"][0]["connected"][2]["motion"]

        # Then its samples hold no quad, since a quad would carry the whole motion's perspective
        self.assertTrue(all(set(sample) == {"time", "position", "scale", "rotation"} for sample in samples(motion)))
        self.assertTrue(all((sample["scale"], sample["rotation"]) == (1, 0) for sample in samples(motion)))


class TargetKeyframes(Case):
    """A request whose keyframes write the target again, on the rect `total` of the recorded shot: its target at 2
    seconds is tracked from 1.88 to 2.08."""

    AGAIN = [300, 106, 188, 46]

    def setUp(self):
        super().setUp()
        self.calls = fixture("video.calls.json")
        shown = copy.deepcopy(next(call for call in self.calls if call["arguments"][:4] == ["timeline", "<document>", "--at", "2"]))
        shown["arguments"][3] = "2.4"
        for entry in shown["output"]["storyline"]:
            if entry["place"] == "storyline[0]#shot":
                entry["mediaTime"] = 2.4
        self.calls.append(shown)

    def document(self, keyframes):
        document = fixture("video.json")
        document["storyline"][0]["connected"][3]["motion"]["keyframes"] = keyframes
        return document

    def walk(self, at, area, to, times, tracker=None, low=(), options=()):
        """A run of `tracking/track --print report`, with `--tracker` where a tracker is given and the confidence
        `options`: the area tracked from `at` towards `to` over the times given, moved right by a hundred pixels a
        second, each sample the centroid of the area on its frame, with its quad where the tracker is `planar`, each
        confidence 1 but in the runs of frames `low` names, which are 0.5, as `tracking/track` prints them."""
        x, y, width, height = area
        samples = []
        for time in sorted(times):
            left = round(x + 100 * (time - at), 6)
            sample = {"time": time, "position": [tool.rounded(left + width / 2), tool.rounded(y + height / 2)], "scale": 1, "rotation": 0}
            if tracker == "planar":
                sample["quad"] = [[left, y], [left + width, y], [left + width, y + height], [left, y + height]]
            samples.append(sample)
        arguments = ["tracking/track", "/media/moving.mp4", "--at", tool.number_text(at), "--area", json.dumps(area), "--to", tool.number_text(to)]
        if tracker is not None:
            arguments += ["--tracker", tracker]
        arguments += list(options) + ["--print", "report"]
        confidence = [0.5 if any(first <= sample["time"] <= last for first, last in low) else 1 for sample in samples]
        output = {"motion": {"time": at, "spans": [samples]}, "confidence": confidence, "lowConfidence": list(low)}
        return {"arguments": arguments, "output": output}

    def total(self, document, calls, *options):
        filled, report = self.run_with_report(document, calls, *options)
        return filled["storyline"][0]["connected"][3]["motion"], next(entry for entry in report if entry["place"].endswith("#total"))

    def test_found_again(self):
        # Given the target lost after 2.08 and written again at 2.4, where it is tracked from 2.2 to the last frame
        calls = self.calls + [
            self.walk(2, [252, 106, 188, 46], 2.4, [2, 2.04, 2.08]),
            self.walk(2.4, self.AGAIN, 2, [2.2, 2.24, 2.28, 2.32, 2.36, 2.4]),
            self.walk(2.4, self.AGAIN, 2.96, frames_from(2.4, 2.96))
        ]

        # When the tool runs
        motion, entry = self.total(self.document([{"at": 2.4, "target": self.AGAIN}]), calls)

        # Then the motion holds a span of the frames of each, on the reference frame at 2, and leaves out the frames
        # between them, and the sample where it is written again is its centroid
        self.assertEqual(motion["time"], 2)
        self.assertEqual([[sample["time"] for sample in span] for span in motion["spans"]], [[1.88, 1.92, 1.96, 2, 2.04, 2.08], frames_from(2.2, 2.96)])
        self.assertEqual(sample_at(motion, 2.4), {"time": 2.4, "position": [394, 129], "scale": 1, "rotation": 0})
        self.assertEqual((entry["tracked"], entry["lost"]), ([[1.88, 2.08], [2.2, 2.96]], [[0, 1.84], [2.12, 2.16]]))
        self.assertEqual(tool.lost_text(entry), (
            "storyline[0]#shot.connected[3]#total: motion: the target is tracked in /media/moving.mp4 from 1.88 to 2.08 and "
            "from 2.2 to 2.96, and lost from 0 to 1.84 and from 2.12 to 2.16"
        ))

    def test_spans_on_neighbouring_frames(self):
        # Given the target lost after 2.2 from 2, and before 2.24 from 2.4, the frame after 2.2
        calls = self.calls + [
            self.walk(2, [252, 106, 188, 46], 2.4, frames_from(2, 2.2)),
            self.walk(2.4, self.AGAIN, 2, frames_from(2.24, 2.4)),
            self.walk(2.4, self.AGAIN, 2.96, frames_from(2.4, 2.96))
        ]

        # When the tool runs
        motion, entry = self.total(self.document([{"at": 2.4, "target": self.AGAIN}]), calls)

        # Then the motion names every frame from 1.88 to the last, which is one span, and no frame between them is lost
        self.assertEqual([[sample["time"] for sample in span] for span in motion["spans"]], [frames_from(1.88, 2.96)])
        self.assertEqual((entry["tracked"], entry["lost"]), ([[1.88, 2.96]], [[0, 1.84]]))
        self.assertEqual(tool.lost_text(entry), (
            "storyline[0]#shot.connected[3]#total: motion: the target is tracked in /media/moving.mp4 from 1.88 to 2.96, "
            "and lost from 0 to 1.84"
        ))

    def test_one_frame_lost(self):
        # Given the target lost after 2.16 from 2, and before 2.24 from 2.4, so on the frame at 2.2 alone between them
        calls = self.calls + [
            self.walk(2, [252, 106, 188, 46], 2.4, frames_from(2, 2.16)),
            self.walk(2.4, self.AGAIN, 2, frames_from(2.24, 2.4)),
            self.walk(2.4, self.AGAIN, 2.96, frames_from(2.4, 2.96))
        ]

        # When the tool runs
        _, entry = self.total(self.document([{"at": 2.4, "target": self.AGAIN}]), calls)

        # Then that frame is told by its time
        self.assertEqual((entry["tracked"], entry["lost"]), ([[1.88, 2.16], [2.24, 2.96]], [[0, 1.84], [2.2, 2.2]]))
        self.assertEqual(tool.lost_text(entry), (
            "storyline[0]#shot.connected[3]#total: motion: the target is tracked in /media/moving.mp4 from 1.88 to 2.16 and "
            "from 2.24 to 2.96, and lost from 0 to 1.84 and at 2.2"
        ))

    def test_nearest_written_frame(self):
        # Given the frames from 2 to 2.4 tracked from both, and the frame at 2.2 as near one as the other
        between = frames_from(2, 2.4)
        calls = self.calls + [
            self.walk(2, [252, 106, 188, 46], 2.4, between),
            self.walk(2.4, self.AGAIN, 2, between),
            self.walk(2.4, self.AGAIN, 2.96, [2.4])
        ]

        # When the tool runs
        motion, entry = self.total(self.document([{"at": 2.4, "target": self.AGAIN}]), calls)

        # Then each frame takes its sample from the nearer written frame, and from the earlier where both are as near
        left = {sample["time"]: sample["position"][0] - 94 for sample in samples(motion)}
        self.assertEqual((left[2], left[2.08], left[2.2], left[2.32], left[2.4]), (252, 260, 272, 292, 300))
        self.assertEqual((entry["tracked"], entry["lost"]), ([[1.88, 2.4]], [[0, 1.84], [2.44, 2.96]]))

    def test_low_confidence_frames_reported(self):
        # Given the target written at 2 and again at 2.4, each run of tracking/track naming frames it tracked below the
        # least confidence
        calls = self.calls + [
            self.walk(2, [252, 106, 188, 46], 2.4, [2, 2.04, 2.08], low=[[2.04, 2.08]]),
            self.walk(2.4, self.AGAIN, 2, [2.2, 2.24, 2.28, 2.32, 2.36, 2.4], low=[[2.2, 2.28]]),
            self.walk(2.4, self.AGAIN, 2.96, frames_from(2.4, 2.96), low=[[2.8, 2.96]])
        ]

        # When the tool runs
        motion, entry = self.total(self.document([{"at": 2.4, "target": self.AGAIN}]), calls)

        # Then the report names the runs of frames of the motion tracked below the least confidence, in the media's
        # frame times, and the line told for them names its place and those runs, while the motion is written as
        # without them
        self.assertEqual(entry["lowConfidence"], [[2.04, 2.08], [2.2, 2.28], [2.8, 2.96]])
        self.assertEqual(tool.low_confidence_text(entry), (
            "storyline[0]#shot.connected[3]#total: motion: the target is tracked in /media/moving.mp4 with a confidence "
            "below the least asked from 2.04 to 2.08 and from 2.2 to 2.28 and from 2.8 to 2.96, where it may lie off the "
            "target"
        ))
        self.assertEqual([[sample["time"] for sample in span] for span in motion["spans"]], [[1.88, 1.92, 1.96, 2, 2.04, 2.08], frames_from(2.2, 2.96)])

    def test_low_confidence_frame_of_nearer_written_frame(self):
        # Given the frames from 2.12 to 2.24 tracked from both written frames, below the least confidence from 2.2 on
        # from the one at 2
        calls = self.calls + [
            self.walk(2, [252, 106, 188, 46], 2.4, frames_from(2, 2.24), low=[[2.2, 2.24]]),
            self.walk(2.4, self.AGAIN, 2, frames_from(2.12, 2.4)),
            self.walk(2.4, self.AGAIN, 2.96, [2.4])
        ]

        # When the tool runs
        _, entry = self.total(self.document([{"at": 2.4, "target": self.AGAIN}]), calls)

        # Then a frame lies below the least confidence where the written frame it takes its sample from tracked it so:
        # 2.2, as near both, takes the earlier's, and 2.24, nearer 2.4, takes the later's
        self.assertEqual(entry["lowConfidence"], [[2.2, 2.2]])

    def test_confidence_options_given_to_every_track(self):
        # Given the least confidence and what a frame below it does, given to the tool in either order
        _, _, confidence, _, _ = tool.parse(["/document.json", "--below-confidence", "stop", "--min-confidence", "0.9"])
        options = ["--min-confidence", "0.9", "--below-confidence", "stop"]
        Replay.calls = [self.walk(2, [252, 106, 188, 46], 2.4, [2, 2.04], options=options)]
        frames = Replay("frames", [], None, confidence)

        # When a target is tracked, its run of tracking/track found by its arguments
        printed = frames.track(tool.Media("/media/moving.mp4", None), 2, tool.Target("--area", [252, 106, 188, 46]), 2.4, None)

        # Then tracking/track takes them as it names them, before --print
        self.assertEqual(printed["confidence"], [1, 1])

    def test_keyframe_before_track_frame(self):
        # Given a keyframe at 1, before the reference frame at 2
        shown = copy.deepcopy(self.calls[-1])
        shown["arguments"][3] = "1"
        earlier = [call for call in self.calls if call["arguments"][:4] != ["timeline", "<document>", "--at", "1"]]
        for entry in shown["output"]["storyline"]:
            if entry["place"] == "storyline[0]#shot":
                entry["mediaTime"] = 1
        calls = earlier + [
            shown,
            self.walk(1, self.AGAIN, 0, [0.96, 1]),
            self.walk(1, self.AGAIN, 2, [1, 1.04]),
            self.walk(2, [252, 106, 188, 46], 1, [1.88, 1.92, 1.96, 2]),
        ]
        document = self.document([{"at": 1, "target": self.AGAIN}])
        document["storyline"][0]["connected"][2].pop("motion")

        # When the tool runs
        motion, entry = self.total(document, calls)

        # Then the reference frame stays the one the clip's instant shows, and the frames are in time order
        self.assertEqual(motion["time"], 2)
        self.assertEqual([[sample["time"] for sample in span] for span in motion["spans"]], [[0.96, 1, 1.04], [1.88, 1.92, 1.96, 2, 2.04, 2.08]])
        self.assertEqual(entry["tracked"], [[0.96, 1.04], [1.88, 2.08]])

    def test_keyframe_on_track_frame(self):
        # Given a keyframe at 2, the frame the target is written on
        shown = copy.deepcopy(next(call for call in self.calls if call["arguments"][:4] == ["timeline", "<document>", "--at", "2"]))
        calls = self.calls + [
            self.walk(2, [252, 106, 188, 46], 2, [2]),
            self.walk(2, self.AGAIN, 2, [2]),
            self.walk(2, self.AGAIN, 2.96, [2])
        ]

        # Then it stops, since a frame holds one target
        self.assertEqual(self.stop(self.document([{"at": 2, "target": self.AGAIN}]), calls), (
            "storyline[0]#shot.connected[3]#total: motion.keyframes[0]: it shows the frame at 2 of /media/moving.mp4, which "
            "storyline[0]#shot.connected[3]#total: motion writes the target on, and a frame holds one target"
        ))

    def test_keyframe_within_track_frame(self):
        # Given a keyframe at 2.00001, whose frame tracking/track names by that time, which the frame at 2 holds
        calls = self.calls + [self.walk(2, [252, 106, 188, 46], 2.00001, [2])]
        shown = copy.deepcopy(next(call for call in self.calls if call["arguments"][:4] == ["timeline", "<document>", "--at", "2"]))
        shown["arguments"][3] = "2.00001"
        for entry in shown["output"]["storyline"]:
            if entry["place"] == "storyline[0]#shot":
                entry["mediaTime"] = 2.00001
        calls.append(shown)
        calls += [self.walk(2.00001, self.AGAIN, to, [2.00001]) for to in (2, 2.96)]

        # Then it stops, since the two name one frame of the media, as probe --frames gives its frames
        self.assertIn("motion.keyframes[0]: it shows the frame at 2 of /media/moving.mp4, which", self.stop(self.document([{"at": 2.00001, "target": self.AGAIN}]), calls))

    def test_keyframe_forms(self):
        # Given keyframes that are no list of {at, target}
        form = (
            'the keyframes of a request are a list of {"at": t, "target": ...}, each the target written again at a time '
            "on the clip's clock"
        )
        where = "storyline[0]#shot.connected[3]#total: motion.keyframes"
        cases = [
            ([], f"{where}: {form}"),
            ([3], f"{where}[0]: {form}"),
            ([{"at": 2.4}], f'{where}[0]: missing key "target": {form}'),
            ([{"at": 2.4, "target": self.AGAIN, "ease": "linear"}],
             f'{where}[0]: unknown key "ease" in a keyframe of a request. Allowed: at, target'),
            ([{"at": "2.4", "target": self.AGAIN}], f"{where}[0].at: a keyframe's at is a number, a time on the clip's clock"),
            ([{"at": 2.4, "target": "area"}],
             f'{where}[0].target: the target of a keyframe is an area [x, y, w, h] or four points [x, y] in the pixels of the '
             'media its motion lies on, or a clip {"clip": "<id>"}'),
        ]

        # Then each stops, naming its place and what a keyframe takes
        for keyframes, message in cases:
            self.assertEqual(self.stop(self.document(keyframes), self.calls), message)

    def found_again(self, gaps, last=2.96, pinned=False, tracker=None):
        """The motion and the report of the target lost after 2.08 and written again at 2.4, from where it is tracked
        back to 2.2 and on to `last`, with `gaps` written on the request where it is not None, a corner pin on the
        clip where `pinned` is, and `tracker` the tracker of the run where it is not None."""
        calls = self.calls + [
            self.walk(2, [252, 106, 188, 46], 2.4, [2, 2.04, 2.08], tracker),
            self.walk(2.4, self.AGAIN, 2, [2.2, 2.24, 2.28, 2.32, 2.36, 2.4], tracker),
            self.walk(2.4, self.AGAIN, 2.96, frames_from(2.4, last), tracker)
        ]
        document = self.document([{"at": 2.4, "target": self.AGAIN}])
        clip = document["storyline"][0]["connected"][3]
        if gaps is not None:
            clip["motion"]["gaps"] = gaps
        if pinned:
            clip["cornerPin"] = [[252, 106], [440, 106], [440, 152], [252, 152]]
        return self.total(document, calls, *([] if tracker is None else ["--tracker", tracker]))

    def test_gaps_hidden(self):
        # Given the target lost between 2.08 and 2.2, with gaps hide and with no gaps
        hidden, entry = self.found_again("hide")
        default, _ = self.found_again(None)

        # Then each run tracked is a span of its own, so the clip is left out between them
        self.assertEqual([[sample["time"] for sample in span] for span in hidden["spans"]], [frames_from(1.88, 2.08), frames_from(2.2, 2.96)])
        self.assertEqual(default, hidden)
        self.assertEqual((entry["tracked"], entry["lost"]), ([[1.88, 2.08], [2.2, 2.96]], [[0, 1.84], [2.12, 2.16]]))

    def test_gaps_held(self):
        # Given the target lost between 2.08 and 2.2, with gaps hold
        held, entry = self.found_again("hold")
        hidden, _ = self.found_again("hide")

        # Then the two runs are one span with a sample on the gap's last frame, 2.16, that holds the sample at 2.08,
        # and the report still tells what the tracker found
        self.assertEqual(len(held["spans"]), 1)
        self.assertEqual(held["spans"][0], hidden["spans"][0] + [dict(hidden["spans"][0][-1], time=2.16)] + hidden["spans"][1])
        self.assertEqual((entry["tracked"], entry["lost"]), ([[1.88, 2.08], [2.2, 2.96]], [[0, 1.84], [2.12, 2.16]]))

    def test_gaps_interpolated(self):
        # Given the target lost between 2.08 and 2.2, with gaps interpolate
        interpolated, entry = self.found_again("interpolate")
        hidden, _ = self.found_again("hide")

        # Then the two runs are one span with no sample between them, which a span interpolates across
        self.assertEqual(interpolated["spans"], [hidden["spans"][0] + hidden["spans"][1]])
        self.assertEqual((entry["tracked"], entry["lost"]), ([[1.88, 2.08], [2.2, 2.96]], [[0, 1.84], [2.12, 2.16]]))

    def test_gaps_at_ends(self):
        # Given the target lost before 1.88 and after 2.8, the first and the last frame asked being 0 and 2.96
        for gaps in GAPS:
            motion, entry = self.found_again(gaps, last=2.8)

            # Then in every mode the frames before the first run and after the last are written in no span
            times = [sample["time"] for sample in samples(motion)]
            self.assertEqual((times[0], times[-1]), (1.88, 2.8), gaps)
            self.assertEqual(entry["lost"], [[0, 1.84], [2.12, 2.16], [2.84, 2.96]], gaps)

    def test_gaps_with_quads(self):
        # Given the target on a clip with a corner pin tracked with the planar tracker, lost between 2.08 and 2.2
        held, _ = self.found_again("hold", 2.96, True, "planar")
        interpolated, _ = self.found_again("interpolate", 2.96, True, "planar")

        # Then every sample holds a quad, the sample held on 2.16 the quad of 2.08, and interpolated the corners move
        # across the gap as the rest of the motion does
        held_samples = samples(held)
        self.assertTrue(all("quad" in sample for sample in held_samples + samples(interpolated)))
        self.assertEqual(sample_at(held, 2.16), dict(sample_at(held, 2.08), time=2.16))
        self.assertEqual(sample_at(held, 2.4)["quad"], [[300, 106], [488, 106], [488, 152], [300, 152]])
        self.assertEqual([sample["time"] for sample in samples(interpolated)], frames_from(1.88, 2.08) + frames_from(2.2, 2.96))

    def test_invalid_gaps(self):
        # Given gaps that are none of the three
        message = (
            "storyline[0]#shot.connected[3]#total: motion.gaps: {} is none of what the frames between two runs tracked are "
            "written as: hide, hold, interpolate"
        )
        for gaps in ("fill", "Hold", 1, None, ["hold"]):
            document = self.document([{"at": 2.4, "target": self.AGAIN}])
            document["storyline"][0]["connected"][3]["motion"]["gaps"] = gaps

            # Then each stops before frames runs, naming the three
            self.assertEqual(self.stop(document, self.calls), message.format(json.dumps(gaps)))
        self.assertEqual(Replay.log, [])


def frames_from(first, last):
    """The media times of the frames of `/media/moving.mp4` from one to another, 25 a second."""
    return [tool.rounded(index / 25) for index in range(round(first * 25), round(last * 25) + 1)]


def centroid(points):
    return [sum(point[axis] for point in points) / len(points) for axis in (0, 1)]


def similarity_fit(p, q):
    """The similarity x -> [[A, -B], [B, A]] x + t nearest to taking p to q by least squares, as (A, B, tx, ty), solved
    from its normal equations."""
    rows = []
    for (x, y), (u, v) in zip(p, q):
        rows.append(([x, -y, 1, 0], u))
        rows.append(([y, x, 0, 1], v))
    matrix = [[sum(row[i] * row[j] for row, _ in rows) for j in range(4)] + [sum(row[i] * value for row, value in rows)] for i in range(4)]
    for column in range(4):
        pivot = max(range(column, 4), key=lambda row: abs(matrix[row][column]))
        matrix[column], matrix[pivot] = matrix[pivot], matrix[column]
        for row in range(4):
            if row != column:
                factor = matrix[row][column] / matrix[column][column]
                matrix[row] = [value - factor * lead for value, lead in zip(matrix[row], matrix[column])]
    return tuple(matrix[index][4] / matrix[index][index] for index in range(4))


def carried(fit, points):
    a, b, tx, ty = fit
    return [[a * x - b * y + tx, b * x + a * y + ty] for x, y in points]


class Fit(unittest.TestCase):
    """Samples of a target whose quad on each frame is a known similarity image of it, and that image distorted by a
    perspective about its centroid, so no similarity takes the target to it."""

    TARGET = [[100, 200], [260, 214], [248, 306], [108, 292]]
    AGAIN = [[400, 120], [520, 150], [500, 230], [390, 210]]
    STEPS = (-2, -1, 1, 2, 3)

    def known(self, step):
        """The similarity of a frame, as (scale, angle in radians, translation)."""
        return 1 + 0.1 * step, 0.08 * step, (12 * step, -5 * step)

    def similar(self, step, points=None):
        points = points or self.TARGET
        scale, angle, (mx, my) = self.known(step)
        cx, cy = centroid(points)
        return [[cx + mx + scale * (math.cos(angle) * (x - cx) - math.sin(angle) * (y - cy)),
                 cy + my + scale * (math.sin(angle) * (x - cx) + math.cos(angle) * (y - cy))] for x, y in points]

    def distorted(self, step, points=None):
        quad = self.similar(step, points)
        cx, cy = centroid(quad)
        g, h = 0.0012 * step, -0.0009 * step
        return [[cx + (x - cx) / (1 + g * (x - cx) + h * (y - cy)), cy + (y - cy) / (1 + g * (x - cx) + h * (y - cy))] for x, y in quad]

    def walk(self, quads):
        """A walk of tracking/track from AGAIN on the frame at 1, each sample its quad's centroid with the scale and the
        rotation fitted from AGAIN, as `tracking/track` prints it, and its quad."""
        walk = []
        for step in (0,) + self.STEPS:
            quad = self.AGAIN if step == 0 else quads(step, self.AGAIN)
            scale, rotation = fitted(self.AGAIN, quad)
            walk.append({"time": tool.rounded(1 + 0.04 * step), "position": centroid(quad), "scale": scale, "rotation": rotation, "quad": quad})
        return sorted(walk, key=lambda sample: sample["time"])

    def assertSample(self, sample, quad):
        """That a sample is the centroid of a quad and the scale and rotation of the least squares similarity from the
        target to it, solved from its normal equations."""
        scale, rotation = fitted(self.TARGET, quad)
        self.assertAlmostEqual(sample["scale"], scale, places=5)
        self.assertAlmostEqual(sample["rotation"], rotation, places=5)
        for axis in (0, 1):
            self.assertAlmostEqual(sample["position"][axis], centroid(quad)[axis], places=5)

    def test_known_similarity(self):
        # Given quads that are similarity images of the target
        for step in self.STEPS:
            # When the similarity is fitted to each
            scale, rotation = tool.similarity(self.TARGET, self.similar(step))

            # Then it is the known one
            self.assertAlmostEqual(scale, self.known(step)[0], places=9)
            self.assertAlmostEqual(rotation, math.degrees(self.known(step)[1]), places=9)

    def test_fit_by_least_squares(self):
        # Given the distorted quads, which no similarity takes the target to
        for step in self.STEPS:
            quad = self.distorted(step)
            fit = similarity_fit(self.TARGET, quad)
            residual = sum((x - u) ** 2 + (y - v) ** 2 for (x, y), (u, v) in zip(carried(fit, self.TARGET), quad))
            self.assertGreater(residual, 1)

            # When the similarity is fitted to each
            scale, rotation = tool.similarity(self.TARGET, quad)

            # Then it is the least squares one, whose translation takes the target's centroid to the quad's
            self.assertAlmostEqual(scale, math.hypot(fit[0], fit[1]), places=9)
            self.assertAlmostEqual(rotation, math.degrees(math.atan2(fit[1], fit[0])), places=9)
            for axis in (0, 1):
                self.assertAlmostEqual(carried(fit, [centroid(self.TARGET)])[0][axis], centroid(quad)[axis], places=9)

    def test_refitted_without_quads(self):
        # Given a walk from AGAIN whose quads are similarity images of it, printed without them as the point tracker does
        walk = [{key: value for key, value in sample.items() if key != "quad"} for sample in self.walk(self.similar)]

        # When it is made relative to the target
        refitted = tool.refitted(walk, 1, self.AGAIN, self.TARGET, [sample["time"] for sample in walk])

        # Then each sample is the fit from the target to AGAIN carried by the walk's motion there, with no quad
        for step, sample in zip(sorted((0,) + self.STEPS), refitted):
            self.assertSample(sample, self.AGAIN if step == 0 else self.similar(step, self.AGAIN))
            self.assertNotIn("quad", sample)

    def test_refitted_with_quads(self):
        # Given a walk from AGAIN whose samples hold quads in perspective, as the planar tracker prints them
        walk = self.walk(self.distorted)

        # When it is made relative to the target
        refitted = tool.refitted(walk, 1, self.AGAIN, self.TARGET, [sample["time"] for sample in walk])

        # Then each sample is the fit from the target to its quad, which it keeps
        for printed, sample in zip(walk, refitted):
            self.assertSample(sample, printed["quad"])
            self.assertEqual(sample["quad"], printed["quad"])

    def test_turned(self):
        # Given rotations that pass half a turn on both sides of the reference sample, as an angle from -180 to 180 gives
        rotations = [100, 170, -160, 0, 170, -170, -100]

        # When they are turned
        turned = tool.turned([{"time": index, "rotation": rotation} for index, rotation in enumerate(rotations)], 3)

        # Then each goes on from the one beside it towards the reference sample
        self.assertEqual([sample["rotation"] for sample in turned], [-260, -190, -160, 0, 170, 190, 260])


def fitted(p, q):
    """The scale and the rotation in degrees of the least squares similarity from p to q."""
    a, b, _, _ = similarity_fit(p, q)
    return math.hypot(a, b), math.degrees(math.atan2(b, a))


class Homography(unittest.TestCase):
    def test_projective_map(self):
        # Given a quadrilateral and a rectangle
        quad = [[440, 360], [720, 380], [710, 560], [450, 550]]
        rectangle = [[0, 0], [272, 0], [272, 192], [0, 192]]

        # When the map from the quadrilateral to the rectangle is found
        sut = tool.homography(quad, rectangle)

        # Then it takes each corner to its counterpart, and the quadrilateral's centre inside the rectangle
        for point, corner in zip(quad, rectangle):
            self.assertEqual([round(value, 6) for value in tool.projected(sut, point)], corner)
        centre = tool.projected(sut, [580, 462.5])
        self.assertTrue(0 < centre[0] < 272 and 0 < centre[1] < 192)

    def test_degenerate(self):
        # Given a quadrilateral with three corners on one line
        quad = [[0, 0], [10, 0], [20, 0], [0, 10]]

        # Then no map is found
        self.assertIsNone(tool.homography(quad, [[0, 0], [1, 0], [1, 1], [0, 1]]))

    def test_beyond_horizon(self):
        # Given the map of a quadrilateral in perspective, and a point on the far side of its horizon
        sut = tool.homography([[0, 0], [100, 0], [60, 50], [40, 50]], [[0, 0], [1, 0], [1, 1], [0, 1]])

        # Then the point is carried nowhere
        self.assertIsNone(tool.projected(sut, [50, 1000]))


class Spans(unittest.TestCase):
    """Spans of the frames of a 25 frames a second video, tracked and lost, from the frames motion data names."""

    TIMES = [tool.rounded(index / 25) for index in range(75)]

    def spans(self, times, first=0, last=2.96):
        return tool.spans_of([{"time": time} for time in times], {"first": first, "last": last}, self.TIMES)

    def test_neighbouring_frames(self):
        # Given the frames of two walks that share no frame, and end on neighbouring frames at 1 and 1.04
        # When their spans are found
        tracked, lost = self.spans(frames_from(0, 1) + frames_from(1.04, 2.96))

        # Then they are one span, and no frame is lost
        self.assertEqual((tracked, lost), ([[0, 2.96]], []))

    def test_frames_apart(self):
        # Given frames with the frames from 1.04 to 1.96 left out
        # When their spans are found
        tracked, lost = self.spans(frames_from(0, 1) + frames_from(2, 2.96))

        # Then each run is a span of its own, and the frames between are the span lost
        self.assertEqual((tracked, lost), ([[0, 1], [2, 2.96]], [[1.04, 1.96]]))

    def test_times_named_within_a_frame(self):
        # Given samples whose times name the frames from 0.4 to 0.48 a microsecond late, as a frame's time may be
        # named by a time its presentation interval holds
        # When their spans are found
        tracked, lost = self.spans([0.400001, 0.440001, 0.480001], 0.4, 0.48)

        # Then each names its frame, and the span is named by the times of the frames
        self.assertEqual((tracked, lost), ([[0.4, 0.48]], []))

    def test_beyond_asked(self):
        # Given frames that reach before the first frame asked and stop before the last
        # When their spans are found
        tracked, lost = self.spans(frames_from(0.4, 2), 0.48, 2.96)

        # Then the span holds every frame tracked, and the frames lost are those asked after it
        self.assertEqual((tracked, lost), ([[0.4, 2]], [[2.04, 2.96]]))

    def test_gap_told(self):
        # Given spans tracked with frames lost between them, which reach both ends asked
        entry = {"place": "clips[0]", "media": "/media/moving.mp4", "tracked": [[0, 1], [2, 2.96]], "lost": [[1.04, 1.96]]}

        # When it is told
        line = tool.lost_text(entry)

        # Then the line names the frames lost and no end
        self.assertEqual(
            line,
            "clips[0]: motion: the target is tracked in /media/moving.mp4 from 0 to 1 and from 2 to 2.96, and lost from 1.04 to 1.96"
        )

    def test_one_end_told(self):
        # Given a span of one frame that reaches the first frame asked and not the last
        entry = {"place": "clips[0]", "media": "/media/moving.mp4", "tracked": [[0.2, 0.2]], "lost": [[0.24, 5.5]]}

        # When it is told
        line = tool.lost_text(entry)

        # Then the line names the one frame tracked by `at` and its time, and the frames lost after it
        self.assertEqual(line, "clips[0]: motion: the target is tracked in /media/moving.mp4 at 0.2, and lost from 0.24 to 5.5")

    def test_none_lost(self):
        # Then a request tracked over every frame asked is told by no line
        self.assertIsNone(tool.lost_text({"place": "clips[0]", "media": "/media/moving.mp4", "tracked": [[0, 2.96]], "lost": []}))


class Places(Case):
    """Documents of `fixtures/places.json`, each with the frames commands the tool ran on it in
    `fixtures/places.calls.json`."""

    documents = fixture("places.json")
    calls = fixture("places.calls.json")

    def place(self, name):
        return self.stop(copy.deepcopy(self.documents[name]), self.calls[name])

    def test_untracked(self):
        # Given an unparented rect asking to be tracked, and a storyline clip whose request names its corner pin
        # Then each stops, since its entry reports `motion` as null: neither has a parent whose media its motion lies on
        self.assertEqual(self.place("unparented"), "clips[0]: motion: timeline reports no video or image sequence for its motion to lie on")
        self.assertEqual(self.place("pin_output"), "storyline[0]#shot: motion: timeline reports no video or image sequence for its motion to lie on")

    def test_unwritten_target(self):
        # Given a title and a storyline clip whose motion requests name an area neither writes
        # Then each stops, naming the key
        self.assertEqual(
            self.place("no_target"),
            "storyline[0]#shot.connected[0]: motion (area): the clip writes no area, which the request names as its target"
        )
        self.assertIn("storyline[0]#shot: motion (area): the clip writes no area", self.place("two_targets"))

    def test_target_outside_tracked_pixels(self):
        # Given a title parented to the shot whose motion request names its mask, which is written in its text box
        # Then it stops, naming the space the key is written in
        self.assertEqual(
            self.place("title_mask"),
            "storyline[0]#shot.connected[0]#label: motion (mask): the clip writes its mask in the text box of "
            "storyline[0]#shot.connected[0]#label, not in the media pixels of storyline[0]#shot, whose media its motion lies on"
        )

    def test_keyframe_without_number_at(self):
        # Given a motion request that names a keyframed area, whose keyframe has no number at
        document = copy.deepcopy(self.documents["keyframed"])
        document["storyline"][0]["connected"][0]["keyframes"][1]["at"] = "1"

        # Then it stops, naming the keyframe
        self.assertIn("storyline[0]#shot.connected[0]: keyframes[1] needs a number at", self.stop(document, self.calls["keyframed"]))

    def test_request_and_clip_targets(self):
        # Given a target that is a ocr/find-text request, a clip target with a padding and one whose id is no string
        padded = copy.deepcopy(self.documents["clip_target"])
        padded["storyline"][0]["connected"][1]["motion"]["target"]["padding"] = 8
        numbered = copy.deepcopy(self.documents["clip_target"])
        numbered["storyline"][0]["connected"][1]["motion"]["target"]["clip"] = 1

        # Then each stops before frames runs, the first since a request's arguments are values
        self.assertIn('motion.target: a request\'s arguments are values, and this one holds a request for "ocr/find-text"', self.place("text_target"))
        self.assertEqual(
            self.stop(padded),
            'storyline[0]#shot.connected[1]: motion.target: unknown key "padding" in a clip target. Allowed: clip'
        )
        self.assertIn("motion.target.clip: a clip target names a clip by its id, a string", self.stop(numbered))
        self.assertEqual(Replay.log, [])

    def test_unfilled_target(self):
        # Given a motion request whose target key holds a ocr/find-text request, statically and in a keyframe
        document = copy.deepcopy(self.documents["clip_target"])
        clip = document["storyline"][0]["connected"][1]
        clip["area"] = {"tool": "ocr/find-text", "text": "Total"}
        clip["motion"] = {"tool": "tracking/follow", "target": "area"}
        keyframed = copy.deepcopy(document)
        del keyframed["storyline"][0]["connected"][1]["area"]
        keyframed["storyline"][0]["connected"][1]["keyframes"] = [
            {"at": 0, "area": [0, 0, 10, 10]}, {"at": 1, "area": {"tool": "ocr/find-text", "text": "Total"}}
        ]

        # Then each stops before frames runs, naming the request that is not filled
        self.assertEqual(
            self.stop(document),
            'storyline[0]#shot.connected[1]: motion: its target "area" holds a request for "ocr/find-text" at area, which is not '
            'filled yet: run frames ocr/find-text first, since the target is the value it finds'
        )
        self.assertIn('holds a request for "ocr/find-text" at keyframes[1].area', self.stop(keyframed))
        self.assertEqual(Replay.log, [])

    def test_target_forms(self):
        # Given requests without a target, and with a target that names no key a target lies in
        document = copy.deepcopy(self.documents["bad_key"])
        clip = document["storyline"][0]["connected"][0]
        messages = []
        for request in ({"tool": "tracking/follow"}, {"tool": "tracking/follow", "target": "position"}):
            clip["motion"] = request
            messages.append(self.stop(copy.deepcopy(document)))

        # Then each stops, naming what is wrong
        self.assertIn("a tracking/follow request names its target", messages[0])
        self.assertIn('motion.target: "position" is none of the clip\'s own keys a target lies in: area, cornerPin, crop, mask', messages[1])

    def test_unknown_key(self):
        # Given requests with a key they do not take, one of them a media time
        document = copy.deepcopy(self.documents["bad_key"])
        document["storyline"][0]["connected"][0]["motion"] = {"tool": "tracking/follow", "target": "area", "time": 0.4}

        # Then each stops before frames runs, naming the key
        self.assertIn('unknown key "padding" in a tracking/follow request. Allowed: gaps, keyframes, parts, target, tool, tracker', self.place("bad_key"))
        self.assertEqual(
            self.stop(document),
            'storyline[0]#shot.connected[0]: motion: unknown key "time" in a tracking/follow request. Allowed: gaps, keyframes, parts, target, tool, tracker'
        )
        self.assertEqual(Replay.log, [])


class Arguments(Case):
    def test_no_request(self):
        # Given a document whose motion is a boolean, and one whose only request is for another tool
        document = {"kind": "sequence", "storyline": [{"kind": "media", "media": "/media/moving.mp4", "motion": True, "connected": [
            {"kind": "rect", "area": {"tool": "ocr/find-text", "text": "Total"}, "motion": {"tool": "other", "target": "area"}}
        ]}]}

        # When the tool runs
        result = self.run_document(copy.deepcopy(document), [])

        # Then it is printed as it is, and frames is not run, so frames stops on what is not its own
        self.assertEqual(result, document)
        self.assertEqual(Replay.log, [])

    def test_misplaced(self):
        # Given a tracking/follow request as a clip's area
        document = {"kind": "sequence", "storyline": [{"kind": "media", "media": "/media/moving.mp4", "connected": [
            {"kind": "rect", "area": {"tool": "tracking/follow", "target": [0, 0, 10, 10]}}
        ]}]}

        # Then it stops, since it stands as a clip's motion
        self.assertIn("storyline[0].connected[0]: area: a tracking/follow request stands as a clip's motion", self.stop(document))

    def test_template_argument(self):
        # Given a motion request on a clip of a sequence argument of a template instance
        document = {"kind": "sequence", "storyline": [{"id": "card", "kind": "media", "media": {"kind": "template", "template": "studio/card", "args": {
            "screen": {"kind": "sequence", "storyline": [
                {"kind": "media", "media": "/media/moving.mp4", "motion": {"tool": "tracking/follow", "target": [0, 0, 10, 10]}}
            ]}
        }}}]}

        # When the tool runs
        message = self.stop(document)

        # Then it stops before frames is run, naming the argument, since where it lies is the template's
        self.assertEqual(message, "storyline[0]#card: media.args.screen.storyline[0].motion: a tracking/follow request stands among the arguments of a template instance, whose clips are its template's, so it is not filled: write the motion data")
        self.assertEqual(Replay.log, [])

    def test_relative_path(self):
        # Then a relative document path stops
        with self.assertRaises(tool.Stop) as raised:
            tool.parse(["edit.json"])
        self.assertIn("is not an absolute path", str(raised.exception))

    def test_global_options(self):
        # Then the global options of frames, which frames gives before the tool's own arguments, are passed on, and
        # --tracker is the tool's own
        self.assertEqual(
            tool.parse(["--decoder", "avfoundation", "--memory", "4GB", "/abs/edit.json", "--tracker", "planar"]),
            (["--decoder", "avfoundation", "--memory", "4GB"], "planar", [], "/abs/edit.json", None)
        )
        self.assertEqual(tool.parse(["/abs/edit.json"]), ([], None, [], "/abs/edit.json", None))

    def test_options_frames_does_not_take(self):
        # Then an option that is neither a global option of frames nor the tool's own stops
        for option in ("--ocr", "--languages"):
            with self.assertRaises(tool.Stop) as raised:
                tool.parse([option, "x", "/abs/edit.json"])
            self.assertEqual(str(raised.exception), f"unknown option {option}")

    def test_report_path(self):
        # Given a report path with an extension in upper case
        # When it is parsed
        report = tool.parse(["/a/b.json", "--report", "/a/b.report.JSON"])[4]

        # Then it is kept
        self.assertEqual(report, "/a/b.report.JSON")

        # And a relative path, another extension and the document's own path each stop before the document is read
        for path, message in (
            ("b.report.json", '--report "b.report.json" is not an absolute path, and paths are absolute'),
            ("/a/b.txt", '--report "/a/b.txt": a report is written to a .json file'),
            ("/a/b.json", '--report "/a/b.json": the report would be written over the document')
        ):
            with self.assertRaises(tool.Stop) as raised:
                tool.parse(["/nowhere/b.json" if path == "b.report.json" else "/a/b.json", "--report", path])
            self.assertEqual(str(raised.exception), message)

    def test_write_report(self):
        # Given a request filled
        path = os.path.join(self.directory(), "report.json")
        filled = [{"place": "clips[0]", "asked": [0, 2.96], "tracked": [[0, 2.96]]}]

        # When the report is written
        tool.TOOL.write_report(path, filled)

        # Then its first key names the tool and its version, the version of the pack tracking, and it holds the
        # requests
        with open(path, encoding="utf-8") as file:
            text = file.read()
        self.assertTrue(text.startswith('{\n  "tracking/follow": "0.1.0",'))
        self.assertEqual(json.loads(text), {"tracking/follow": "0.1.0", "requests": filled})


class Running(Case):
    """The tool run as frames runs it, its arguments, standard input, output and error and its exit code."""

    def main(self, arguments, standard_input=""):
        """The exit code, standard output and standard error of the tool run with arguments."""
        output = io.StringIO()
        error = io.StringIO()
        with mock.patch.object(sys, "argv", ["follow", *arguments]), \
                mock.patch.object(sys, "stdin", io.StringIO(standard_input)), \
                mock.patch.dict(os.environ, {"FRAMES_EXECUTABLE": "frames"}), \
                contextlib.redirect_stdout(output), contextlib.redirect_stderr(error):
            code = tool.main()
        return code, output.getvalue(), error.getvalue()

    def test_lost_target(self):
        # Given the video fixture, whose title's area the tracker loses, and a report path
        Replay.calls = fixture("video.calls.json")
        directory = self.directory()
        path = os.path.join(directory, "document.json")
        report = os.path.join(directory, "report.json")
        with open(path, "w", encoding="utf-8") as file:
            json.dump(fixture("video.json"), file)

        # When the tool runs
        code, output, error = self.main([path, "--report", report])

        # Then it succeeds and prints the filled document, says where the title was lost and where it was tracked below
        # the least confidence, and writes the report
        self.assertEqual(code, 0)
        self.assertEqual(json.loads(output), fixture("video.expected.json"))
        self.assertEqual(error, (
            "tracking/follow: storyline[0]#shot.connected[3]#total: motion: the target is tracked in /media/moving.mp4 "
            "from 1.88 to 2.08, and lost from 0 to 1.84 and from 2.12 to 2.96\n"
            "tracking/follow: storyline[0]#shot.connected[3]#total: motion: the target is tracked in /media/moving.mp4 "
            "with a confidence below the least asked at 2.08, where it may lie off the target\n"
        ))
        with open(report, encoding="utf-8") as file:
            written = json.load(file)
        self.assertEqual(written["tracking/follow"], "0.1.0")
        self.assertEqual([entry["tracked"] for entry in written["requests"]], [[[0, 2.96]]] * 3 + [[[1.88, 2.08]], [[0, 2]]])
        self.assertEqual([entry["lost"] for entry in written["requests"]], [[]] * 3 + [[[0, 1.84], [2.12, 2.96]], []])
        self.assertEqual([entry["lowConfidence"] for entry in written["requests"]], [[]] * 3 + [[[2.08, 2.08]], []])

    def test_empty_standard_input(self):
        # Given an empty standard input, as a tool before this one in a pipe that failed leaves it
        # When the tool reads the document from it
        code, output, error = self.main(["-"], "")

        # Then it stops, saying that standard input is empty
        self.assertEqual((code, output), (1, ""))
        self.assertEqual(error, "tracking/follow: standard input is empty, so there is no document to read\n")


class Failure(unittest.TestCase):
    def test_without_frames(self):
        # Given a document with a request, and no frames executable given
        path = os.path.join(tempfile.mkdtemp(prefix="follow-test-"), "document.json")
        self.addCleanup(shutil.rmtree, os.path.dirname(path), True)
        with open(path, "w", encoding="utf-8") as file:
            json.dump(fixture("video.json"), file)

        # When the tool runs
        with self.assertRaises(tool.Stop) as raised:
            tool.run([path], None)

        # Then it stops, since only frames gives the executable it runs
        self.assertEqual(str(raised.exception), "FRAMES_EXECUTABLE is not set: the tool is run by frames, as frames tracking/follow")

    def test_failed_command(self):
        # Given a frames that fails on every command, run with a global option
        directory = tempfile.mkdtemp(prefix="follow-test-")
        self.addCleanup(shutil.rmtree, directory, True)
        executable = os.path.join(directory, "frames")
        with open(executable, "w", encoding="utf-8") as file:
            file.write("#!/bin/sh\necho 'frames: no theme named \"brand/dark\"' >&2\nexit 1\n")
        os.chmod(executable, stat.S_IRWXU)
        sut = tool.Frames(executable, ["--theme", "brand/dark"])

        # When it runs a report
        with self.assertRaises(tool.Stop) as raised:
            sut.report(["timeline", "/abs/edit json.json", "--json"])

        # Then the stop shows the command line it ran, with its global options, and what frames printed
        self.assertEqual(
            str(raised.exception),
            f"{shlex.quote(executable)} --theme brand/dark timeline '/abs/edit json.json' --json failed: frames: no theme named \"brand/dark\""
        )

    def test_unknown_tracker(self):
        # Given a frames whose tracking/track knows no tracker "klt", run with a global option and the tracker of the
        # run point
        directory = tempfile.mkdtemp(prefix="follow-test-")
        self.addCleanup(shutil.rmtree, directory, True)
        executable = os.path.join(directory, "frames")
        with open(executable, "w", encoding="utf-8") as file:
            file.write("#!/bin/sh\necho 'tracking/track: --tracker: unknown tracker \"klt\". Known: planar, point' >&2\nexit 1\n")
        os.chmod(executable, stat.S_IRWXU)
        sut = tool.Frames(executable, ["--theme", "brand/dark"], "point")

        # When it tracks a target with the tracker "klt" a request names
        with self.assertRaises(tool.Stop) as raised:
            sut.track(tool.Media("/media/moving.mp4", None), 0.4, tool.Target("--area", [124, 202, 128, 88]), 0, None, "klt")

        # Then the stop shows the command line it ran, with --tracker klt after the tracker's arguments in the place of
        # the tracker of the run, and what it printed
        self.assertEqual(
            str(raised.exception),
            f"{shlex.quote(executable)} --theme brand/dark tracking/track /media/moving.mp4 --at 0.4 --area '[124, 202, 128, 88]' --to 0 "
            "--tracker klt --print report failed: tracking/track: --tracker: unknown tracker \"klt\". Known: planar, point"
        )


if __name__ == "__main__":
    unittest.main()
