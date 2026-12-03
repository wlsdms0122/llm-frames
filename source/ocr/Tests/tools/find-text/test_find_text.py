"""Checks the tool ocr/find-text of the pack `ocr` against frames output recorded in `fixtures/`, so it runs without
frames and without ocr/recognize.

Run from the repository root: python3 -m unittest discover -s source/ocr/Tests/tools/find-text

The documents of `fixtures/` name their media under `/media`, and each `*.calls.json` holds the frames commands the
tool ran on its document, `ocr/recognize` among them, with what each printed, the document it asks about written as
`<document>`, and each `*.expected.json` the document as the tool filled it. They are recorded from the real frames
and the real tool by `source/tool-support/recording/record.sh`, which renders the media from the documents of
`source/tool-support/recording/media/`: `board.png`, a 1280 by 720 still of six lines of text, `clip.mp4`, a 4 second
video at 25 frames a second that shows `Price 4.50` at the top left before 2 seconds and `Price 6.00` at the bottom
right from 2 seconds, `clip-frames`, an image sequence of its frames every half second, read at 2 frames a second,
`screen.png`, an 800 by 450 still of three lines of text with `Total 42,000` at its bottom right, and `moving.mp4`, a
3 second 640 by 360 video at 25 frames a second that shows `Total 42,000` at its top. A check that names a rectangle
found reads it from the recording, so the fixtures are recorded again without the checks changing.

The documents hold `tracking/follow` requests beside `ocr/find-text` ones, which the tool leaves as written. The
requests of `fixtures/nested.json` stand only inside compound clips written as sequence objects: the still's, one
level deep, and the video's, two levels deep inside a clip that shows its nested sequence from second 1, so the frame
its request is searched on is one the outer sequence never shows.
"""

import contextlib
import copy
import io
import json
import os
import shutil
import sys
import tempfile
import unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
FIXTURES = os.path.join(HERE, "fixtures")
PROGRAM = os.path.join(HERE, os.pardir, os.pardir, os.pardir, os.pardir, os.pardir, "packs", "ocr", "tools", "find-text", "find-text")
sys.path.insert(0, os.path.join(HERE, os.pardir, os.pardir, os.pardir, os.pardir, "tool-support", "recording"))
import recording
import tool_support
tool = recording.load(PROGRAM, "ocr_find_text")
Replay = recording.replay(tool.Frames)


def fixture(name):
    with open(os.path.join(FIXTURES, name), encoding="utf-8") as file:
        return json.load(file)


def recognised(calls, text, *arguments):
    """The rectangle the recorded `ocr/recognize` printed for the line with a text, in its run whose arguments begin
    with those given, the medium first."""
    output = next(call["output"] for call in calls if call["arguments"][:len(arguments) + 1] == ["ocr/recognize", *arguments])
    return next(line["rect"] for line in output["frames"][0]["lines"] if line["text"] == text)


def grown(rect, padding):
    """A rectangle grown by a padding on every side, as the tool writes it."""
    x, y, width, height = rect
    return [tool_support.rounded(value) for value in (x - padding, y - padding, width + 2 * padding, height + 2 * padding)]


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
        directory = tempfile.mkdtemp(prefix="find-text-test-")
        self.addCleanup(shutil.rmtree, directory, True)
        return directory

    def stop(self, document, calls=None, *options):
        with self.assertRaises(tool.Stop) as raised:
            self.run_document(document, calls or [], *options)
        return str(raised.exception)

    def commands(self, name):
        return [arguments for arguments in Replay.log if arguments[0] == name]


