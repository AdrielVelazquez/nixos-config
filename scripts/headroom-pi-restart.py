#!/usr/bin/env python3
"""Stop the shared Headroom proxy used by Pi so the next Pi session starts a fresh one.

The proxy keeps running while any Pi session holds a lease on it. Stopping it
ends inference for those sessions, so by default the script refuses while
sessions are alive. Use --force to stop anyway.
"""

import argparse
import os
import signal
import sys
import time
from pathlib import Path


def identity(pid):
    try:
        fields = Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()
        return fields[19] if fields[0] != "Z" else None
    except (OSError, IndexError):
        return None


def alive(pid, started):
    return (
        isinstance(pid, int)
        and pid > 0
        and started is not None
        and identity(pid) == started
    )


def read_json(path, default):
    try:
        import json

        return json.loads(path.read_text())
    except (OSError, ValueError):
        return default


def live_leases(root):
    leases = []
    for path in (root / "leases").glob("*.json"):
        lease = read_json(path, {})
        if lease.get("kind") == "process" and alive(
            lease.get("pid"), lease.get("started")
        ):
            leases.append(lease["pid"])
    return leases


def stop(pid, started, label, dry_run):
    if not alive(pid, started):
        return False
    print(f"{'would stop' if dry_run else 'stopping'} {label} pid {pid}")
    if dry_run:
        return True
    try:
        os.killpg(pid, signal.SIGTERM)
    except ProcessLookupError:
        return False
    deadline = time.monotonic() + 5
    while alive(pid, started) and time.monotonic() < deadline:
        time.sleep(0.05)
    if alive(pid, started):
        print(f"{label} pid {pid} ignored SIGTERM; sending SIGKILL")
        try:
            os.killpg(pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--force",
        action="store_true",
        help="stop even if Pi sessions are using the proxy",
    )
    parser.add_argument(
        "--dry-run", action="store_true", help="show what would be stopped"
    )
    options = parser.parse_args()

    runtime = Path(
        os.environ.get("XDG_RUNTIME_DIR") or os.environ.get("TMPDIR") or "/tmp"
    )
    root = runtime / f"headroom-pi-{os.getuid()}" / "shared-proxy"
    state = read_json(root / "state.json", {})
    if not state:
        print(
            "No shared Headroom proxy state; nothing to stop. The next Pi session starts one."
        )
        return 0

    leases = live_leases(root)
    if leases and not options.force:
        print(
            f"Refusing: {len(leases)} Pi session(s) hold the proxy (pids {', '.join(map(str, leases))}). "
            "Close them, or rerun with --force (their inference stops)."
        )
        return 1

    if leases:
        print(f"Forcing: {len(leases)} Pi session(s) will lose the proxy.")
    stopped = stop(
        state.get("managerPid"), state.get("managerStarted"), "manager", options.dry_run
    )
    stopped = (
        stop(state.get("proxyPid"), state.get("proxyStarted"), "proxy", options.dry_run)
        or stopped
    )
    if not stopped:
        print(
            "Nothing alive to stop; the proxy state is stale. The next Pi session starts a fresh proxy."
        )
    elif options.dry_run:
        print("Dry run: nothing changed.")
    else:
        print(
            "Stopped. The next Pi session starts a fresh proxy with the current configuration."
        )
    return 0


if __name__ == "__main__":
    sys.exit(main())
