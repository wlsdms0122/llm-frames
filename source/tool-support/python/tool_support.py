"""The code the Python tools of the packs in the frames repository share: what a tool that fills requests by asking
frames does, from reading its arguments and the document to writing its report. Each pack's build copies this file
into the tool's directory, beside the program that imports it, so the pack holds it when it is installed. It is not
an interface of frames, which knows no tool's code: a tool reads frames' machine output and writes JSON.
"""

import json
import os
import shlex
import subprocess
import sys

GLOBAL_OPTIONS = ("--theme", "--decoder", "--renderer", "--mixer", "--encoder", "--shaper", "--memory")
AREA_KEYS = ("area", "crop")
PLACEHOLDER = [0, 0, 1, 1]


class Stop(Exception):
    """A reason the document cannot be written, which the tool prints as `<pack>/<name>: <reason>`."""


# MARK: - The tool

class Tool:
    """A tool that fills requests: its name, `<pack>/<name>`, which its requests give as their `tool`, and the path
    of its program, which lies in the directory `tools/<name>/` of its pack, beside the pack's `pack.json`."""

    def __init__(self, name, program):
        self.name = name
        self.program = program

    def version(self):
        """The tool's version, its pack's `version`."""
        path = os.path.join(os.path.dirname(os.path.realpath(self.program)), os.pardir, os.pardir, "pack.json")
        with open(path, encoding="utf-8") as file:
            return json.load(file)["version"]

    def is_own(self, value):
        """Whether a value is a request this tool fills."""
        return is_request(value) and value["tool"] == self.name

    def own_requests_anywhere(self, value, path):
        """The path of every request of this tool in a value, at any depth, nested documents included."""
        if self.is_own(value):
            return [path]
        entries = value.items() if isinstance(value, dict) else enumerate(value) if isinstance(value, list) else []
        found = []
        for key, inner in entries:
            found += self.own_requests_anywhere(inner, f"{path}[{key}]" if isinstance(value, list) else f"{path}.{key}")
        return found

    def check_template_arguments(self, clip, request, value):
        """Stops on a request of this tool among the arguments of a clip's template instance, a sequence argument's
        clips included, since where an argument lies is its template's, which `timeline` names by the template's
        places. The message names the request as `request` says and tells to write `value` in its place."""
        media = clip.value.get("media")
        if not (isinstance(media, dict) and media.get("kind") == "template"):
            return
        found = self.own_requests_anywhere(media.get("args"), "media.args")
        if found:
            raise Stop(f"{clip.place}: {found[0]}: {request} stands among the arguments of a template instance, whose clips are its template's, so it is not filled: write {value}")

    def probe_document(self, document):
        """The document with a value in the place of every request, since frames takes none, so frames resolves it and
        reports its clips as it reports the document once its requests are filled: no `motion` where a motion request
        stands, and a placeholder rectangle where an area stands, since a clip's times, its spaces and the frames its
        motion is asked over do not depend on them. A request standing anywhere else has no value that keeps those
        facts, and stops."""
        copy = json.loads(json.dumps(document))
        for clip in every_clip(copy):
            for holder, key, path in requests_in(clip.value, "", []):
                if key == "motion" and holder is clip.value:
                    del holder[key]
                elif key in AREA_KEYS:
                    holder[key] = PLACEHOLDER
                else:
                    tool = holder[key]["tool"]
                    raise Stop(f"{clip.place}: {path}: a request for {quoted(tool)} stands where {self.name} has no value to time the document with, so it is filled first")
        return copy

    def sequence_times(self, frames, document, clips, directory):
        """The `Times` of each sequence the clips lie in, by the place of the compound clip that nests it, None for
        the document's own sequence, each asking frames about the probe document, which is written in `directory`."""
        probe_path = os.path.join(directory, "document.json")
        with open(probe_path, "w", encoding="utf-8") as file:
            json.dump(self.probe_document(document), file)
        scopes = {}
        for clip in clips:
            scopes.setdefault(clip.nested, []).append(clip)
        return {nested: Times(frames, probe_path, inner, nested) for nested, inner in scopes.items()}

    def write_report(self, path, filled):
        """Writes the report of a run, the tool's name with its version and each request filled."""
        try:
            with open(path, "w", encoding="utf-8") as file:
                json.dump({self.name: self.version(), "requests": filled}, file, ensure_ascii=False, indent=2)
                file.write("\n")
        except OSError as error:
            raise Stop(f"--report {quoted(path)}: cannot write it: {error.strerror}")