class Recorded(Case):
    def test_still(self):
        # Given a still under shapes, a point and a crop whose requests name its text
        document = fixture("still.json")

        # When the tool writes the rectangles
        result = self.run_document(document, fixture("still.calls.json"))

        # Then each is the rectangle ocr/recognize reports, padding included, and the still is read once
        self.assertEqual(result, fixture("still.expected.json"))
        self.assertEqual(len(self.commands("ocr/recognize")), 1)

    def test_video(self):
        # Given a video under keyframed areas, a speed, a time remap, a picture in picture, motion requests and an image
        # sequence
        document = fixture("video.json")

        # When the tool writes the rectangles
        result = self.run_document(document, fixture("video.calls.json"), "--languages", "en-US")

        # Then each is found on the frame its instant shows, and each frame is read once with the languages
        self.assertEqual(result, fixture("video.expected.json"))
        readings = self.commands("ocr/recognize")
        self.assertEqual(len(readings), len({tuple(arguments) for arguments in readings}))
        self.assertTrue(all(arguments[-2:] == ["--languages", "en-US"] for arguments in readings))

    def test_video_frames(self):
        # Given the video fixture
        calls = fixture("video.calls.json")
        result = self.run_document(fixture("video.json"), calls, "--languages", "en-US")

        # When the keyframes of the box on the first clip are read
        keyframes = result["storyline"][0]["connected"][0]["keyframes"]

        # Then the first lies on the line shown before 2 seconds and the second on the line shown after, each the line
        # ocr/recognize printed on its frame grown by the padding of 6
        self.assertEqual(keyframes[0]["area"], grown(recognised(calls, "Price 4.50", "/media/clip.mp4", "--json", "--at", "0.48"), 6))
        self.assertEqual(keyframes[1]["area"], grown(recognised(calls, "Price 6.00", "/media/clip.mp4", "--json", "--at", "3"), 6))

    def test_not_drawn(self):
        # Given a keyframe of a child of a looped clip past the end of the sequence, and keyframes of a child of a clip
        # at speed 2 and opacity 0, which draws nothing
        document = fixture("video.json")
        calls = fixture("video.calls.json")

        # When the tool writes the rectangles
        result = self.run_document(document, calls, "--languages", "en-US")

        # Then each is found on the frame the clip's time map shows there, which timeline --at gives: the line of the
        # frame at 2.48 for the looped clip, and those of the frames at 0.48 and at 2.48 for the clip at speed 2
        early = recognised(calls, "Price 4.50", "/media/clip.mp4", "--json", "--at", "0.48")
        late = recognised(calls, "Price 6.00", "/media/clip.mp4", "--json", "--at", "2.48")
        self.assertEqual(result["clips"][2]["keyframes"][2]["area"], late)
        self.assertEqual([keyframe["area"] for keyframe in result["clips"][4]["keyframes"]], [early, late])
        self.assertIn(["timeline", "<document>", "--at", "12", "--json"], Replay.log)
        self.assertEqual(self.commands("evaluate") + self.commands("locate") + self.commands("probe"), [])

    def test_image_sequence(self):
        # Given an image sequence's crop and a child's area, both requests for ocr/find-text
        calls = fixture("video.calls.json")
        result = self.run_document(fixture("video.json"), calls, "--languages", "en-US")

        # When the image sequence is read
        sequence = result["storyline"][3]

        # Then its directory is read once with ocr/recognize at the rate its media form writes, at the frame shown at its
        # in, and its crop is the line found there grown by the padding of 10
        line = recognised(calls, "Price 4.50", "/media/clip-frames")
        self.assertEqual(sequence["crop"], grown(line, 10))
        self.assertEqual(sequence["connected"][0]["area"], line)
        self.assertEqual([arguments for arguments in self.commands("ocr/recognize") if "/media/clip-frames" in arguments], [
            ["ocr/recognize", "/media/clip-frames", "--json", "--fps", "2", "--at", "1", "--languages", "en-US"]
        ])

    def test_motion_requests_kept(self):
        # Given tracking/follow requests that name an ocr/find-text request's key and an area
        document = fixture("video.json")

        # When the tool writes the rectangles
        calls = fixture("video.calls.json")
        result = self.run_document(copy.deepcopy(document), calls, "--languages", "en-US")

        # Then each motion request is left as written, and the area it names is the rectangle found on the clip's instant
        shot = result["storyline"][0]
        self.assertEqual(shot["motion"], document["storyline"][0]["motion"])
        self.assertEqual([clip["motion"] for clip in shot["connected"][1:]], [clip["motion"] for clip in document["storyline"][0]["connected"][1:]])
        self.assertEqual(shot["connected"][1]["area"], recognised(calls, "Price 4.50", "/media/clip.mp4", "--json", "--at", "0"))

    def test_report_still(self):
        # Given the still fixture
        document = fixture("still.json")

        # When the tool writes the rectangles with their report
        calls = fixture("still.calls.json")
        result, report = self.run_with_report(copy.deepcopy(document), calls)

        # Then each request filled is reported in the order of the document, with its place, its request as written,
        # the still read, the lines it matched and the rectangle written
        self.assertEqual([(entry["place"], entry["key"]) for entry in report], [
            ("storyline[0]#board.connected[0]#sour", "area"),
            ("storyline[0]#board.connected[1]#total", "area"),
            ("storyline[0]#board.connected[2]#range", "area"),
            ("storyline[0]#board.connected[3]#note", "position.area"),
            ("storyline[1]#zoom", "crop")
        ])
        self.assertEqual(report[1], {
            "place": "storyline[0]#board.connected[1]#total", "key": "area",
            "request": {"tool": "ocr/find-text", "text": "Total", "nth": 1, "padding": 8},
            "media": "/media/board.png", "mediaTime": None, "page": None,
            "lines": [{"text": "Total saved 1.00", "rect": recognised(calls, "Total saved 1.00", "/media/board.png")}],
            "rect": result["storyline"][0]["connected"][1]["area"]
        })
        self.assertEqual([line["text"] for line in report[2]["lines"]], ["Flat white 4.50", "Sourdough 6.00", "Total 10.50"])
        self.assertEqual(report[3]["rect"], result["storyline"][0]["connected"][3]["position"]["area"])

    def test_report_video(self):
        # Given the video fixture
        # When the tool writes the rectangles with their report
        result, report = self.run_with_report(fixture("video.json"), fixture("video.calls.json"), "--languages", "en-US")

        # Then each keyframe's request names the frame read by its media time and the line shown on it
        keyframes = [entry for entry in report if entry["place"] == "storyline[0]#v.connected[0]#k"]
        self.assertEqual([(entry["key"], entry["media"], entry["mediaTime"], entry["page"]) for entry in keyframes], [
            ("keyframes[0].area", "/media/clip.mp4", 0.48, None), ("keyframes[1].area", "/media/clip.mp4", 3, None)
        ])
        self.assertEqual([[line["text"] for line in entry["lines"]] for entry in keyframes], [["Price 4.50"], ["Price 6.00"]])
        self.assertEqual([entry["rect"] for entry in keyframes], [keyframe["area"] for keyframe in result["storyline"][0]["connected"][0]["keyframes"]])

    def test_nested(self):
        # Given requests inside compound clips written as sequence objects, one and two levels deep
        document = fixture("nested.json")

        # When the tool writes the rectangles
        result = self.run_document(document, fixture("nested.calls.json"), "--languages", "en-US")

        # Then each is the rectangle ocr/recognize reports in the nested clip's media, and only the nested sequences are read
        self.assertEqual(result, fixture("nested.expected.json"))
        self.assertEqual([arguments for arguments in self.commands("timeline")], [
            ["timeline", "<document>", "--nested", "storyline[0]#frame", "--json"],
            ["timeline", "<document>", "--nested", "clips[0]#deep.media.storyline[0]#inner", "--json"],
            ["timeline", "<document>", "--nested", "storyline[0]#frame", "--at", "0", "--json"],
            ["timeline", "<document>", "--nested", "clips[0]#deep.media.storyline[0]#inner", "--at", "0.4", "--json"]
        ])

    def test_nested_frame(self):
        # Given a request on a video two levels deep whose instant is 0.4 on its nested sequence's own clock
        # When the tool writes the rectangles with their report
        result, report = self.run_with_report(fixture("nested.json"), fixture("nested.calls.json"), "--languages", "en-US")

        # Then the frame read is the one that instant shows on the nested clock, and the report names the nested place
        self.assertEqual([(entry["place"], entry["key"], entry["media"], entry["mediaTime"]) for entry in report], [
            ("storyline[0]#frame.media.storyline[0]#shot.connected[0]#box", "area", "/media/screen.png", None),
            ("storyline[0]#frame.media.storyline[0]#shot.connected[1]", "position.area", "/media/screen.png", None),
            ("clips[0]#deep.media.storyline[0]#inner.media.storyline[0]#move.connected[0]", "area", "/media/moving.mp4", 0.4)
        ])
        self.assertEqual([[line["text"] for line in entry["lines"]] for entry in report], [["Total 42,000"], ["Invoice 2026-11"], ["Total 42,000"]])
        moved = result["clips"][0]["media"]["storyline"][0]["media"]["storyline"][0]["connected"][0]
        self.assertEqual(moved["area"], report[2]["rect"])
        self.assertEqual(moved["motion"], {"tool": "tracking/follow", "target": "area"})

    def test_no_text_forms(self):
        # Given a document whose areas are rectangles
        document = {"kind": "sequence", "storyline": [{"kind": "solid", "color": "#000000", "duration": 1}]}

        # When the tool runs
        result = self.run_document(copy.deepcopy(document), [])

        # Then the document is unchanged and frames is not run
        self.assertEqual(result, document)
        self.assertEqual(Replay.log, [])


