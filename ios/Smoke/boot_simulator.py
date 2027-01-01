"""Bounded QA simulator boot; no unrelated UI setting is a prerequisite."""
import json
import subprocess
import sys

BOOT_TIMEOUT = 360

def boot_simulator(udid, log):
    def run(args, timeout, check=True):
        print("+", " ".join(args), file=log, flush=True)
        return subprocess.run(args, stdout=log, stderr=subprocess.STDOUT,
                              timeout=timeout, check=check)
    try:
        boot = run(["xcrun", "simctl", "boot", udid], 30, check=False)
        if boot.returncode != 0:
            data = subprocess.check_output(
                ["xcrun", "simctl", "list", "devices", "booted", "-j"],
                timeout=20,
            )
            if not any(d["udid"] == udid
                       for ds in json.loads(data)["devices"].values() for d in ds):
                raise ValueError("Requested simulator not booted")
        # Finished bootstatus is readiness. The previous optional appearance
        # adjustment hung after boot completed, aborting before app install.
        run(["xcrun", "simctl", "bootstatus", udid, "-b"], BOOT_TIMEOUT)
    except (subprocess.TimeoutExpired, subprocess.CalledProcessError, ValueError) as e:
        print("Boot infrastructure failure:", type(e).__name__, file=log, flush=True)
        return 75
    return 0

if __name__ == "__main__":
    with open(sys.argv[2], "w", encoding="utf-8") as log:
        sys.exit(boot_simulator(sys.argv[1], log))
