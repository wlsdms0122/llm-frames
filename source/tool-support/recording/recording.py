"""The frames a tool's tests run on. A tool's check runs without frames: each frames command the tool runs is answered
from a list of calls, `{"arguments", "output"}`, recorded from the real frames on the media of `media/`. `replay` gives
the frames that answers from such a list and `record` the one that writes it, so the two agree on how a call is named:
the document the tool asks about is written as `<document>` and the directory of the media as `/media`, which is also
how the fixture documents name their media, so a recording does not depend on where it was made.
"""

import importlib.machinery
import importlib.util
import json
import os
import sys
import tempfile

DOCUMENT = "<document>"
MEDIA = "/media"

# A tool's program is a file of its pack, which is installed by copying its directory, so no bytecode is written beside
# it. It imports tool_support, which the pack's build copies beside it, so it is read from its source and the check
# runs on a tree that was not built.
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), os.pardir, "python"))


def load(program, name):
    """The module of a tool's program, a file with no suffix, under a name."""
    loader = importlib.machinery.SourceFileLoader(name, program)
    module = importlib.util.module_from_spec(importlib.util.spec_from_loader(name, loader))
    loader.exec_module(module)
    return module


import tool_support


def replay(base):
    """A tool's frames that answers each command with what the real one printed for its arguments, whatever global
    options it is run with. `calls` is the recording it answers from, `log` holds the arguments of each command it was
    asked, and `lines` each command line after the executable, its global options first."""

    class Replay(base):
        calls = []
        log = []
        lines = []

        def report(self, arguments):
            arguments = [DOCUMENT if is_document(argument) else argument for argument in arguments]
            Replay.log.append(arguments)
            Replay.lines.append(self.options + arguments)
            for call in Replay.calls:
                if call["arguments"] == arguments:
                    return call["output"]
            raise AssertionError(f"no recorded output for frames {' '.join(arguments)}")

    return Replay


def record(base, media):
    """A tool's frames that runs each command on the real frames, with `/media` read as the directory `media`, and
    keeps in `calls` what each printed, a command once."""

    class Record(base):
        calls = []

        def report(self, arguments):
            with tempfile.TemporaryDirectory(prefix="record-") as directory:
                try:
                    output = super().report([located(argument, media, directory) for argument in arguments])
                except tool_support.Stop as stop:
                    # A command the real frames refuses is no stop of the tool on its document: a recording holds
                    # only what frames printed, so it ends here.
                    raise RuntimeError(str(stop))
            call = {
                "arguments": [DOCUMENT if is_document(argument) else argument for argument in arguments],
                "output": json.loads(json.dumps(output).replace(json.dumps(media)[1:-1], MEDIA))
            }
            if call not in Record.calls:
                Record.calls.append(call)
            return call["output"]

    return Record


def is_document(argument):
    return argument.endswith("/document.json")


def located(argument, media, directory):
    """An argument as the real frames takes it: a path under `/media` under the directory of the media, and the
    document the tool asks about as a copy in `directory` whose media are named there."""
    if is_document(argument):
        with open(argument, encoding="utf-8") as file:
            text = file.read()
        path = os.path.join(directory, "document.json")
        with open(path, "w", encoding="utf-8") as file:
            file.write(text.replace(json.dumps(MEDIA + "/")[1:-1], json.dumps(media + "/")[1:-1]))
        return path
    if argument == MEDIA or argument.startswith(MEDIA + "/"):
        return media + argument[len(MEDIA):]
    return argument


def write(path, value):
    """Writes a fixture as its file holds it."""
    with open(path, "w", encoding="utf-8") as file:
        json.dump(value, file, ensure_ascii=False, indent=1)
        file.write("\n")


class Recorder:
    """Records the fixtures of a tool's check in `fixtures`: runs the tool, a module whose `run(arguments, executable)`
    fills a document, on the real frames `executable` with the media in the directory `media`."""

    def __init__(self, tool, fixtures, executable, media):
        self.tool = tool
        self.fixtures = fixtures
        self.executable = executable
        self.frames = record(tool.Frames, os.path.realpath(media))

    def document(self, name):
        with open(os.path.join(self.fixtures, f"{name}.json"), encoding="utf-8") as file:
            return json.load(file)

    def run(self, document, *options):
        """The document filled by a run of the tool with the options, whose frames commands are kept."""
        original = self.tool.Frames
        self.tool.Frames = self.frames
        try:
            with tempfile.TemporaryDirectory(prefix="record-") as directory:
                path = os.path.join(directory, "document.json")
                with open(path, "w", encoding="utf-8") as file:
                    json.dump(document, file)
                return self.tool.run([path, *options], self.executable)[0]
        finally:
            self.tool.Frames = original

    def taken(self):
        """The calls kept since they were last taken."""
        calls, self.frames.calls = self.frames.calls, []
        return calls

    def save(self, name, expected=None):
        """Writes the calls kept as `<name>.calls.json`, and a filled document as `<name>.expected.json`."""
        write(os.path.join(self.fixtures, f"{name}.calls.json"), self.taken())
        if expected is not None:
            write(os.path.join(self.fixtures, f"{name}.expected.json"), expected)

    def save_each(self, name):
        """Writes as `<name>.calls.json` the calls of a run on each document of `<name>.json`, by the document's name,
        a run the tool stops among them."""
        calls = {}
        for key, document in self.document(name).items():
            try:
                self.run(document)
            except self.tool.Stop:
                pass
            calls[key] = self.taken()
        write(os.path.join(self.fixtures, f"{name}.calls.json"), calls)
