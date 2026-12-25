# GitHub Copilot video: narration and shot list

A recorded version of this demo, in the same format as the Codex, Antigravity, Cursor, and Claude videos ("Remediation Demo - Lightwell + ..."). About 4 to 5 minutes, about 700 words of narration. The opening and closing lines match the other four videos word for word, so the series stays consistent.

Record the screen first ([README.md](README.md) Parts 1 to 4, with a reset and preflight before), then record the narration over it. Copilot's wording varies between runs, so match each line to what's on screen and trim where the footage is shorter.

| # | Shot (on screen) | Narration |
|---|---|---|
| 1 | Lightwell title card, animated text: "you can't simply **upgrade** away." | Your applications run on open source, and some of those packages carry vulnerabilities you can't simply upgrade away. Lightwell, from Red Hat, delivers trusted, remediated packages so your teams can close critical vulnerabilities without breaking what already works. |
| 2 | Title card: where Lightwell fits (dependency layer of the CI/CD pipeline) | Lightwell fits at the dependency layer of your CI/CD pipeline. Your builds pull remediated packages through the same build tools and repositories you already run. Adopting it is a version change in your build file, not a replatform. I'm [narrator]. Let me show you how it works. |
| 3 | Browser: the `rstroop/lightwell-transform` README | This is the Lightwell Transform agent skill. It reads your Maven POM files, compares every dependency against the Lightwell catalog, and reports exactly where a remediated build is available. |
| 4 | Terminal in `~/.copilot/skills/lightwell-transform`: `ls` shows `catalog.json  git-workflow.py  pom-compare.py  SKILL.md` | Here it's installed for GitHub Copilot, in Copilot's skills folder. The skill instructions, a script that compares your POM file, a Git workflow helper, and the catalog file that comes with your Lightwell subscription. That's the whole setup. |
| 5 | VS Code opens on the empty `lightwell-copilot-demo` folder; Copilot Chat in Agent mode | Now we open VS Code, with GitHub Copilot in agent mode. Nothing to install in the application, and nothing new for your developers to learn. |
| 6 | Browser: the `lightwell-demo-payments-copilot` repo, then the pom with `woodstox.version` 6.0.3 | The project is Payments Service, a Java application built with Maven. Its POM file pins open source libraries, and some of those versions carry known vulnerabilities. Upgrading each one could mean code changes and retesting. Let's see what Lightwell does instead. |
| 7 | Typing the request in the chat, with the repo URL | All it takes is a plain-language request. Can you check this repo to see if any of the dependencies have vulnerabilities that can be fixed with Lightwell? No special syntax. Just a question, the way you'd ask a teammate. |
| 8 | Copilot reads `SKILL.md`, runs `--version` checks, finds `catalog.json`, clones into `lightwell-clones` | Copilot recognizes this is a job for the Lightwell Transform skill. It loads the skill, checks for Python, Git, and the GitHub command line, confirms the catalog is in place, and clones the repository. |
| 9 | Clicking **Allow** on a terminal command | It asks permission at every step only because approvals are turned on for this demo. In an automated pipeline, you'd grant those up front, and the whole flow runs hands-free. |
| 10 | The audit result in the chat | Now the audit runs, comparing every dependency against the Lightwell catalog. Woodstox, an XML library this service depends on, has a Lightwell remediated build of the exact version it already runs. |
| 11 | Same result, scrolled to the flagged libraries | The report is honest about the limits, too. JSON Path would need a real version upgrade, and the org.json version doesn't line up with the catalog, so both are flagged for your team to decide instead of changed silently. |
| 12 | Copilot asks about the `ci-community` profile; typing "Just the default properties." | Copilot also spots a separate community build profile and asks how far to go. We'll keep it to the default properties, the ones that ship in the production build. You stay in control of the scope. |
| 13 | The pom diff: `6.0.3` to `6.0.3.rhlw-00001` | And here's the change itself. Woodstox 6.0.3 stays 6.0.3, now the Red Hat Lightwell build, which fixes a known denial of service vulnerability. No code changes and no forced upgrade. That's what minimal change looks like. |
| 14 | The second audit: woodstox-core `[OK UP-TO-DATE]` | Next, Copilot reruns the audit to prove the update worked. That check is built into the skill, so you're not relying on the agent's word for it. |
| 15 | Copilot asks to commit, then to open a pull request; answering "Yes" to each | Then it asks: commit the change and open a pull request? Yes. From here, it's standard Git. A new branch, a commit, and a push, following the review workflow you already have. |
| 16 | The PR link in the chat | Copilot opens the pull request and writes a clear description of what changed and why, so the people who own this code have everything they need to review it. |
| 17 | GitHub: the PR **Update dependencies to Lightwell remediated versions**, the description, then Files changed (pom.xml, one line) | Here it is on GitHub. The description lists what was updated and what was left alone. And the files changed? Just one line in the POM file. |
| 18 | GitHub: the **Build / mvn verify** check passing | And because it's an ordinary pull request, your own CI runs on it. The build and tests pass on the Lightwell version, before anyone merges. |
| 19 | Lightwell "Learn More" card with the QR code | That's Lightwell, a stronger security posture with minimal change and very little friction to adopt. Ready to see what Lightwell can do for your pipeline? Scan the QR code to talk with our team. |

## Differences from the other four videos

| | Codex, Antigravity, Cursor, Claude videos | This video |
|---|---|---|
| Repo | A colleague's `payments-service`; the push is refused and the skill forks | Your own `lightwell-demo-payments-copilot`; the push works |
| Updates | 11 (Spring, Jackson, Commons IO, HttpClient, JSON Path, and more) | 1 (Woodstox): the only same-version Lightwell build on the public demo feeds that this app builds with |
| Flagged | SnakeYAML (base version) | JSON Path and org.json (base version) |
| CI on the PR | Waiting for a maintainer's approval | **Build / mvn verify** passes (shot 18) |

The numbers are what the public demo feeds support today. With a subscription catalog and a production Lightwell feed, the same prompt finds more.
