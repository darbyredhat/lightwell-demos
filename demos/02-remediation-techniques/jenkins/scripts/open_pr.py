#!/usr/bin/env python3
"""Stage "Open pull request" of lightwell-remediate: opens or updates the Lightwell pull request
from lightwell/remediations, labeled "lightwell", with out/pr-title.txt and out/pr-body.md.
Uses the GitHub REST API with GITHUB_TOKEN (Python standard library only), like the Tekton demo's open-pr Task.
"""
import json
import os
import urllib.request

BRANCH = "lightwell/remediations"
LABEL = "lightwell"
repo = os.environ["TARGET_REPO"]
out = os.path.join(os.environ["WORKSPACE"], "out")
api = f"https://api.github.com/repos/{repo}"


def call(method, url, body=None):
    data = json.dumps(body).encode() if body is not None else None
    request = urllib.request.Request(url, data=data, method=method)
    request.add_header("Authorization", f"Bearer {os.environ['GITHUB_TOKEN']}")
    request.add_header("Accept", "application/vnd.github+json")
    with urllib.request.urlopen(request, timeout=30) as response:
        return json.load(response)


title = open(f"{out}/pr-title.txt", encoding="utf-8").read()
body = open(f"{out}/pr-body.md", encoding="utf-8").read()
owner = repo.split("/")[0]
existing = call("GET", f"{api}/pulls?state=open&head={owner}:{BRANCH}")

if existing:
    pr = call("PATCH", f"{api}/pulls/{existing[0]['number']}", {"title": title, "body": body})
    action = "Updated"
else:
    base = call("GET", api)["default_branch"]
    pr = call("POST", f"{api}/pulls", {"title": title, "body": body, "head": BRANCH, "base": base})
    action = "Opened"
call("POST", f"{api}/issues/{pr['number']}/labels", {"labels": [LABEL]})

print(f"{action} PR: {pr['html_url']}")
