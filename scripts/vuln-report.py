#!/usr/bin/env python3
"""Scan each image and its upstream with grype and write docs/VULN-COMPARISON.md.

Usage: scripts/vuln-report.py [--arch arm64] [--rescan] [image ...]

For every images/<name>/versions.env with UPSTREAM_IMAGE, it scans docker:local/<name>:<UPSTREAM_VERSION>
(ours) and registry:<UPSTREAM_IMAGE> for the same platform. Raw grype JSON is cached in dist/scans/,
and --rescan ignores the cache.

Counts are grype matches (one per vulnerability per package), as in `make scan`. Diffs are by
vulnerability, keyed on the CVE ID where grype knows one, so GHSA/GO/distro IDs for the same CVE
line up across Debian/UBI and Wolfi.
"""
import argparse
import datetime
import json
import os
import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SEVERITIES = ["Critical", "High", "Medium", "Low", "Negligible", "Unknown"]
SEV_RANK = {s: i for i, s in enumerate(SEVERITIES)}


def read_env(path):
    env = {}
    for line in path.read_text().splitlines():
        line = line.strip()
        if line and not line.startswith("#") and "=" in line:
            k, v = line.split("=", 1)
            env[k] = v
    return env


def grype(source, platform, cache, rescan):
    if cache.exists() and not rescan:
        return json.loads(cache.read_text())
    cmd = ["grype", "-q", "-o", "json", source]
    if platform:
        cmd[1:1] = ["--platform", platform]
    out = subprocess.run(cmd, check=True, capture_output=True, text=True).stdout
    cache.write_text(out)
    return json.loads(out)


def key(match):
    v = match["vulnerability"]
    if v["id"].startswith("CVE-"):
        return v["id"]
    for rel in match.get("relatedVulnerabilities", []):
        if rel["id"].startswith("CVE-"):
            return rel["id"]
    return v["id"]


def summarise(doc):
    counts = {s: 0 for s in SEVERITIES}
    vulns = {}  # key -> {severity, packages, fix}
    fixable = 0
    for m in doc["matches"]:
        v, a = m["vulnerability"], m["artifact"]
        sev = v.get("severity", "Unknown") or "Unknown"
        counts[sev] = counts.get(sev, 0) + 1
        if v.get("fix", {}).get("state") == "fixed":
            fixable += 1
        k = key(m)
        e = vulns.setdefault(k, {"severity": sev, "ids": set(), "packages": set(), "fix": set()})
        if SEV_RANK.get(sev, 9) < SEV_RANK.get(e["severity"], 9):
            e["severity"] = sev
        e["ids"].add(v["id"])
        e["packages"].add(f'{a["name"]} {a["version"]} ({a["type"]})')
        e["fix"].update(v.get("fix", {}).get("versions", []))
    return {"counts": counts, "total": sum(counts.values()), "fixable": fixable, "vulns": vulns}


def bases(env, registry, org, arch):
    """(role, full ref) for each base image: Chainguard BASE_* pins, plus a local broker base if used."""
    out = []
    for k, v in env.items():
        if k.startswith("BASE_"):
            repo_tag, digest = v.split("@", 1)
            out.append((k[5:].lower(), f"{registry}/{org}/{repo_tag}@{digest}"))
    if "BROKER_IMAGE" in env:
        digest = env.get(f"BROKER_DIGEST_{arch}", "")
        out.append(("runtime (our image)", env["BROKER_IMAGE"] + (f"@{digest}" if digest else "")))
    return out


def target(doc):
    return doc.get("source", {}).get("target", {})


def sev_counts(vulns, keys):
    c = {s: 0 for s in SEVERITIES}
    for k in keys:
        c[vulns[k]["severity"]] += 1
    return c


def fmt_counts(c):
    return " / ".join(str(c[s]) for s in SEVERITIES[:4])