# MARK: - Frames

class Frames:
    """Runs frames commands with the global options frames gave the tool, and reads their machine output."""

    def __init__(self, executable, options):
        self.executable = executable
        self.options = options

    def report(self, arguments):
        """What a frames command prints, run with the global options."""
        command = [self.executable] + self.options + arguments
        completed = subprocess.run(command, capture_output=True, text=True)
        if completed.returncode != 0:
            message = completed.stderr.strip() or f"exit {completed.returncode}"
            raise Stop(f"{shlex.join(command)} failed: {message}")
        return json.loads(completed.stdout)


# MARK: - Requests

def is_request(value):
    """Whether a value is a request, an object with the key `tool`, for any tool."""
    return isinstance(value, dict) and "tool" in value


def requests_in(value, path, sink):
    """Every request among a clip's values, with the container that holds it, its key there and its path, past its
    connected clips, its `metadata`, which frames does not read, and a nested document, which is checked on its own."""
    entries = value.items() if isinstance(value, dict) else enumerate(value) if isinstance(value, list) else []
    for key, inner in entries:
        if isinstance(value, dict) and key in ("connected", "metadata"):
            continue
        name = f"{path}[{key}]" if isinstance(value, list) else f"{path}.{key}" if path else key
        if is_request(inner):
            sink.append((value, key, name))
        elif not (isinstance(inner, dict) and inner.get("kind") == "sequence"):
            requests_in(inner, name, sink)
    return sink


# MARK: - Walking the document

class Clip:
    """A clip of the document at its place, as reports name it, and the place of the compound clip whose nested
    sequence holds it, None for a clip of the document's own sequence."""

    def __init__(self, value, place, nested=None):
        self.value = value
        self.place = place
        self.nested = nested

    def keyframes_writing(self, key):
        """The keyframes that write the key."""
        keyframes = self.value.get("keyframes")
        if not isinstance(keyframes, list):
            return []
        return [keyframe for keyframe in keyframes if isinstance(keyframe, dict) and key in keyframe]

    def written(self, key):
        """Whether the clip writes the key, on the clip or in a keyframe."""
        return key in self.value or bool(self.keyframes_writing(key))


def place_name(base, value):
    identifier = value.get("id") if isinstance(value, dict) else None
    return f"{base}#{identifier}" if isinstance(identifier, str) else base


def clips_of(document, nested=None):
    """The clips of a sequence, with places continued from the compound clip's place where it is nested."""
    base = f"{nested}.media." if nested else ""
    clips = []
    for index, value in enumerate(document.get("storyline") or []):
        if not isinstance(value, dict):
            continue
        place = place_name(f"{base}storyline[{index}]", value)
        clips.append(Clip(value, place, nested))
        for inner, connected in enumerate(value.get("connected") or []):
            if isinstance(connected, dict):
                clips.append(Clip(connected, place_name(f"{place}.connected[{inner}]", connected), nested))
    for index, value in enumerate(document.get("clips") or []):
        if isinstance(value, dict):
            clips.append(Clip(value, place_name(f"{base}clips[{index}]", value), nested))
    return clips


def every_clip(document, nested=None):
    """The clips of a sequence and of every compound clip in it written as a sequence object, at any depth. A nested
    document named by its path is another file, and a template instance's clips are its template's."""
    clips = clips_of(document, nested)
    for clip in list(clips):
        media = clip.value.get("media")
        if isinstance(media, dict) and media.get("kind") == "sequence":
            clips += every_clip(media, clip.place)
    return clips


# MARK: - Times

