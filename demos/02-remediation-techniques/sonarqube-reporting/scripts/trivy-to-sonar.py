#!/usr/bin/env python3
"""Convert a Trivy JSON report into a SonarQube Generic Issue Import file.

SonarQube Community Build has no dependency scanning, so the demo imports Trivy's findings as
external issues (sonar.externalIssuesReportPaths). Uses the SonarQube 10.3+ format: a "rules"
array (with cleanCodeAttribute and a SECURITY impact, so findings count as security issues) and
an "issues" array. Each issue sits on the pom.xml line that sets the library's version.

Usage: trivy-to-sonar.py TRIVY_JSON POM_XML OUT_JSON [--packages group:artifact,...]
  --packages  keep only these libraries (the demo keeps the ones Lightwell remediates)
"""
import argparse
import json
import re

SEVERITY = {"CRITICAL": "BLOCKER", "HIGH": "HIGH", "MEDIUM": "MEDIUM", "LOW": "LOW"}


def version_line(pom_lines, artifact_id):
    """1-based line of the library's version property, else its <artifactId>, else 1."""
    artifact_tag = f"<artifactId>{artifact_id}</artifactId>"
    for index, line in enumerate(pom_lines):
        if artifact_tag not in line:
            continue
        for following in pom_lines[index + 1:index + 4]:
            match = re.search(r"<version>\$\{([^}]+)\}</version>", following)
            if match:
                property_tag = f"<{match.group(1)}>"
                for number, candidate in enumerate(pom_lines, start=1):
                    if property_tag in candidate:
                        return number
        return index + 1
    return 1


def convert(report, pom_lines, packages):
    rules, issues = {}, []
    for result in report.get("Results", []):
        for vuln in result.get("Vulnerabilities") or []:
            package = vuln["PkgName"]
            if packages and package not in packages:
                continue
            cve = vuln["VulnerabilityID"]
            severity = SEVERITY.get(vuln.get("Severity", ""), "LOW")
            rules.setdefault(cve, {
                "id": cve,
                "name": f"{cve}: {vuln.get('Title', 'vulnerable dependency')}"[:200],
                "description": vuln.get("Description") or vuln.get("PrimaryURL") or cve,
                "engineId": "trivy",
                "cleanCodeAttribute": "TRUSTWORTHY",
                "impacts": [{"softwareQuality": "SECURITY", "severity": severity}],
            })
            line = version_line(pom_lines, package.split(":")[-1])
            fixed = vuln.get("FixedVersion") or "no upstream fix"
            issues.append({
                "ruleId": cve,
                "primaryLocation": {
                    "message": f"{package} {vuln['InstalledVersion']} is affected by {cve} ({vuln.get('Severity', '')}); fixed upstream in {fixed}",
                    "filePath": "pom.xml",
                    "textRange": {"startLine": line, "endLine": line},
                },
            })
    return {"rules": list(rules.values()), "issues": issues}


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("trivy_json")
    parser.add_argument("pom_xml")
    parser.add_argument("out_json")
    parser.add_argument("--packages", default="", help="comma-separated group:artifact list")
    args = parser.parse_args()

    with open(args.trivy_json) as handle:
        report = json.load(handle)
    with open(args.pom_xml) as handle:
        pom_lines = handle.read().splitlines()
    packages = {p.strip() for p in args.packages.split(",") if p.strip()}

    converted = convert(report, pom_lines, packages)
    with open(args.out_json, "w") as handle:
        json.dump(converted, handle, indent=2)
        handle.write("\n")
    print(f"   {len(converted['issues'])} issues for SonarQube ({len(converted['rules'])} rules) in {args.out_json}")


if __name__ == "__main__":
    main()
