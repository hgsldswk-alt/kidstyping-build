"""xcresult attachments are authoritative; simulator test runner cannot always write host SHOTS_DIR.
KeyPals: ja/en store shots 01-07 from KidsTypingUITests plus the purchase review shot."""
import json
import pathlib
import re
import shutil
import subprocess
import sys

LANGUAGES = ("ja", "en")
STORE_SHOTS = ("01-language", "02-partner", "03-map", "04-stage", "05-practice", "06-clear", "07-partner")
EXPECTED = {f"store-{lang}-{shot}" for lang in LANGUAGES for shot in STORE_SHOTS}
EXPECTED.add("paid-01-paywall")

result, output = sys.argv[1:3]
folder = pathlib.Path(output)
folder.mkdir(parents=True, exist_ok=True)
subprocess.run(["xcrun", "xcresulttool", "export", "attachments", "--path", result,
                "--output-path", str(folder)], check=True)

manifest_path = folder / "manifest.json"
exported = set()
if manifest_path.is_file():
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    shot_name = re.compile(r"^(store-(?:ja|en)-\d{2}-[a-z-]+|paid-\d{2}-[a-z-]+)(?=[_.]|$)")
    for test in manifest:
        for attachment in test["attachments"]:
            match = shot_name.match(attachment.get("suggestedHumanReadableName", ""))
            source = folder / attachment["exportedFileName"]
            if match and match[1] in EXPECTED and source.suffix.lower() == ".png":
                target = folder / (match[1] + ".png")
                if source.resolve() != target.resolve():
                    shutil.copy2(source, target)
                exported.add(match[1])

missing = EXPECTED - exported
if missing:
    sys.exit("missing screenshots: " + ", ".join(sorted(missing)))
print(f"exported {len(exported)} screenshots to {folder}")
