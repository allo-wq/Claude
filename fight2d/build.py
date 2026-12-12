"""Pack poses.json into the 2D script -> ../fight_2d.py (one file you can run in Blender)."""
import base64, json, os, zlib
here = os.path.dirname(os.path.abspath(__file__))
data = json.load(open(os.path.join(here, "poses.json")))
blob = base64.b64encode(zlib.compress(json.dumps(data, separators=(",", ":")).encode(), 9)).decode()
lines = [blob[i:i + 100] for i in range(0, len(blob), 100)]
head = ('# 2D cartoon robot boxing fight (Grease Pencil) - open in Blender\'s Text Editor and press Run Script.\n'
        '# Deletes everything in the current scene first.\n'
        'import base64, json, zlib\n'
        'DATA = json.loads(zlib.decompress(base64.b64decode(\n    "' + '"\n    "'.join(lines) + '"\n)))\n\n')
open(os.path.join(here, "..", "fight_2d.py"), "w").write(head + open(os.path.join(here, "draw2d.py")).read())
print("fight_2d.py:", os.path.getsize(os.path.join(here, "..", "fight_2d.py")) // 1024, "KB")
