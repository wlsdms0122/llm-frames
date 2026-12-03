"""Checks the tool text/counter of the pack `text`. The tool runs no frames command, so the check needs none.

Run from the repository root: python3 -m unittest discover -s source/text/Tests/tools/counter
"""

import contextlib
import importlib.machinery
import importlib.util
import io
import json
import os
import sys
import unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
PROGRAM = os.path.join(HERE, os.pardir, os.pardir, os.pardir, os.pardir, os.pardir, "packs", "text", "tools", "counter", "counter")
# The program is in the pack's directory, which is installed by copying it as it stands, so no bytecode is written
# beside it.
sys.dont_write_bytecode = True
loader = importlib.machinery.SourceFileLoader("text_counter", PROGRAM)
spec = importlib.util.spec_from_loader("text_counter", loader)
sut = importlib.util.module_from_spec(spec)
loader.exec_module(sut)

TITLE = {"text": [{"text": "{value}", "style": "figure"}, {"text": " users"}], "style": "title", "placement": "center"}


def document(request, fps=4):
    return {
        "kind": "sequence",
        "format": {"size": [1920, 1080], "fps": fps},
        "storyline": [{"kind": "solid", "color": "#000000", "duration": 4,
                       "connected": [{"kind": "media", "at": [0, 4], "media": request}]}],
    }


def media_of(filled):
    return filled["storyline"][0]["connected"][0]["media"]


def numbers_of(media):
    return [(clip["at"], clip["text"][0]["text"]) for clip in media["clips"]]


def stop_of(request, **keys):
    with unittest.TestCase().assertRaises(sut.Stop) as raised:
        sut.filled(document(request, **keys), document(request, **keys), "")
    return str(raised.exception)


