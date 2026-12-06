#!/usr/bin/env python3
import argparse
import csv
import json
import math
import os
from datetime import datetime, timezone

HTTP_METHODS = {"GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS"}


def number(value):
    try:
        parsed = float(value)
    except (TypeError, ValueError):
        return None
    if math.isnan(parsed) or math.isinf(parsed):
        return None
    return parsed


def integer(value):
    parsed = number(value)
    return int(parsed) if parsed is not None else 0


def find_file(run_dir, suffix):
    exact = os.path.join(run_dir, f"locust{suffix}")
    if os.path.exists(exact):
        return exact
    for name in sorted(os.listdir(run_dir)):
        if name.endswith(suffix):
            return os.path.join(run_dir, name)
    return None


def read_csv(path):
    if not path:
        return []
    with open(path, encoding="utf-8-sig", newline="") as handle:
        return list(csv.DictReader(handle))


def stat_from_row(row):
    return {
        "name": row.get("Name", ""),
        "request_count": integer(row.get("Request Count")),
        "failures": integer(row.get("Failure Count")),
        "rps": number(row.get("Requests/s")),
        "p50_ms": number(row.get("50%")),
        "p95_ms": number(row.get("95%")),
        "p99_ms": number(row.get("99%")),
        "avg_ms": number(row.get("Average Response Time")),
        "max_ms": number(row.get("100%")),
    }


def history_summary(path):
    rows = [row for row in read_csv(path) if row.get("Name") == "Aggregated" and not row.get("Type")]
    if not rows:
        return {}
    timestamps = [integer(row.get("Timestamp")) for row in rows]
    rps = [number(row.get("Requests/s")) or 0.0 for row in rows]
    p95 = [number(row.get("95%")) or 0.0 for row in rows]
    users = [integer(row.get("User Count")) for row in rows]
    steady_start = min(len(rows) - 1, max(0, int(len(rows) * 0.2)))
    steady_rps = rps[steady_start:]
    steady_p95 = p95[steady_start:]
    return {
        "samples": len(rows),
        "duration_s": max(timestamps) - min(timestamps) if timestamps else 0,
        "max_users": max(users) if users else 0,
        "steady_mean_rps": round(sum(steady_rps) / len(steady_rps), 3) if steady_rps else 0.0,
        "steady_peak_rps": round(max(steady_rps), 3) if steady_rps else 0.0,
        "steady_mean_p95_ms": round(sum(steady_p95) / len(steady_p95), 3) if steady_p95 else 0.0,
        "steady_peak_p95_ms": round(max(steady_p95), 3) if steady_p95 else 0.0,
    }


def summarize_run(run_dir):
    stats = read_csv(find_file(run_dir, "_stats.csv"))
    aggregated_row = next((row for row in stats if row.get("Name") == "Aggregated"), None)
    http_rows = [
        row for row in stats
        if row.get("Type") in HTTP_METHODS and row.get("Name") != "Aggregated"
    ]
    scenario_rows = [row for row in stats if row.get("Type") == "SCENARIO"]
    endpoints = [stat_from_row(row) for row in http_rows]
    endpoints.sort(key=lambda item: item["name"])

    http_requests = sum(item["request_count"] for item in endpoints)
    http_failures = sum(item["failures"] for item in endpoints)
    http_rps = sum(item["rps"] or 0.0 for item in endpoints)

    meta_path = os.path.join(run_dir, "meta.json")
    meta = {}
    if os.path.exists(meta_path):
        with open(meta_path, encoding="utf-8") as handle:
            meta = json.load(handle)

    aggregate = stat_from_row(aggregated_row) if aggregated_row else {}
    summary = {
        "label": os.path.basename(os.path.normpath(run_dir)),
        "run_dir": os.path.abspath(run_dir),
        "generated_at_utc": datetime.now(timezone.utc).isoformat(),
        "meta": meta,
        "http": {
            "request_count": http_requests,
            "failures": http_failures,
            "error_rate": round(http_failures / http_requests, 6) if http_requests else 0.0,
            "rps": round(http_rps, 3),
            "p95_max_endpoint_ms": max((item["p95_ms"] or 0.0 for item in endpoints), default=0.0),
        },
        "aggregate": aggregate,
        "scenario": [stat_from_row(row) for row in scenario_rows],
        "endpoints": endpoints,
        "history": history_summary(find_file(run_dir, "_stats_history.csv")),
    }

    output = os.path.join(run_dir, "summary.json")
    with open(output, "w", encoding="utf-8") as handle:
        json.dump(summary, handle, indent=2, ensure_ascii=False)
        handle.write("\n")

    return summary


