#!/usr/bin/env python3
"""Publish a minimal Codemagic build result to this private GitHub repository.

The GitHub token is read only from the Codemagic secret environment variable
GITHUB_STATUS_TOKEN. It is never printed or written to the status document.
"""
from __future__ import annotations

import base64
import json
import os
import sys
from datetime import datetime, timezone
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

OWNER_REPO = "hirenmodi1008/MyMoneyManager"
STATUS_PATH = "build-status/codemagic-latest.json"
API_ROOT = "https://api.github.com"


def request_json(url: str, token: str, method: str = "GET", payload=None):
    data = None if payload is None else json.dumps(payload).encode("utf-8")
    req = Request(url, data=data, method=method)
    req.add_header("Accept", "application/vnd.github+json")
    req.add_header("Authorization", f"Bearer {token}")
    req.add_header("X-GitHub-Api-Version", "2022-11-28")
    req.add_header("User-Agent", "MyMoneyManager-Codemagic-Status")
    if data is not None:
        req.add_header("Content-Type", "application/json")
    with urlopen(req, timeout=25) as response:
        body = response.read()
        return response.status, json.loads(body.decode("utf-8")) if body else {}


def main() -> int:
    token = os.environ.get("GITHUB_STATUS_TOKEN", "").strip()
    if not token:
        print("Codemagic status bridge skipped: GITHUB_STATUS_TOKEN is not configured.")
        return 0

    success_marker = os.path.join(os.path.expanduser("~"), "MMM_BUILD_SUCCEEDED")

    try:
        raw_artifacts = os.environ.get("CM_ARTIFACT_LINKS", "[]")
        artifacts = json.loads(raw_artifacts) if raw_artifacts else []
        artifact_details = [
            {
                "name": str(item.get("name", "")),
                "type": str(item.get("type", "")),
                "url": str(item.get("url", "")),
                "md5": str(item.get("md5", "")),
            }
            for item in artifacts
            if isinstance(item, dict) and item.get("name")
        ]
        artifact_names = [item["name"] for item in artifact_details]
        artifact_urls = {item["name"]: item["url"] for item in artifact_details if item["url"]}
        apk_artifact_found = any(
            item["name"].lower().endswith(".apk") or item["type"].lower() == "apk"
            for item in artifact_details
        )
        ios_simulator_artifact_found = any(
            item["name"].lower().endswith((".app", ".app.zip"))
            or item["type"].lower() in {"app", "ios-app"}
            for item in artifact_details
        )
        build_steps_succeeded = os.path.isfile(success_marker)
        artifacts_complete = apk_artifact_found and ios_simulator_artifact_found
        status = "success" if build_steps_succeeded and artifacts_complete else "failure"
        failure_reasons = []
        if not build_steps_succeeded:
            failure_reasons.append("Flutter checks or one of the platform builds failed")
        if not apk_artifact_found:
            failure_reasons.append("Android APK artifact missing from Codemagic publishing results")
        if not ios_simulator_artifact_found:
            failure_reasons.append("iOS Simulator .app artifact missing from Codemagic publishing results")

        document = {
            "provider": "Codemagic",
            "repository": OWNER_REPO,
            "branch": os.environ.get("CM_BRANCH", ""),
            "commit": os.environ.get("CM_COMMIT", ""),
            "build_id": os.environ.get("CM_BUILD_ID", ""),
            "project_id": os.environ.get("CM_PROJECT_ID", ""),
            "workflow": os.environ.get("CM_WORKFLOW_NAME", "my-money-manager-cloud-build"),
            "build_number": os.environ.get("BUILD_NUMBER", ""),
            "status": status,
            "build_steps_succeeded": build_steps_succeeded,
            "artifacts_complete": artifacts_complete,
            "failure_reasons": failure_reasons,
            "artifact_names": artifact_names,
            "artifacts": artifact_details,
            "artifact_urls": artifact_urls,
            "build_url": (
                "https://codemagic.io/app/"
                + os.environ.get("CM_PROJECT_ID", "")
                + "/build/"
                + os.environ.get("CM_BUILD_ID", "")
            ),
            "reported_at_utc": datetime.now(timezone.utc).isoformat(),
        }

        url = f"{API_ROOT}/repos/{OWNER_REPO}/contents/{STATUS_PATH}"
        sha = None
        try:
            _, existing = request_json(url, token)
            sha = existing.get("sha")
        except HTTPError as exc:
            if exc.code != 404:
                raise

        encoded = base64.b64encode(
            (json.dumps(document, indent=2, sort_keys=True) + "\n").encode("utf-8")
        ).decode("ascii")
        payload = {
            "message": f"Report Codemagic build {document['build_id']}: {status}",
            "content": encoded,
            "branch": "main",
        }
        if sha:
            payload["sha"] = sha

        request_json(url, token, method="PUT", payload=payload)
        print(f"Codemagic status bridge updated: {status}; build {document['build_id']}")
        return 0
    except HTTPError as exc:
        # Print only sanitized GitHub response details, never headers or credentials.
        try:
            response_body = exc.read().decode("utf-8", errors="replace")
            parsed_body = json.loads(response_body) if response_body else {}
            github_message = str(parsed_body.get("message", "No GitHub error message"))
        except (ValueError, OSError):
            github_message = "GitHub returned an unreadable error response"
        print(
            "WARNING: Codemagic status bridge GitHub API failure: "
            f"HTTP {exc.code}; {github_message[:500]}"
        )
        return 0
    except (URLError, TimeoutError, ValueError, OSError) as exc:
        # Do not hide the real build outcome if reporting itself is unavailable.
        print(
            "WARNING: Codemagic status bridge could not update GitHub: "
            f"{type(exc).__name__}: {str(exc)[:300]}"
        )
        return 0


if __name__ == "__main__":
    sys.exit(main())