class Matching(unittest.TestCase):
    """What a request finds among the lines of a reading, written here as `ocr/recognize` prints one: six lines of a
    1280 by 720 picture."""

    reading = tool.Reading([1280, 720], [
        {"text": "Receipt", "rect": [84, 86, 226, 54]},
        {"text": "Flat white 4.50", "rect": [80, 213, 212, 23]},
        {"text": "Sourdough 6.00", "rect": [80, 302, 232, 30]},
        {"text": "Total 10.50", "rect": [78, 393, 160, 23]},
        {"text": "Total saved 1.00", "rect": [78, 483, 238, 23]},
        {"text": "Thank you", "rect": [758, 483, 153, 29]}
    ])

    def find(self, form):
        return tool.find(form, self.reading, "place", "board.png")[0]

    def test_whitespace(self):
        # Given text written without its spaces
        # When it is found
        rect = self.find({"text": "Flatwhite"})

        # Then the line that holds it with spaces matches
        self.assertEqual(rect, [80, 213, 212, 23])

    def test_ambiguous(self):
        # Given text two lines contain
        # When it is found without nth
        with self.assertRaises(tool.Stop) as raised:
            self.find({"text": "Total"})

        # Then it stops and lists both with their rectangles
        message = str(raised.exception)
        self.assertIn("[78, 393, 160, 23]  Total 10.50", message)
        self.assertIn("[78, 483, 238, 23]  Total saved 1.00", message)

    def test_nth(self):
        # Given text two lines contain
        # When the second is asked for with padding
        rect = self.find({"text": "Total", "nth": 1, "padding": 8})

        # Then it is the second in ocr/recognize's order, grown on every side
        self.assertEqual(rect, [70, 475, 254, 39])

    def test_no_match(self):
        # Given text no line contains, and an nth past the matches
        # When each is found
        # Then each stops naming the text, the nth and the media
        with self.assertRaises(tool.Stop) as raised:
            self.find({"text": "Espresso"})
        self.assertIn('"Espresso" (no nth) matches no recognised line in board.png', str(raised.exception))
        with self.assertRaises(tool.Stop) as raised:
            self.find({"text": "Total", "nth": 2})
        self.assertIn('"Total" nth 2 is past the 2 recognised lines that contain it in board.png', str(raised.exception))

    def test_no_match_outside_ascii(self):
        # Given text in Hangul that no line contains
        # When it is found
        with self.assertRaises(tool.Stop) as raised:
            self.find({"text": "합계"})

        # Then the stop names the text as written
        self.assertEqual(str(raised.exception), 'place: "합계" (no nth) matches no recognised line in board.png')

    def test_range(self):
        # Given a range from one line to another
        # When it is found
        rect = self.find({"from": "Flat white", "to": "Total 10", "padding": 12})

        # Then it covers both and every line whose centre lies between them, grown by the padding
        self.assertEqual(rect, [66, 201, 258, 227])

    def test_aspect_ratio(self):
        # Given a line of the 1280 by 720 picture, padded by 8 to [70, 385, 176, 39]
        # When it is grown to a landscape ratio and to a portrait one
        landscape = self.find({"text": "Total 10", "padding": 8, "aspectRatio": [16, 9]})
        portrait = self.find({"text": "Total 10", "padding": 8, "aspectRatio": [9, 16]})

        # Then each keeps the padded width, grows its height about the centre to the ratio and holds the text
        self.assertEqual(landscape, [70, 355, 176, 99])
        self.assertEqual(portrait, [70, 248.055556, 176, 312.888889])

    def test_aspect_ratio_slides_inside(self):
        # Given the top line, whose portrait rectangle about its centre reaches above the picture, and a line whose
        # padding reaches past the left edge
        top = self.find({"text": "Receipt", "aspectRatio": [9, 16]})
        edge = self.find({"text": "Flat white", "padding": 90, "aspectRatio": [1, 1]})

        # When each is grown, Then it slides down to the top edge, and the part inside the picture is grown
        self.assertEqual(top, [84, 0, 226, 401.777778])
        self.assertEqual(edge, [0, 33.5, 382, 382])

    def test_aspect_ratio_too_wide(self):
        # Given lines from the top of the board to its bottom, padded
        # When they are grown to a ratio the board cannot hold around them
        with self.assertRaises(tool.Stop) as raised:
            self.find({"from": "Receipt", "to": "Total saved", "padding": 8, "aspectRatio": [16, 1]})

        # Then it stops naming the picture, its size, the ratio and the padded text
        self.assertIn("place: board.png is 1280x720, which holds no rectangle of aspect ratio 16:1 around", str(raised.exception))
        self.assertIn("the padded text inside it", str(raised.exception))

    def test_aspect_ratio_form(self):
        # Given aspect ratios written as a number, a list of one, and with a part at 0
        # When each request is checked, Then each stops naming the form
        for ratio in (1.78, [16], [16, 0], [16, True]):
            with self.assertRaises(tool.Stop) as raised:
                tool.check_text_form({"tool": "ocr/find-text", "text": "Total", "aspectRatio": ratio}, "place")
            self.assertEqual(str(raised.exception), "place: aspectRatio is [w, h], two numbers above 0")


