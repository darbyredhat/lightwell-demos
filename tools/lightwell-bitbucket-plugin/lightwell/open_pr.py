"""Open or update the Lightwell pull request on a Bitbucket Cloud repository.

Uses the Bitbucket REST API with the API token in LIGHTWELL_TOKEN (bearer auth).
If an open pull request from the branch exists, updates its title and description;
otherwise creates one into the repository's main branch, closing the branch on merge.
"""
import argparse
import json
import os
import sys
import urllib.parse
import urllib.request

API_URL = "https://api.bitbucket.org/2.0"


def api(method, url, token, body=None):
    data = json.dumps(body).encode() if body is not None else None
    request = urllib.request.Request(url, data=data, method=method)
    request.add_header("Authorization", f"Bearer {token}")
    request.add_header("Accept", "application/json")
    if data is not None:
        request.add_header("Content-Type", "application/json")
    with urllib.request.urlopen(request, timeout=30) as response:
        return json.load(response)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", required=True, help="Repository, for example workspace/name")
    parser.add_argument("--branch", required=True, help="Source branch")
    parser.add_argument("--title", required=True)
    parser.add_argument("--body-file", required=True, help="Markdown file for the description")
    args = parser.parse_args()

    token = os.environ.get("LIGHTWELL_TOKEN")
    if not token:
        sys.exit("LIGHTWELL_TOKEN is not set")
    with open(args.body_file, encoding="utf-8") as handle:
        description = handle.read()

    repo_url = f"{API_URL}/repositories/{args.repo}"
    query = urllib.parse.urlencode({"q": f'source.branch.name="{args.branch}" AND state="OPEN"'})
    existing = api("GET", f"{repo_url}/pullrequests?{query}", token)["values"]

    if existing:
        pr_id = existing[0]["id"]
        pr = api("PUT", f"{repo_url}/pullrequests/{pr_id}", token,
                 {"title": args.title, "description": description})
        print(f"Updated pull request: {pr['links']['html']['href']}")
    else:
        main_branch = api("GET", repo_url, token)["mainbranch"]["name"]
        pr = api("POST", f"{repo_url}/pullrequests", token, {
            "title": args.title,
            "description": description,
            "source": {"branch": {"name": args.branch}},
            "destination": {"branch": {"name": main_branch}},
            "close_source_branch": True,
        })
        print(f"Opened pull request: {pr['links']['html']['href']}")


if __name__ == "__main__":
    main()
