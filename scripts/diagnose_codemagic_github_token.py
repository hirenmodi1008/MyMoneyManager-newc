#!/usr/bin/env python3
"""Check the Codemagic GitHub token without building the Flutter application.

The probe reads repository metadata and creates an unattached Git blob. It does
not create a branch, commit, tree, file, or change any existing repository ref.
"""
from __future__ import annotations

import json
import os
import sys
from datetime import datetime, timezone
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

OWNER_REPO = "hirenmodi1008/MyMoneyManager"
API_ROOT = "https://api.github.com"


def request_json(path: str, token: str, method: str = "GET", payload=None):
    data = None if payload is None else json.dumps(payload).encode("utf-8")
    request = Request(f"{API_ROOT}{path}", data=data, method=method)
    request.add_header("Accept", "application/vnd.github+json")
    request.add_header("Authorization", f"Bearer {token}")
    request.add_header("X-GitHub-Api-Version", "2022-11-28")
    request.add_header("User-Agent", "MyMoneyManager-Codemagic-Token-Diagnostic")
    if data is not None:
        request.add_header("Content-Type", "application/json")
    with urlopen(request, timeout=25) as response:
        body = response.read()
        return response.status, json.loads(body.decode("utf-8")) if body else {}


def main() -> int:
    token = os.environ.get("GITHUB_STATUS_TOKEN", "").strip()
    if not token:
        print("FAIL: GITHUB_STATUS_TOKEN is missing from this workflow environment.")
        return 2

    try:
        repo_status, repository = request_json(f"/repos/{OWNER_REPO}", token)
        if repository.get("full_name", "").lower() != OWNER_REPO.lower():
            print("FAIL: GitHub authenticated, but repository identity did not match.")
            return 3

        probe = {
            "purpose": "Codemagic GitHub token permission diagnostic",
            "build_id": os.environ.get("CM_BUILD_ID", ""),
            "checked_at_utc": datetime.now(timezone.utc).isoformat(),
        }
        blob_status, blob = request_json(
            f"/repos/{OWNER_REPO}/git/blobs",
            token,
            method="POST",
            payload={"content": json.dumps(probe, sort_keys=True), "encoding": "utf-8"},
        )
        if not blob.get("sha"):
            print("FAIL: GitHub accepted the request but returned no blob SHA.")
            return 4

        print(
            "PASS: Codemagic token authenticated and has repository Contents write access. "
            f"Repository HTTP {repo_status}; blob creation HTTP {blob_status}. "
            "Only an unattached Git blob was created; no branch, commit, or repository file changed."
        )
        return 0
    except HTTPError as exc:
        try:
            body = exc.read().decode("utf-8", errors="replace")
            message = str(json.loads(body).get("message", "No GitHub error message")) if body else "No GitHub error message"
        except (ValueError, OSError):
            message = "GitHub returned an unreadable error response"
        print(f"FAIL: GitHub API HTTP {exc.code}; {message[:400]}")
        return 5
    except (URLError, TimeoutError, ValueError, OSError) as exc:
        print(f"FAIL: {type(exc).__name__}: {str(exc)[:250]}")
        return 6


if __name__ == "__main__":
    sys.exit(main())