def fmt(value, digits=2):
    if value is None:
        return "—"
    if isinstance(value, float):
        return f"{value:.{digits}f}"
    return str(value)


def print_run(summary):
    http = summary["http"]
    aggregate = summary["aggregate"]
    print(f"{summary['label']}: {http['request_count']} HTTP, "
          f"{http['failures']} errores, {fmt(http['rps'])} req/s, "
          f"p50 {fmt(aggregate.get('p50_ms'))} ms, p95 {fmt(aggregate.get('p95_ms'))} ms")
    print(f"{'endpoint':<55} {'req':>7} {'err':>5} {'rps':>8} {'p50':>7} {'p95':>7} {'p99':>7}")
    for item in summary["endpoints"]:
        print(f"{item['name']:<55} {item['request_count']:>7} {item['failures']:>5} "
              f"{fmt(item['rps']):>8} {fmt(item['p50_ms']):>7} {fmt(item['p95_ms']):>7} "
              f"{fmt(item['p99_ms']):>7}")


def collect_runs(ramp_dir):
    runs = []
    for name in sorted(os.listdir(ramp_dir)):
        path = os.path.join(ramp_dir, name)
        if not os.path.isdir(path):
            continue
        summary_path = os.path.join(path, "summary.json")
        if not os.path.exists(summary_path):
            continue
        with open(summary_path, encoding="utf-8") as handle:
            runs.append(json.load(handle))
    return runs