class Times:
    """Reads the entries of one sequence's clips from `timeline`, and from `timeline --at` the frame each clip's time
    map shows at an instant and where its box and masks lie: the document's own sequence, or with `nested` the
    sequence of the compound clip at that place, from `timeline --nested` on its own clock."""

    def __init__(self, frames, probe_path, clips, nested):
        self.frames = frames
        self.probe_path = probe_path
        self.clips = {clip.place: clip for clip in clips}
        self.scope = ["--nested", nested] if nested else []
        self.entries = None
        self.shown_at = {}

    def entry(self, place):
        """A clip's `timeline` entry: its kind, media, rate, instant, clock, spaces and where its motion lies."""
        if self.entries is None:
            self.entries = entries_by_place(self.frames.report(["timeline", self.probe_path, *self.scope, "--json"]))
        return self.entries[place]

    def written(self, place):
        """The clip of the document at a place a report names."""
        return self.clips[place]

    def shown(self, place, time):
        """A clip's `timeline --at` entry at a sequence time, whose `mediaTime` is the frame its time map shows."""
        return self.shown_all(time)[place]

    def named(self, identifier, time):
        """The `timeline --at` entry at a sequence time of the clip of the sequence with an id, None where none has it."""
        return next((entry for entry in self.shown_all(time).values() if entry["id"] == identifier), None)

    def shown_all(self, time):
        if time not in self.shown_at:
            report = self.frames.report(["timeline", self.probe_path, *self.scope, "--at", number_text(time), "--json"])
            self.shown_at[time] = entries_by_place(report)
        return self.shown_at[time]


def entries_by_place(report):
    return {entry["place"]: entry for entry in report["storyline"] + report["clips"]}


# MARK: - Values

def is_number(value):
    """Whether a value is a number JSON writes: not a bool, NaN or an infinity, which Python's JSON reader reads."""
    return isinstance(value, (int, float)) and not isinstance(value, bool) and value == value and abs(value) != float("inf")


def number_text(value):
    """A number as frames' machine output writes it, to the microsecond."""
    value = rounded(value)
    return str(int(value)) if float(value).is_integer() else repr(value)


def rounded(value):
    value = round(float(value), 6)
    return int(value) if value.is_integer() else value


def quoted(value):
    """A value as a message names it: its JSON text, with every character outside ASCII written as it is."""
    return json.dumps(value, ensure_ascii=False)


# MARK: - Arguments and the document

def parse(arguments, usage, names):
    """The global options of frames, the value of each of the tool's own options `names` by its name, the document's
    path and the report's path, an option's value and the report's path None where they are not given. `--help` and
    `-h` print `usage` and exit."""
    options = []
    values = dict.fromkeys(names)
    document = None
    report = None
    index = 0
    while index < len(arguments):
        argument = arguments[index]
        if argument in ("--help", "-h"):
            print(usage)
            sys.exit(0)
        if argument in GLOBAL_OPTIONS or argument in names or argument == "--report":
            if index + 1 >= len(arguments):
                raise Stop(f"{argument} needs a value")
            if argument == "--report":
                report = arguments[index + 1]
            elif argument in names:
                values[argument] = arguments[index + 1]
            else:
                options += [argument, arguments[index + 1]]
            index += 2
            continue
        if argument.startswith("--"):
            raise Stop(f"unknown option {argument}")
        if document is not None:
            raise Stop(f"one document is taken, and {argument} is a second")
        document = argument
        index += 1
    if document is None:
        raise Stop("a document is needed, as an absolute path or -")
    if document != "-" and not document.startswith("/"):
        raise Stop(f"<document.json> {quoted(document)} is not an absolute path, and paths are absolute")
    if report is not None and not report.startswith("/"):
        raise Stop(f"--report {quoted(report)} is not an absolute path, and paths are absolute")
    if report is not None and not report.lower().endswith(".json"):
        raise Stop(f"--report {quoted(report)}: a report is written to a .json file")
    if report is not None and os.path.abspath(report) == os.path.abspath(document):
        raise Stop(f"--report {quoted(report)}: the report would be written over the document")
    return options, values, document, report


def load(document):
    """The sequence document at a path, or on standard input for `-`."""
    try:
        if document == "-":
            text = sys.stdin.read()
        else:
            with open(document, encoding="utf-8") as file:
                text = file.read()
    except OSError as error:
        raise Stop(f"cannot read {document}: {error.strerror}")
    if document == "-" and not text.strip():
        raise Stop("standard input is empty, so there is no document to read")
    try:
        value = json.loads(text)
    except json.JSONDecodeError as error:
        raise Stop(f"{document} is not JSON: {error}")
    if not isinstance(value, dict) or value.get("kind") != "sequence":
        raise Stop(f"{document} is not a sequence document")
    return value
