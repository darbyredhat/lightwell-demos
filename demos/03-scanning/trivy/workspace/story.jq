# Trivy JSON report: the total, then the findings in the libraries this demo moves to Lightwell builds.
[.Results[].Vulnerabilities[]?] as $all
| "Total: \($all | length) findings",
  ($all[]
   | select(.PkgName | test("woodstox-core|org.json:json|json-path"))
   | [.PkgName, .InstalledVersion, .VulnerabilityID, .Severity, "fixed in \(.FixedVersion)"]
   | @tsv)