class Places(Case):
    """Documents of `fixtures/places.json`, each with the frames commands the tool ran on it in
    `fixtures/places.calls.json`."""

    board = "/media/board.png"
    documents = fixture("places.json")
    calls = fixture("places.calls.json")

    def place(self, name):
        return self.stop(copy.deepcopy(self.documents[name]), self.calls[name])

    def test_unparented(self):
        # Given an unparented shape that names text
        # When the tool runs
        message = self.place("unparented")

        # Then it stops, since its timeline entry reports its space as output pixels
        self.assertIn("storyline[0]#b.connected[0]: area: the place is not in a medium's pixels", message)
        self.assertIn("it is written in output pixels", message)

    def test_title_mask(self):
        # Given a title whose mask names text
        # When the tool runs
        message = self.place("title_mask")

        # Then it stops, since its entry reports its own space as its text box
        self.assertIn("mask.area: the place is not in a medium's pixels", message)
        self.assertIn("it is written in the text box of storyline[0]#b.connected[0]", message)

    def test_parent_refused_by_space(self):
        # Given a shape parented to a title, and one parented to a solid
        # When the tool runs on each
        title = self.place("parent_title")
        solid = self.place("parent_solid")

        # Then each stops on the space its entry reports, the title's box and output pixels
        self.assertIn("storyline[0]#b.connected[1]: area: the place is not in a medium's pixels", title)
        self.assertIn("it is written in the box of storyline[0]#b.connected[0]#t", title)
        self.assertNotIn("clip's area", title)
        self.assertIn("storyline[0]#s.connected[0]: area: the place is not in a medium's pixels", solid)
        self.assertIn("it is written in output pixels", solid)

    def test_parent_shape(self):
        # Given a shape whose area names text and a title whose point names text, each parented to a rect placed by
        # width and height
        # When the tool runs on each
        area = self.place("parent_rect")
        point = self.place("parent_rect_point")

        # Then each stops naming the parent's box and how the place is written as the parent's clip area
        self.assertIn("it is written in the box of storyline[0]#b.connected[0]#t, a rect placed by width and height, "
                      'so write the place as that clip\'s area: {"clip": "t"}', area)
        self.assertIn('write the place as that clip\'s area: {"area": {"clip": "t"}, "point": "bottom-right"}', point)

    def test_parent_corner_pin(self):
        # Given a shape parented to a clip with a corner pin, which is parented to a still
        document = copy.deepcopy(self.documents["parent_corner_pin"])

        # When the tool runs
        result = self.run_document(document, self.calls["parent_corner_pin"])

        # Then it is found in the still's pixels, the space the corner pin is written in, as its entry reports
        area = result["storyline"][0]["connected"][1]["area"]
        self.assertEqual(area, recognised(self.calls["parent_corner_pin"], "Total saved 1.00", self.board))
        self.assertEqual(self.commands("ocr/recognize"), [["ocr/recognize", self.board, "--json"]])

    def test_other_requests_only(self):
        # Given a document whose only requests are for another tool, one with an ocr/find-text request as its argument,
        # and an area written as text without a tool
        document = {"kind": "sequence", "storyline": [{"id": "b", "kind": "media", "media": self.board, "duration": 2, "connected": [
            {"parent": "b", "kind": "rect", "area": [0, 0, 10, 10], "motion": {"tool": "tracking/follow", "target": "area"}},
            {"parent": "b", "kind": "rect", "area": [0, 0, 10, 10],
             "motion": {"tool": "tracking/follow", "target": {"tool": "ocr/find-text", "text": "Total"}}},
            {"parent": "b", "kind": "rect", "area": {"text": "Total"}}
        ]}]}

        # When the tool runs
        result = self.run_document(copy.deepcopy(document), [])

        # Then the document is printed as written and frames is not run, so frames stops on what is not its own
        self.assertEqual(result, document)
        self.assertEqual(Replay.log, [])

    def test_request_where_no_area_stands(self):
        # Given an ocr/find-text request as a clip's motion
        document = {"kind": "sequence", "storyline": [{"id": "b", "kind": "media", "media": self.board, "duration": 2, "connected": [
            {"parent": "b", "kind": "rect", "area": [0, 0, 10, 10], "motion": {"tool": "ocr/find-text", "text": "Total"}}
        ]}]}

        # When the tool runs
        message = self.stop(document)

        # Then it stops, since the request stands where no area does
        self.assertIn("storyline[0]#b.connected[0]: motion: an ocr/find-text request stands where an area does", message)
        self.assertEqual(Replay.log, [])

    def test_vertex_point(self):
        # Given a path and a path mask whose vertices stand at points of requested areas, and a corner pin's point
        request = {"tool": "ocr/find-text", "text": "Total"}
        clip = tool_support.Clip({"parent": "b", "kind": "path", "points": [[0, 0], {"vertex": {"area": request, "point": "right"}}],
                                  "mask": {"kind": "path", "points": [[0, 0], [10, 0], {"vertex": {"area": request, "point": "top"}, "inTangent": [1, 0]}]},
                                  "cornerPin": [[0, 0], {"area": request, "point": "top-right"}, [10, 10], [0, 10]]}, "place")

        # When the requests of the clip are collected
        found = tool.text_forms(clip)

        # Then each is found as the area of its point, a vertex's under its `vertex`
        self.assertEqual(sorted(entry.path for entry in found), ["cornerPin[1].area", "mask.points[2].vertex.area", "points[1].vertex.area"])

    def test_area_point_written_as_vertex(self):
        # Given a path whose points hold a point of a requested area written in place of a vertex object
        document = {"kind": "sequence", "storyline": [{"id": "b", "kind": "media", "media": self.board, "duration": 2, "connected": [
            {"parent": "b", "kind": "path", "points": [[0, 0], {"area": {"tool": "ocr/find-text", "text": "Total"}, "point": "right"}]}
        ]}]}

        # When the tool runs
        message = self.stop(document)

        # Then it stops, since an object in points is a vertex and the request stands where no area does
        self.assertIn("storyline[0]#b.connected[0]: points[1].area: an ocr/find-text request stands where an area does", message)
        self.assertEqual(Replay.log, [])

    def test_probe_fills_other_requests(self):
        # Given a document with requests for another tool in an area, a mask's area and a motion, and one in a point
        document = {"kind": "sequence", "storyline": [{"id": "b", "kind": "media", "media": self.board, "duration": 2, "connected": [
            {"parent": "b", "kind": "rect", "area": {"tool": "other", "name": "box"},
             "mask": {"kind": "rect", "area": {"tool": "other", "name": "hole"}},
             "motion": {"tool": "tracking/follow", "target": "area"}}
        ]}]}
        pointed = copy.deepcopy(document)
        pointed["storyline"][0]["connected"][0]["position"] = {"tool": "other", "name": "pin"}

        # When the document frames is asked about is written
        probe = tool.TOOL.probe_document(document)

        # Then each area holds a placeholder rectangle, the motion request is gone, and the document is as written
        clip = probe["storyline"][0]["connected"][0]
        self.assertEqual((clip["area"], clip["mask"]["area"], "motion" in clip), (tool_support.PLACEHOLDER, tool_support.PLACEHOLDER, False))
        self.assertEqual(document["storyline"][0]["connected"][0]["area"], {"tool": "other", "name": "box"})

        # And a request where it has no value to stand in stops, naming its tool
        with self.assertRaises(tool.Stop) as raised:
            tool.TOOL.probe_document(pointed)
        self.assertIn('storyline[0]#b.connected[0]: position: a request for "other" stands where ocr/find-text has no value', str(raised.exception))

    def test_template_argument(self):
        # Given a crop that names text in a sequence argument of a template instance
        document = {"kind": "sequence", "storyline": [{"id": "card", "kind": "media", "media": {"kind": "template", "template": "studio/card", "args": {
            "screen": {"kind": "sequence", "storyline": [
                {"kind": "media", "media": self.board, "duration": 2, "crop": {"tool": "ocr/find-text", "text": "Total"}}
            ]}
        }}}]}

        # When the tool runs
        message = self.stop(document)

        # Then it stops before frames is run, naming the argument, since where it lies is the template's
        self.assertEqual(message, "storyline[0]#card: media.args.screen.storyline[0].crop: an ocr/find-text request stands among the arguments of a template instance, whose clips are its template's, so it is not filled: write the rectangle")
        self.assertEqual(Replay.log, [])

    def test_template_argument_in_nested_sequence(self):
        # Given a template instance inside a compound clip whose argument is a request
        document = {"kind": "sequence", "storyline": [{"id": "outer", "kind": "media", "media": {"kind": "sequence", "clips": [
            {"id": "card", "kind": "media", "at": [0, 2], "media": {"kind": "template", "template": "studio/card", "args": {"box": {"tool": "ocr/find-text", "text": "Total"}}}}
        ]}}]}

        # When the tool runs
        message = self.stop(document)

        # Then it stops at the instance's nested place
        self.assertEqual(message, "storyline[0]#outer.media.clips[0]#card: media.args.box: an ocr/find-text request stands among the arguments of a template instance, whose clips are its template's, so it is not filled: write the rectangle")

    def test_mixed_form(self):
        # Given an ocr/find-text request that mixes its text with a clip area's key
        document = {"kind": "sequence", "storyline": [{"id": "b", "kind": "media", "media": self.board, "duration": 2, "connected": [
            {"parent": "b", "kind": "rect", "area": {"tool": "ocr/find-text", "text": "Total", "clip": "b"}}
        ]}]}

        # When the tool runs
        message = self.stop(document)

        # Then it stops on the unknown key
        self.assertIn('unknown key "clip" in an ocr/find-text request', message)