class CounterTests(unittest.TestCase):
    def test_fills_a_request_with_a_compound_clip_that_reaches_its_end_on_the_last_frame_of_the_count(self):
        # Given
        request = {"tool": "text/counter", "to": 3, "duration": 1, "hold": 0.5, "title": TITLE}

        # When
        media = media_of(sut.filled(document(request), document(request), ""))

        # Then
        self.assertEqual(media["kind"], "sequence")
        self.assertEqual(media["format"], {"size": [1920, 1080], "background": "#00000000"})
        self.assertEqual(media["storyline"], [{"kind": "solid", "color": "#00000000", "duration": 1.5}])
        self.assertEqual(numbers_of(media), [([0, 0.25], "0"), ([0.25, 0.5], "1"), ([0.5, 0.75], "2"), ([0.75, 1.5], "3")])
        self.assertEqual(media["clips"][1], {"kind": "title", "at": [0.25, 0.5], "style": "title", "placement": "center",
                                             "text": [{"text": "1", "style": "figure"}, {"text": " users"}]})

    def test_frames_that_show_one_number_are_one_title(self):
        # Given
        request = {"tool": "text/counter", "to": 1, "duration": 2, "title": TITLE}

        # When
        media = media_of(sut.filled(document(request), document(request), ""))

        # Then: 8 frames at 0, 1/7, ..., 1, which round to 0 four times and to 1 four times
        self.assertEqual(numbers_of(media), [([0, 1], "0"), ([1, 2], "1")])

    def test_counts_by_its_ease_down_as_well_as_up(self):
        # Given
        eased = {"tool": "text/counter", "to": 100, "duration": 1, "ease": "ease-out", "title": TITLE}
        down = {"tool": "text/counter", "from": 10, "to": 0, "duration": 1, "ease": [0, 0, 1, 1], "title": TITLE}

        # When
        eased_numbers = [text for _, text in numbers_of(media_of(sut.filled(document(eased), document(eased), "")))]
        down_numbers = [text for _, text in numbers_of(media_of(sut.filled(document(down), document(down), "")))]

        # Then: 1 - (1 - u)^3 at u = 0, 1/3, 2/3, 1, and a Bezier on the diagonal is linear
        self.assertEqual(eased_numbers, ["0", "70", "96", "100"])
        self.assertEqual(down_numbers, ["10", "7", "3", "0"])

    def test_writes_a_number_with_its_decimals_and_separator(self):
        self.assertEqual(sut.number_text(1234567.891, 2, ","), "1,234,567.89")
        self.assertEqual(sut.number_text(999.5, 0, ","), "1,000")
        self.assertEqual(sut.number_text(0.5, 0, ""), "1")
        self.assertEqual(sut.number_text(-0.4, 0, ""), "0")
        self.assertEqual(sut.number_text(-1234.5, 1, " "), "-1 234.5")
        self.assertEqual(sut.number_text(12, 2, ""), "12.00")

    def test_takes_its_frame_and_rate_from_the_request_before_the_sequence_it_is_in(self):
        # Given
        request = {"tool": "text/counter", "to": 1, "duration": 1, "size": [600, 200], "fps": 2, "title": TITLE}
        nested = {"kind": "sequence", "format": {"size": [800, 450], "fps": 2},
                  "storyline": [{"kind": "media", "media": {"tool": "text/counter", "to": 1, "duration": 1, "title": TITLE}}]}
        outer = {"kind": "sequence", "format": {"size": [1920, 1080], "fps": 30}, "storyline": [{"kind": "media", "media": nested}]}

        # When
        own = media_of(sut.filled(document(request), document(request), ""))
        inner = sut.filled(outer, outer, "")["storyline"][0]["media"]["storyline"][0]["media"]

        # Then
        self.assertEqual(own["format"]["size"], [600, 200])
        self.assertEqual(numbers_of(own), [([0, 0.5], "0"), ([0.5, 1], "1")])
        self.assertEqual(inner["format"]["size"], [800, 450])
        self.assertEqual(numbers_of(inner), [([0, 0.5], "0"), ([0.5, 1], "1")])

    def test_leaves_another_tools_request_and_metadata_as_written(self):
        # Given
        other = {"tool": "ocr/find-text", "text": "Total"}
        value = document(other)
        value["metadata"] = {"note": {"tool": "text/counter"}}

        # When
        filled = sut.filled(value, value, "")

        # Then
        self.assertEqual(filled, value)

    def test_stops_on_a_request_it_cannot_fill_naming_its_place(self):
        place = "storyline[0].connected[0].media"
        cases = [
            ({"tool": "text/counter", "duration": 1, "title": TITLE}, f'{place}: a request needs "to"'),
            ({"tool": "text/counter", "to": 1, "title": TITLE}, f'{place}: a request needs "duration"'),
            ({"tool": "text/counter", "to": 1, "duration": 1}, f'{place}: a request needs "title"'),
            ({"tool": "text/counter", "to": "9", "duration": 1, "title": TITLE}, f'{place}.to: expected a number, found "9"'),
            ({"tool": "text/counter", "to": 1, "duration": 0, "title": TITLE}, f"{place}.duration: a count lasts more than 0 seconds, found 0"),
            ({"tool": "text/counter", "to": 1, "duration": 1, "hold": -1, "title": TITLE}, f"{place}.hold: expected 0 or more seconds, found -1"),
            ({"tool": "text/counter", "to": 1, "duration": 1, "decimals": 1.5, "title": TITLE}, f"{place}.decimals: expected a whole number from 0, found 1.5"),
            ({"tool": "text/counter", "to": 1, "duration": 1, "separator": 1, "title": TITLE}, f"{place}.separator: expected a string, found 1"),
            ({"tool": "text/counter", "to": 1, "duration": 1, "ease": "spring", "title": TITLE},
             f'{place}.ease: expected an ease name or a cubic Bezier [x1, y1, x2, y2], found "spring". The names are linear, ease-in, ease-out, ease-in-out, back-out, bounce-out, step'),
            ({"tool": "text/counter", "to": 1, "duration": 1, "ease": [2, 0, 1, 1], "title": TITLE}, f"{place}.ease: a cubic Bezier's x1 and x2 lie in [0, 1], found [2, 0, 1, 1]"),
            ({"tool": "text/counter", "to": 1, "duration": 1, "title": {"text": "users", "style": "title"}}, f"{place}.title.text: no {{value}} stands in the text, so the title would not count"),
            ({"tool": "text/counter", "to": 1, "duration": 1, "title": {**TITLE, "at": [0, 1]}}, f'{place}.title.at: the tool writes a title\'s "at", so the request leaves it out'),
            ({"tool": "text/counter", "to": 1, "duration": 1, "speed": 2, "title": TITLE},
             f'{place}: unknown key "speed". Allowed: decimals, duration, ease, fps, from, hold, separator, size, title, to, tool'),
        ]
        for request, message in cases:
            with self.subTest(message=message):
                self.assertEqual(stop_of(request), message)

    def test_stops_where_neither_the_request_nor_its_sequence_gives_a_frame_or_a_rate(self):
        # Given
        request = {"tool": "text/counter", "to": 1, "duration": 1, "title": TITLE}
        fitted = document(request)
        fitted["format"] = {"size": {"fit": "content"}, "fps": 30}
        rateless = document(request)
        del rateless["format"]["fps"]

        # When, Then
        with self.assertRaises(sut.Stop) as size:
            sut.filled(fitted, fitted, "")
        with self.assertRaises(sut.Stop) as rate:
            sut.filled(rateless, rateless, "")
        self.assertIn("neither is two lengths above 0", str(size.exception))
        self.assertIn("neither is a rate above 0", str(rate.exception))

    def test_prints_the_filled_document_and_stops_with_the_tools_name(self):
        # Given
        request = {"tool": "text/counter", "to": 1, "duration": 1, "title": TITLE}
        output, errors = io.StringIO(), io.StringIO()

        # When
        with mock.patch.object(sys, "argv", ["counter", "-"]), mock.patch.object(sys, "stdin", io.StringIO(json.dumps(document(request)))), \
                contextlib.redirect_stdout(output):
            code = sut.main()
        with mock.patch.object(sys, "argv", ["counter", "edit.json"]), contextlib.redirect_stderr(errors):
            refused = sut.main()

        # Then
        self.assertEqual(code, 0)
        self.assertEqual(media_of(json.loads(output.getvalue()))["kind"], "sequence")
        self.assertEqual(refused, 1)
        self.assertEqual(errors.getvalue(), 'text/counter: <document.json> "edit.json" is not an absolute path, and paths are absolute\n')


if __name__ == "__main__":
    unittest.main()
