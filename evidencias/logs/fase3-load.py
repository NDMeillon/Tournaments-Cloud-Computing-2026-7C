#!/usr/bin/env python3
import json
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor

BASE = "http://127.0.0.1:18080"
DURATION_S = 180
WORKERS = 64
PATHS = ("/health", "/tournaments")


def one(i):
    path = PATHS[i % len(PATHS)]
    started = time.perf_counter()
    status = 0
    error = ""
    try:
        with urllib.request.urlopen(BASE + path, timeout=8) as response:
            response.read()
            status = response.status
    except Exception as exc:
        error = type(exc).__name__
    elapsed_ms = (time.perf_counter() - started) * 1000
    return status, elapsed_ms, error, path


def percentile(sorted_values, p):
    if not sorted_values:
        return None
    index = min(len(sorted_values) - 1, max(0, int(round((p / 100) * (len(sorted_values) - 1)))))
    return sorted_values[index]


def main():
    stop = time.time() + DURATION_S
    rows = []
    counter = 0
    with ThreadPoolExecutor(max_workers=WORKERS) as pool:
        inflight = set()
        while time.time() < stop or inflight:
            while time.time() < stop and len(inflight) < WORKERS:
                inflight.add(pool.submit(one, counter))
                counter += 1
            if not inflight:
                break
            done = {item for item in inflight if item.done()}
            if not done:
                time.sleep(0.01)
                continue
            inflight -= done
            for item in done:
                rows.append(item.result())

    latencies = sorted(row[1] for row in rows)
    codes = {}
    errors = {}
    by_path = {}
    for status, elapsed, error, path in rows:
        codes[str(status)] = codes.get(str(status), 0) + 1
        if error:
            errors[error] = errors.get(error, 0) + 1
        bucket = by_path.setdefault(path, {"count": 0, "errors": 0})
        bucket["count"] += 1
        if error or status >= 400 or status == 0:
            bucket["errors"] += 1

    elapsed_wall = DURATION_S
    report = {
        "base": BASE,
        "duration_s": DURATION_S,
        "workers": WORKERS,
        "requests": len(rows),
        "throughput_rps": round(len(rows) / elapsed_wall, 2) if elapsed_wall else 0,
        "errors": sum(errors.values()),
        "error_types": errors,
        "status_codes": codes,
        "by_path": by_path,
        "latency_ms": {
            "min": round(latencies[0], 3) if latencies else None,
            "p50": round(percentile(latencies, 50), 3) if latencies else None,
            "p95": round(percentile(latencies, 95), 3) if latencies else None,
            "p99": round(percentile(latencies, 99), 3) if latencies else None,
            "max": round(latencies[-1], 3) if latencies else None,
        },
    }
    print(json.dumps(report, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
