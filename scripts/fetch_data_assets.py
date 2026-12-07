#!/usr/bin/env python3
"""fetch_data_assets.py - download large Chancel data assets from GitHub Release.

Same pattern as mt5_publisher's template.zip flow (build_release.ps1):
large binaries live in a GitHub Release, not in git.

  Release: rhema-data-v1  (repo ChromeGenesis/chancel)
  Manifest: assets/data/MANIFEST.json  (paths + sha256 + sizes)

Usage:
  python3 scripts/fetch_data_assets.py           # fetch missing/mismatched only
  python3 scripts/fetch_data_assets.py --force   # re-download everything
  python3 scripts/fetch_data_assets.py --check   # verify only, no download

Requires `gh` CLI authenticated (gh auth login) for private repo access.
Falls back to urllib + GITHUB_TOKEN env if gh is unavailable.
"""

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import urllib.request

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(SCRIPT_DIR)
MANIFEST_PATH = os.path.join(PROJECT_ROOT, "assets", "data", "MANIFEST.json")


def sha256_of(path, chunk=4 * 1024 * 1024):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while True:
            b = f.read(chunk)
            if not b:
                break
            h.update(b)
    return h.hexdigest()


def load_manifest():
    with open(MANIFEST_PATH, "r", encoding="utf-8") as f:
        return json.load(f)


def needs_fetch(abs_path, entry):
    if not os.path.isfile(abs_path):
        return True, "missing"
    if os.path.getsize(abs_path) != entry["bytes"]:
        return True, "size mismatch"
    if sha256_of(abs_path) != entry["sha256"]:
        return True, "sha256 mismatch"
    return False, "ok"


def download_with_gh(entry, abs_path, repo, release):
    os.makedirs(os.path.dirname(abs_path), exist_ok=True)
    pattern = os.path.basename(entry["path"])
    # gh downloads by asset filename into a dest dir; use temp then move so
    # the exact filename/path is preserved for nested paths.
    tmp_dir = abs_path + ".dl"
    os.makedirs(tmp_dir, exist_ok=True)
    cmd = [
        "gh", "release", "download", release,
        "--repo", repo, "--pattern", pattern,
        "--output", os.path.join(tmp_dir, pattern),
        "--clobber",
    ]
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0:
        raise RuntimeError(f"gh download failed for {pattern}: {r.stderr.strip()}")
    shutil.move(os.path.join(tmp_dir, pattern), abs_path)
    shutil.rmtree(tmp_dir, ignore_errors=True)


def download_with_urllib(entry, abs_path, repo, release):
    # Works anonymously for public repos; a token only raises rate limits.
    token = os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
    headers = {"Accept": "application/vnd.github+json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    api = f"https://api.github.com/repos/{repo}/releases/tags/{release}"
    req = urllib.request.Request(api, headers=headers)
    with urllib.request.urlopen(req, timeout=60) as resp:
        data = json.load(resp)
    pattern = os.path.basename(entry["path"])
    asset = next((a for a in data.get("assets", []) if a["name"] == pattern), None)
    if asset is None:
        raise RuntimeError(f"asset {pattern} not found in release {release}")
    os.makedirs(os.path.dirname(abs_path), exist_ok=True)
    download_headers = {"Accept": "application/octet-stream"}
    if token:
        download_headers["Authorization"] = f"Bearer {token}"
    req = urllib.request.Request(asset["browser_download_url"], headers=download_headers)
    with urllib.request.urlopen(req, timeout=600) as resp, open(abs_path, "wb") as out:
        shutil.copyfileobj(resp, out, length=4 * 1024 * 1024)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()

    manifest = load_manifest()
    repo = manifest["repo"]
    release = manifest["release"]
    has_gh = shutil.which("gh") is not None

    failures = []
    for entry in manifest["files"]:
        abs_path = os.path.join(PROJECT_ROOT, entry["path"].replace("/", os.sep))
        if args.force:
            need, reason = True, "forced"
        else:
            need, reason = needs_fetch(abs_path, entry)
        if not need:
            print(f"  [OK] {entry['path']}")
            continue
        if args.check:
            print(f"  [MISSING] {entry['path']} ({reason})")
            failures.append(entry["path"])
            continue
        print(f"  [SYNC] {entry['path']} ({reason}) ...")
        try:
            if has_gh:
                try:
                    download_with_gh(entry, abs_path, repo, release)
                except Exception as gh_error:
                    # gh may be installed but unauthenticated; fall back to
                    # the anonymous GitHub API path.
                    print(f"  [FALLBACK] gh failed ({gh_error}); using HTTPS")
                    download_with_urllib(entry, abs_path, repo, release)
            else:
                download_with_urllib(entry, abs_path, repo, release)
        except Exception as e:
            print(f"  [FAIL] {entry['path']}: {e}")
            failures.append(entry["path"])
            continue
        # verify after download
        still_need, reason = needs_fetch(abs_path, entry)
        if not still_need:
            print(f"  [OK] {entry['path']}")
        else:
            print(f"  [CORRUPT] {entry['path']}: {reason}")
            failures.append(entry["path"])

    if failures:
        print(f"\n{len(failures)} file(s) missing/corrupt. Run without --check to fetch.")
        return 1
    print("\nAll data assets present and verified.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