class Reading(unittest.TestCase):
    def test_recognize_arguments(self):
        # Given frames whose report records what it is asked
        asked = []
        frames = tool.Frames("frames", ["--decoder", "avfoundation"])
        frames.report = lambda arguments: asked.append(arguments) or {"size": [612, 792], "frames": [{"time": 0, "lines": []}]}

        # When a page is read twice in a colour space with languages
        page = tool.Picture("/media/deck.pdf", None, 3, None)
        frames.recognize(page, "display-p3", "ko-KR,en-US")
        frames.recognize(page, "display-p3", "ko-KR,en-US")

        # Then it is read once, with the page, the colour space and the languages
        self.assertEqual(asked, [[
            "ocr/recognize", "/media/deck.pdf", "--json", "--page", "3", "--color-space", "display-p3", "--languages", "ko-KR,en-US"
        ]])

    def test_failed_command(self):
        # Given a frames that stops on every command, run with a theme and without
        directory = tempfile.mkdtemp(prefix="find-text-test-")
        self.addCleanup(shutil.rmtree, directory, True)
        executable = os.path.join(directory, "frames")
        with open(executable, "w", encoding="utf-8") as file:
            file.write('#!/bin/sh\necho \'frames: shape style "outline" is not in shapes\' >&2\nexit 1\n')
        os.chmod(executable, 0o755)

        # When each runs timeline
        messages = []
        for options in (["--theme", "house/house", "--decoder", "avfoundation"], []):
            with self.assertRaises(tool.Stop) as raised:
                tool.Frames(executable, options).report(["timeline", "/tmp/a b/document.json", "--json"])
            messages.append(str(raised.exception))

        # Then each names the command line it ran, its global options included, and what frames said
        self.assertEqual(messages, [
            f"{executable} --theme house/house --decoder avfoundation timeline '/tmp/a b/document.json' --json failed: "
            'frames: shape style "outline" is not in shapes',
            f"{executable} timeline '/tmp/a b/document.json' --json failed: frames: shape style \"outline\" is not in shapes"
        ])

    def test_options(self):
        # Given the global options frames passes before the tool's arguments
        # When they are parsed
        options, document, languages, report = tool.parse(
            ["--theme", "demo/dark", "--memory", "4GB", "/a/b.json", "--languages", "en-US"]
        )

        # Then the global options are kept for every frames command and the languages for ocr/recognize
        self.assertEqual(options, ["--theme", "demo/dark", "--memory", "4GB"])
        self.assertEqual(document, "/a/b.json")
        self.assertEqual(languages, "en-US")
        self.assertIsNone(report)

    def test_report_path(self):
        # Given a report path with an extension in upper case
        # When it is parsed
        report = tool.parse(["/a/b.json", "--report", "/a/b.report.JSON"])[3]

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

    def test_without_frames(self):
        # Given a document with a request, and no frames executable given
        document = fixture("still.json")
        path = os.path.join(tempfile.mkdtemp(prefix="find-text-test-"), "document.json")
        self.addCleanup(shutil.rmtree, os.path.dirname(path), True)
        with open(path, "w", encoding="utf-8") as file:
            json.dump(document, file)

        # When the tool runs
        with self.assertRaises(tool.Stop) as raised:
            tool.run([path], None)

        # Then it stops, since only frames gives the executable it runs
        self.assertEqual(str(raised.exception), "FRAMES_EXECUTABLE is not set: the tool is run by frames, as frames ocr/find-text")

    def test_empty_standard_input(self):
        # Given an empty standard input, as a tool before this one in a pipe that failed leaves it
        error = io.StringIO()
        with mock.patch.object(sys, "argv", ["find-text", "-"]), mock.patch.object(sys, "stdin", io.StringIO("")), \
                contextlib.redirect_stderr(error):
            # When the tool reads the document from it
            code = tool.main()

        # Then it stops, saying that standard input is empty
        self.assertEqual(code, 1)
        self.assertEqual(error.getvalue(), "ocr/find-text: standard input is empty, so there is no document to read\n")

    def test_write_report(self):
        # Given a request filled
        directory = tempfile.mkdtemp(prefix="find-text-test-")
        self.addCleanup(shutil.rmtree, directory, True)
        path = os.path.join(directory, "report.json")
        filled = [{"place": "clips[0]", "key": "area", "rect": [1, 2, 3, 4]}]

        # When the report is written
        tool.TOOL.write_report(path, filled)

        # Then its first key names the tool and its version, the version of the pack ocr, and it holds the requests
        with open(path, encoding="utf-8") as file:
            text = file.read()
        self.assertTrue(text.startswith('{\n  "ocr/find-text": "0.1.0",'))
        self.assertEqual(json.loads(text), {"ocr/find-text": "0.1.0", "requests": filled})


if __name__ == "__main__":
    unittest.main()
