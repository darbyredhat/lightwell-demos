"""Open or update the Lightwell merge request on a GitLab project.

Uses the GitLab REST API (CI_API_V4_URL in a pipeline) with the token in LIGHTWELL_TOKEN.
If an open merge request from the branch exists, updates its title and description;
otherwise creates one into the default branch. Both carry the label "lightwell".
"""
import argparse
import json
import os
import sys
import urllib.parse
import urllib.request

LABEL = "lightwell"


def api(method, url, token, body=None):
    data = json.dumps(body).encode() if body is not None else None
    request = urllib.request.Request(url, data=data, method=method)
    request.add_header("PRIVATE-TOKEN", token)
    if data is not None:
        request.add_header("Content-Type", "application/json")
    with urllib.request.urlopen(request, timeout=30) as response:
        return json.load(response)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", required=True, help="Project path, for example group/name")
    parser.add_argument("--branch", required=True, help="Source branch")
    parser.add_argument("--title", required=True)
    parser.add_argument("--body-file", required=True, help="Markdown file for the description")
    parser.add_argument("--api-url", default=os.environ.get("CI_API_V4_URL", "https://gitlab.com/api/v4"))
    args = parser.parse_args()

    token = os.environ.get("LIGHTWELL_TOKEN")
    if not token:
        sys.exit("LIGHTWELL_TOKEN is not set")
    with open(args.body_file, encoding="utf-8") as handle:
        description = handle.read()

    project_url = f"{args.api_url}/projects/{urllib.parse.quote(args.project, safe='')}"
    query = urllib.parse.urlencode({"state": "opened", "source_branch": args.branch})
    existing = api("GET", f"{project_url}/merge_requests?{query}", token)

    if existing:
        iid = existing[0]["iid"]
        mr = api("PUT", f"{project_url}/merge_requests/{iid}", token,
                 {"title": args.title, "description": description, "add_labels": LABEL})
        print(f"Updated merge request: {mr['web_url']}")
    else:
        default_branch = api("GET", project_url, token)["default_branch"]
        mr = api("POST", f"{project_url}/merge_requests", token, {
            "source_branch": args.branch,
            "target_branch": default_branch,
            "title": args.title,
            "description": description,
            "labels": LABEL,
            "remove_source_branch": True,
        })
        print(f"Opened merge request: {mr['web_url']}")


if __name__ == "__main__":
    main()
