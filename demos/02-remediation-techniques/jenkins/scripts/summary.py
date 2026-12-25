#!/usr/bin/env python3
"""Prints one line per Lightwell update in matches.json (library, version change, CVEs fixed),
for the Scan stage's console. Usage: summary.py out/matches.json
"""
import json
import sys

for match in json.load(open(sys.argv[1], encoding="utf-8"))["matches"]:
    if not match.get("apply", True):
        continue
    cves = ", ".join(cve["id"] for cve in match.get("cves", [])) or "no CVEs listed"
    print(f"  {match['groupId']}:{match['artifactId']}  {match['fromVersion']} -> {match['toVersion']}  fixes {cves}")