def summarize_ramp(ramp_dir, nominal_path, degrade, latency, min_p95_ms, error_rate):
    runs = collect_runs(ramp_dir)
    if not runs:
        raise SystemExit(f"No hay corridas con summary.json en {ramp_dir}")

    if not nominal_path:
        nominal = next((run for run in runs if "nominal" in run["label"]), None)
    else:
        target = os.path.normpath(nominal_path)
        nominal = next(
            (run for run in runs
             if os.path.normpath(run["run_dir"]) == os.path.abspath(target)
             or run["label"] == os.path.basename(target)),
            None,
        )
    if nominal is None:
        raise SystemExit("No encontre la corrida nominal")

    nominal_users = int(nominal["meta"].get("users", 1))
    nominal_rps_per_user = (nominal["http"]["rps"] / nominal_users) if nominal_users else 0.0
    nominal_p95 = nominal["aggregate"].get("p95_ms") or 0.0

    steps = []
    u60 = None
    for run in runs:
        users = int(run["meta"].get("users", 0))
        if users <= 0:
            continue
        rps = run["http"]["rps"]
        p95 = run["aggregate"].get("p95_ms") or 0.0
        ratio = (rps / users) / nominal_rps_per_user if nominal_rps_per_user else 0.0
        latency_ratio = p95 / nominal_p95 if nominal_p95 else 0.0
        errors = run["http"]["error_rate"]
        degraded = (
            ratio <= degrade
            or (latency_ratio >= latency and p95 >= min_p95_ms)
            or errors > error_rate
        )
        step = {
            "label": run["label"],
            "users": users,
            "http_requests": run["http"]["request_count"],
            "http_failures": run["http"]["failures"],
            "error_rate": errors,
            "rps": rps,
            "rps_per_user": round(rps / users, 4),
            "throughput_ratio": round(ratio, 4),
            "p50_ms": run["aggregate"].get("p50_ms"),
            "p95_ms": p95,
            "p99_ms": run["aggregate"].get("p99_ms"),
            "latency_ratio": round(latency_ratio, 4),
            "degraded": degraded,
            "reasons": [],
        }
        if ratio <= degrade:
            step["reasons"].append("throughput")
        if latency_ratio >= latency and p95 >= min_p95_ms:
            step["reasons"].append("latency")
        if errors > error_rate:
            step["reasons"].append("errors")
        steps.append(step)

    steps.sort(key=lambda item: item["users"])
    for step in steps:
        if step["users"] > nominal_users and step["degraded"]:
            u60 = step["users"]
            break

    result = {
        "generated_at_utc": datetime.now(timezone.utc).isoformat(),
        "ramp_dir": os.path.abspath(ramp_dir),
        "criterion": {
            "throughput_ratio_max": degrade,
            "latency_ratio_min": latency,
            "latency_min_p95_ms": min_p95_ms,
            "error_rate_max": error_rate,
        },
        "nominal": {
            "label": nominal["label"],
            "users": nominal_users,
            "rps": nominal["http"]["rps"],
            "rps_per_user": round(nominal_rps_per_user, 4),
            "p50_ms": nominal["aggregate"].get("p50_ms"),
            "p95_ms": nominal_p95,
        },
        "steps": steps,
        "u60": u60,
        "ubase80": math.floor(0.8 * u60) if u60 else None,
    }

    json_path = os.path.join(ramp_dir, "resumen-u60.json")
    with open(json_path, "w", encoding="utf-8") as handle:
        json.dump(result, handle, indent=2, ensure_ascii=False)
        handle.write("\n")

    md_path = os.path.join(ramp_dir, "resumen-u60.md")
    with open(md_path, "w", encoding="utf-8") as handle:
        handle.write("# Resumen de rampa U60\n\n")
        handle.write(f"Nominal: {nominal_users} usuarios, {fmt(nominal['http']['rps'])} req/s, "
                     f"{fmt(nominal_rps_per_user, 4)} req/s por usuario, p95 {fmt(nominal_p95)} ms.\n\n")
        handle.write("| Usuarios | req | errores | req/s | req/s/usuario | ratio | p50 ms | p95 ms | ratio p95 | degradado |\n")
        handle.write("|---:|---:|---:|---:|---:|---:|---:|---:|---:|:---:|\n")
        for step in steps:
            handle.write(
                f"| {step['users']} | {step['http_requests']} | {step['http_failures']} | "
                f"{fmt(step['rps'])} | {fmt(step['rps_per_user'], 4)} | {fmt(step['throughput_ratio'], 3)} | "
                f"{fmt(step['p50_ms'])} | {fmt(step['p95_ms'])} | {fmt(step['latency_ratio'], 3)} | "
                f"{'sí' if step['degraded'] else 'no'} |\n"
            )
        handle.write("\n")
        if u60:
            handle.write(f"**U60 = {u60} usuarios. Ubase 80% = {result['ubase80']} usuarios.**\n")
        else:
            handle.write("**U60 no alcanzado en el rango probado; extender la rampa.**\n")

    print_run(nominal)
    print()
    print(f"{'usuarios':>9} {'req/s':>9} {'req/u':>9} {'ratio':>7} {'p95':>8} {'p95x':>7} {'degradado':>10}")
    for step in steps:
        print(f"{step['users']:>9} {fmt(step['rps']):>9} {fmt(step['rps_per_user'], 3):>9} "
              f"{fmt(step['throughput_ratio'], 3):>7} {fmt(step['p95_ms']):>8} "
              f"{fmt(step['latency_ratio'], 3):>7} {('si' if step['degraded'] else 'no'):>10}")
    if u60:
        print(f"\nU60={u60} usuarios; Ubase80={result['ubase80']} usuarios")
    else:
        print("\nU60 no alcanzado en el rango probado")
    return result


def main():
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="command", required=True)

    run_parser = sub.add_parser("run")
    run_parser.add_argument("run_dir")

    ramp_parser = sub.add_parser("ramp")
    ramp_parser.add_argument("ramp_dir")
    ramp_parser.add_argument("--nominal", default=None)
    ramp_parser.add_argument("--degrade", type=float, default=0.60)
    ramp_parser.add_argument("--latency", type=float, default=1.40)
    ramp_parser.add_argument("--min-p95-ms", type=float, default=50.0)
    ramp_parser.add_argument("--error-rate", type=float, default=0.01)

    args = parser.parse_args()
    if args.command == "run":
        summary = summarize_run(args.run_dir)
        print_run(summary)
    else:
        summarize_ramp(args.ramp_dir, args.nominal, args.degrade, args.latency,
                       args.min_p95_ms, args.error_rate)


if __name__ == "__main__":
    main()
