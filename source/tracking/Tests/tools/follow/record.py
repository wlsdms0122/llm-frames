"""Records the fixtures of the check of tracking/follow: `fixtures/*.calls.json`, the frames commands the tool runs on
each document of `fixtures/`, and `fixtures/*.expected.json`, the document as the tool fills it. Run by
`source/tool-support/recording/record.sh`, with a frames executable and the directory of the media.

The video fixture is run three times, with no tracker and with each tracker as the tracker of the run, so its calls
hold every `tracking/track` command the check asks for, with and without `--tracker`.
"""

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, os.pardir, os.pardir, os.pardir, os.pardir, "tool-support", "recording"))
import recording

PROGRAM = os.path.join(HERE, os.pardir, os.pardir, os.pardir, os.pardir, os.pardir, "packs", "tracking", "tools", "follow", "follow")

tool = recording.load(PROGRAM, "frames_follow")
recorder = recording.Recorder(tool, os.path.join(HERE, "fixtures"), sys.argv[1], sys.argv[2])

video = recorder.document("video")
filled = recorder.run(video)
recorder.run(video, "--tracker", "point")
recorder.run(video, "--tracker", "planar")
recorder.save("video", filled)
for name in ("keyframed", "targets"):
    recorder.save(name, recorder.run(recorder.document(name)))
recorder.save_each("places")
