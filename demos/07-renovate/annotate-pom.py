#!/usr/bin/env python3
"""Add Renovate annotations above the version properties in payments-service's pom.xml.

Renovate's Lightwell preset only reads literal <version> values, and this pom sets versions
through properties. A standard Renovate comment above each property tells Renovate which
library the property controls:

    <!-- renovate: depName=com.fasterxml.woodstox:woodstox-core -->
    <woodstox.version>6.0.3</woodstox.version>

Usage: annotate-pom.py path/to/pom.xml   (edits the file in place; safe to rerun)
"""
import re
import sys

# Property -> the library Renovate looks up. Properties shared by several artifacts name the
# first one; Renovate updates the property, so all of them move together.
ANNOTATIONS = {
    "spring-boot.version": "org.springframework.boot:spring-boot",
    "spring.version": "org.springframework:spring-web",
    "spring-core.version": "org.springframework:spring-core",
    "spring-security.version": "org.springframework.security:spring-security-core",
    "jackson.version": "com.fasterxml.jackson.core:jackson-databind",
    "commons-io.version": "commons-io:commons-io",
    "httpclient.version": "org.apache.httpcomponents:httpclient",
    "json-path.version": "com.jayway.jsonpath:json-path",
    "snakeyaml.version": "org.yaml:snakeyaml",
    "json.version": "org.json:json",
    "woodstox.version": "com.fasterxml.woodstox:woodstox-core",
}


def annotate(text: str) -> str:
    for prop, dep in ANNOTATIONS.items():
        comment = f"<!-- renovate: depName={dep} -->"
        if comment in text:
            continue
        pattern = re.compile(rf"^(?P<indent>[ \t]*)<{re.escape(prop)}>", re.M)
        text, count = pattern.subn(lambda m: f"{m['indent']}{comment}\n{m.group(0)}", text, count=1)
        if count != 1:
            sys.exit(f"property {prop} not found")
    return text


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    path = sys.argv[1]
    with open(path, encoding="utf-8") as handle:
        text = handle.read()
    with open(path, "w", encoding="utf-8") as handle:
        handle.write(annotate(text))


if __name__ == "__main__":
    main()