def vuln_table(rows, vulns):
    lines = ["| Severity | Vulnerability | Package(s) | Fixed in |", "|---|---|---|---|"]
    for k in sorted(rows, key=lambda k: (SEV_RANK.get(vulns[k]["severity"], 9), k)):
        e = vulns[k]
        aliases = sorted(i for i in e["ids"] if i != k)
        name = k + (f' ({", ".join(aliases)})' if aliases else "")
        lines.append(f'| {e["severity"]} | {name} | {"<br>".join(sorted(e["packages"]))} | '
                     f'{", ".join(sorted(e["fix"])) or "-"} |')
    return "\n".join(lines)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("images", nargs="*")
    p.add_argument("--arch", default="arm64")
    p.add_argument("--rescan", action="store_true")
    p.add_argument("--org", default=os.environ.get("CG_ORG") or "${CG_ORG}")
    p.add_argument("--registry", default=os.environ.get("CG_REGISTRY") or "cgr.dev")
    args = p.parse_args()

    names = args.images or sorted(d.name for d in (ROOT / "images").iterdir() if (d / "versions.env").exists())
    scans = ROOT / "dist" / "scans"
    scans.mkdir(parents=True, exist_ok=True)
    platform = f"linux/{args.arch}"

    results = []
    for name in names:
        env = read_env(ROOT / "images" / name / "versions.env")
        if "UPSTREAM_IMAGE" not in env:
            print(f"skip {name}: no UPSTREAM_IMAGE", file=sys.stderr)
            continue
        ours_ref = f'local/{name}:{env["UPSTREAM_VERSION"]}'
        if subprocess.run(["docker", "image", "inspect", ours_ref], capture_output=True).returncode != 0:
            print(f"skip {name}: {ours_ref} not built", file=sys.stderr)
            continue
        print(f"scanning {name}", file=sys.stderr)
        ours_doc = grype(f"docker:{ours_ref}", None, scans / f"{name}.ours.json", args.rescan)
        up_doc = grype(f'registry:{env["UPSTREAM_IMAGE"]}', platform, scans / f"{name}.upstream.json", args.rescan)
        ours, up = summarise(ours_doc), summarise(up_doc)
        ours["image_id"] = target(ours_doc).get("imageID", "?")
        repo_digests = target(up_doc).get("repoDigests") or []
        up["index_digest"] = repo_digests[0].split("@", 1)[1] if repo_digests else None
        up["platform_digest"] = target(up_doc).get("manifestDigest", "?")
        ours["bases"] = bases(env, args.registry, args.org, args.arch)
        results.append((name, ours_ref, env["UPSTREAM_IMAGE"], ours, up))

    meta = json.loads(subprocess.run(["grype", "version", "-o", "json"], capture_output=True, text=True).stdout or "{}")
    db = subprocess.run(["grype", "db", "status", "-o", "json"], capture_output=True, text=True).stdout
    db_built = json.loads(db).get("built", "?") if db.strip().startswith("{") else "?"

    out = [
        "# Vulnerability comparison: upstream vs Chainguard-based rebuilds",
        "",
        f'Generated {datetime.date.today().isoformat()} with grype {meta.get("version", "?")} '
        f"(vulnerability DB built {db_built}) on {platform}. Regenerate with `make report`.",
        "",
        "Counts are grype matches (one per vulnerability per package), shown as Critical / High / Medium / Low. "
        "Negligible and Unknown are included in totals. \"Removed\" are vulnerabilities (deduplicated by CVE) "
        "found only upstream, \"new\" are found only in ours, and \"shared\" are found in both.",
        "",
        "| Image | Ours C/H/M/L | Ours total | Upstream C/H/M/L | Upstream total | Reduction | Removed | Shared | New |",
        "|---|---|---|---|---|---|---|---|---|",
    ]
    sections = []
    for name, ours_ref, up_ref, ours, up in results:
        ok, uk = set(ours["vulns"]), set(up["vulns"])
        removed, shared, new = uk - ok, uk & ok, ok - uk
        red = f'{(1 - ours["total"] / up["total"]) * 100:.0f}%' if up["total"] else "-"
        out.append(f'| [{name}](#{name}) | {fmt_counts(ours["counts"])} | {ours["total"]} | '
                   f'{fmt_counts(up["counts"])} | {up["total"]} | {red} | {len(removed)} | {len(shared)} | {len(new)} |')

        up_pinned = f'{up_ref.rsplit(":", 1)[0]}@{up["index_digest"]}' if up["index_digest"] else up_ref
        s = [f"## {name}", "",
             "| Role | Image |", "|---|---|",
             f'| Ours (local build) | `{ours_ref}` (image ID `{ours["image_id"]}`) |']
        s += [f"| {'Chainguard base' if not ref.startswith('local/') else 'Base'}, {role} | `{ref}` |"
              for role, ref in ours["bases"]]
        s += [f"| Upstream | `{up_ref}`<br>index `{up['index_digest'] or '?'}`, "
              f"{platform} manifest `{up['platform_digest']}` |", "",
              "Reproduce these scans by hand:", "", "```sh",
              f"grype docker:{ours_ref}",
              f"grype --platform {platform} registry:{up_pinned}",
              "# the Chainguard base(s) on their own:"]
        s += [f"grype registry:{ref}" for ref in dict.fromkeys(r for _, r in ours["bases"] if not r.startswith("local/"))]
        s += ["```", "",
              "| | " + " | ".join(SEVERITIES) + " | Total | Fix available |",
             "|---|" + "---|" * (len(SEVERITIES) + 2)]
        for label, r in (("Ours", ours), ("Upstream", up)):
            s.append(f"| {label} | " + " | ".join(str(r["counts"][x]) for x in SEVERITIES)
                     + f' | {r["total"]} | {r["fixable"]} |')
        s += ["", "Unique vulnerabilities by severity (C/H/M/L): "
              f"removed {fmt_counts(sev_counts(up['vulns'], removed))}, "
              f"shared {fmt_counts(sev_counts(ours['vulns'], shared))}, "
              f"new {fmt_counts(sev_counts(ours['vulns'], new))}.", ""]
        if new:
            s += [f"### New in ours ({len(new)})", "", vuln_table(new, ours["vulns"]), ""]
        if shared:
            s += [f"### Shared ({len(shared)})", "", vuln_table(shared, ours["vulns"]), ""]
        crit_high = {k for k in removed if up["vulns"][k]["severity"] in ("Critical", "High")}
        if crit_high:
            s += [f"<details><summary>Removed Critical/High ({len(crit_high)} of {len(removed)} removed)</summary>",
                  "", vuln_table(crit_high, up["vulns"]), "", "</details>", ""]
        sections.append("\n".join(s))

    tot_o = sum(r[3]["total"] for r in results)
    tot_u = sum(r[4]["total"] for r in results)
    out += ["", f"**All images:** {tot_o} findings in ours vs {tot_u} upstream"
            + (f" ({(1 - tot_o / tot_u) * 100:.0f}% fewer)." if tot_u else "."), ""]

    out += ["## Images compared", "",
            "| Image | Ours (local build) | Base(s) | Upstream |", "|---|---|---|---|"]
    for name, ours_ref, up_ref, ours, up in results:
        base_cell = "<br>".join(f"{role}: `{ref.split('@')[0]}`" for role, ref in ours["bases"])
        out.append(f"| {name} | `{ours_ref}` | {base_cell} | `{up_ref}` |")
    out += ["", "Base digests are in each image's section below and in `images/<name>/versions.env`. "
            "Upstream images are scanned for the same platform as ours.", "",
            "## Reproducing the scans", "",
            "Each image section has the exact commands, with upstream pinned by digest. In general:", "",
            "```sh",
            "grype db update && grype version            # note the DB build date; counts move as the DB updates",
            "make build IMAGE=<name> CG_ORG=<org>          # ours must exist locally as local/<name>:<version>",
            "grype docker:local/<name>:<version>",
            f"grype --platform {platform} registry:<upstream image>",
            "grype -o json ... | jq '.matches | length'   # match count, as used in this report",
            "make report CG_ORG=<org>                     # rescan every pair and rewrite this file",
            "```", ""]
    out += sections
    (ROOT / "docs" / "VULN-COMPARISON.md").write_text("\n".join(out) + "\n")
    print("wrote docs/VULN-COMPARISON.md", file=sys.stderr)


if __name__ == "__main__":
    main()
