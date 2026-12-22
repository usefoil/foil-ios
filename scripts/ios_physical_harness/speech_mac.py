"""Correlate phone receipts to local Whisper traffic without logging names, addresses or content."""
import datetime
import json
import re

from .speech import run, require


def connections(lines, port):
    for line in lines:
        if not line.startswith("{"):
            continue
        obj = json.loads(line)
        msg = obj.get("eventMessage", "")
        sizes = re.search(r"bytes in/out: (\d+)/(\d+)", msg)
        if not sizes:
            continue
        stamp = datetime.datetime.strptime(obj["timestamp"], "%Y-%m-%d %H:%M:%S.%f%z").timestamp()
        incoming, outgoing = map(int, sizes.groups())
        if "tls, server" in msg and "802.11" in msg and incoming > 1000:
            yield stamp, "wifi"
        if "interface: lo0" in msg and f":{port} " in msg and outgoing > 1000:
            yield stamp, "whisper"


def correlate(rows):
    times = [r["listeningAt"] for r in rows if r.get("phoneInsertionTime")]
    times.extend(r["interruptedAt"] for r in rows if "interruptedAt" in r)
    if not times:
        return
    server = run("lsof", "-nP", "-a", "-c", "whisper-server", "-iTCP", "-sTCP:LISTEN")
    ports = re.findall(r"127\.0\.0\.1:(\d+)", server)
    require(len(ports) == 1, "whisper_listener_ambiguous")
    start = datetime.datetime.fromtimestamp(min(times)-4).strftime("%Y-%m-%d %H:%M:%S")
    predicate = ('process == "Foil" AND subsystem == "com.apple.network" AND '
                 'category == "connection" AND eventMessage CONTAINS "bytes in/out:"')
    lines = run("/usr/bin/log", "show", "--start", start, "--style", "ndjson",
                "--info", "--predicate", predicate, timeout=45).splitlines()
    events = list(connections(lines, ports[0]))
    previous_end = None
    for row in rows:
        if "interruptedAt" in row:
            matches = [kind for stamp, kind in events if row["interruptedAt"] <= stamp <= row["checkedAt"]]
            row["macTransfers"] = matches.count("wifi")
            row["whisperTransfers"] = matches.count("whisper")
            row["passed"] &= not matches
            continue
        if "phoneInsertionTime" not in row:
            continue
        # Both endpoints and the network logs use the Mac clock. iOS can
        # schedule the field edit seconds after Whisper has finished.
        first, last = row["listeningAt"], row["readyAt"]
        require(first < last and (previous_end is None or first > previous_end), "overlapping_trials")
        previous_end = last
        when = row["phoneInsertionTime"]
        row["receiptInWindow"] = first - .5 <= when <= last + .5
        row["passed"] &= row["receiptInWindow"]
        matches = [kind for stamp, kind in events if first <= stamp <= last]
        row["macTransfers"] = matches.count("wifi")
        row["whisperTransfers"] = matches.count("whisper")
        row["passed"] &= row["macTransfers"] == row["whisperTransfers"] == 1
