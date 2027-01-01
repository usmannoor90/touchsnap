"""Prints the crashed thread of a macOS crash report (.ips): python3 scripts/crash-place.py file.ips"""
import json, sys

report = json.loads(open(sys.argv[1]).read().split("\n", 1)[1])  # the first line is a header of its own
print(report.get("procName"), report.get("exception"), report.get("asi"))
images = report["usedImages"]
for thread in report["threads"]:
    if thread.get("triggered"):
        for f in thread["frames"]:
            print(" ", images[f["imageIndex"]].get("name"), f.get("symbol", hex(f["imageOffset"])))
