"""Live regression test: python3 tests/rex_scrollback_focus.py

Creates and removes a disposable Rex session; never changes the clipboard.
Run after applying the Rex config and reloading it.
"""
import json
import subprocess
import time


def rex(*args, json_output=True):
    result = subprocess.run(["rex", *args], check=True, capture_output=True,
                            text=True, timeout=20)
    return json.loads(result.stdout) if json_output else result.stdout


def eventually(check, message):
    for _ in range(50):
        if check():
            return
        time.sleep(0.1)
    raise AssertionError(message)


def check_focus():
    session = None
    try:
        created = rex("new", "Scrollback focus regression test", "--shell=none", "--json",
                      "--", "/bin/sh", "-c", "printf 'SCROLLBACK_FOCUS_MARKER\\n'; exec /bin/sh")
        session = created["session_id"]
        first = created["initial_windows"][0]["block_ids"][0]
        second = rex("split", "-s", session, "-b", first, "--split=right",
                     "--shell=none", "--json", "--", "/bin/sh", "-c",
                     "printf 'SCROLLBACK_FOCUS_MARKER\\n'; exec /bin/sh")["block_ids"][0]
        # Test both sides; a single-pane test cannot detect Rex's fallback focus.
        for source in (second, first):
            rex("focus", "-s", session, source, json_output=False)
            viewer = rex("do", "view_scrollback", "-s", session, "-b", source,
                         "--json")["block_ids"][0]
            eventually(lambda: "q close" in rex("capture", "-s", session, "-b", viewer,
                                                 "--trim", json_output=False),
                       "Scrollback viewer did not start")
            rex("send-key", "-s", session, "-b", viewer, "q", json_output=False)
            eventually(lambda: viewer not in str(rex("block", "ls", "-s", session, "--json")),
                       "Scrollback viewer did not close")
            view = rex("session", "inspect", session, "--json")
            window = next(w for w in view["windows"] if w["window_id"] == view["active_window_id"])
            actual = window["focused_block_id"]
            assert actual == source, f"Expected focus on source {source}, got {actual}"
            print(f"PASS: closing scrollback restores focus to {source}")
    finally:
        if session:
            rex("kill", session, json_output=False)
            print("Removed disposable test session")


if __name__ == "__main__":
    check_focus()
