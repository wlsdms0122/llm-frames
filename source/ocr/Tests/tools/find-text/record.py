"""Records the fixtures of the check of ocr/find-text: `fixtures/*.calls.json`, the frames commands the tool runs on
each document of `fixtures/`, and `fixtures/*.expected.json`, the document as the tool fills it. Run by
`source/tool-support/recording/record.sh`, with a frames executable and the directory of the media.
"""

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, os.pardir, os.pardir, os.pardir, os.pardir, "tool-support", "recording"))
import recording

PROGRAM = os.path.join(HERE, os.pardir, os.pardir, os.pardir, os.pardir, os.pardir, "packs", "ocr", "tools", "find-text", "find-text")

tool = recording.load(PROGRAM, "ocr_find_text")
recorder = recording.Recorder(tool, os.path.join(HERE, "fixtures"), sys.argv[1], sys.argv[2])

recorder.save("still", recorder.run(recorder.document("still")))
for name in ("video", "nested"):
    recorder.save(name, recorder.run(recorder.document(name), "--languages", "en-US"))
recorder.save_each("places")
