# GitHub Copilot with Lightwell

**First time?** Do [setup.md](setup.md) once. Run every command from the repo root.

- **Length:** about 12 minutes.
- **Audience:** technical.
- **Story:** A developer asks GitHub Copilot, in plain language, whether Lightwell can fix any of the app's dependencies. An agent skill (Lightwell Transform) gives Copilot the steps: it clones the repo, audits the pom against the Lightwell catalog, moves what it can to the Lightwell build of the same version, reruns the audit, and opens a pull request. CI passes, and a person merges. It's the same skill as the Codex, Antigravity, Cursor, and Claude videos, now in VS Code with Copilot.
- **Credentials:** your GitHub login (VS Code for Copilot, `gh` for the skill's push and PR). No Lightwell credentials (public demo feeds).
- **Repo:** `GITHUB_OWNER/lightwell-demo-payments-copilot`, created from [apps/payments-service](../../../apps/payments-service/) by `create-demo-repo.sh`, with workflow **Build**.
- **Skill:** [rstroop/lightwell-transform](https://github.com/rstroop/lightwell-transform) at commit `89172be`, in `~/.copilot/skills/lightwell-transform`, with a `catalog.json` generated from this repo's shared catalog.
- **Video:** [video-script.md](video-script.md) is the narration and shot list for a recorded version that matches the other AI-assistant videos.
- **Last verified:** not yet run end to end in VS Code. The audit output below was checked by running the skill's `pom-compare.py` against the app's pom and the generated catalog (2026-12-24).

| Part | Time | What the audience sees |
|---|---|---|
| 1. The setup | 2 min | The skill folder and the empty workspace in VS Code |
| 2. Ask Copilot | 4 min | A plain-language request; Copilot clones, audits, and reports one update and two flagged libraries |
| 3. The change | 2 min | One property in pom.xml, rechecked by a second audit |
| 4. The pull request | 3 min | Commit and PR with approval; CI passes on the Lightwell version |
| 5. Wrap-up | 1 min | Recap slide; how it compares with the other remediation demos |

---

## Before the demo

- [ ] `GITHUB_OWNER` set in the demo terminal (see the [GitHub plugin demo](../github-plugin/README.md#before-the-demo)).
- [ ] Reset done and preflight passes (all `OK`):
  ```sh
  demos/02-remediation-techniques/github-copilot/reset.sh "$GITHUB_OWNER"
  demos/02-remediation-techniques/github-copilot/preflight.sh "$GITHUB_OWNER"
  ```
- [ ] VS Code open on `~/lightwell-copilot-demo`, a **new chat** in **Agent** mode, zoomed in.
- [ ] A terminal tab in `~/.copilot/skills/lightwell-transform` (for Part 1).
- [ ] Browser tabs open:
  - `https://github.com/rstroop/lightwell-transform`
  - `https://github.com/GITHUB_OWNER/lightwell-demo-payments-copilot`
  - `https://github.com/GITHUB_OWNER/lightwell-demo-payments-copilot/pulls`
- [ ] Optional: a rehearsal run the day before (Part 2 to Part 4), then reset.

---

## Part 1: The setup (2 min)

**Show:** the opening slide: open [slides/index.html](slides/index.html) in a browser and press F for full screen. Leave it up for about 30 seconds.

> "Many developers already have an AI assistant in their editor. Here it's GitHub Copilot in VS Code. Let's see what it takes for Copilot to move an app to Lightwell builds."

**Show:** the skill's repo (the first tab): the `SKILL.md` README with **Critical execution rules** and **What the POM compare script does**. Then the terminal tab: `ls`.

| File | What it does |
|---|---|
| `SKILL.md` | The instructions Copilot follows: audit, ask about scope, edit only `<properties>`, re-audit, ask before commit and before PR |
| `pom-compare.py` | Compares every dependency in the pom with the catalog |
| `git-workflow.py` | Clone, branch, commit, push, and open the PR |
| `catalog.json` | Which Lightwell builds exist. In production it comes from your Lightwell console; here, the builds on the public demo feeds |

> "That's the whole setup: one skill folder and a catalog file. Nothing to install in the app, and no server."

**Show:** the app's repo (the second tab): the payments-service pom, with Woodstox `6.0.3`.

**Presenter notes:**
- `~/.copilot/skills/` is Copilot's personal skills folder; the same folder works for the Copilot CLI. The other videos used `~/.claude/skills/`, `~/.cursor/skills-cursor/`, and `~/.codex/skills/` with the same files.
- The real catalog is behind the Lightwell console login, so this demo generates it from the builds on the public feeds ([generate-catalog.py](generate-catalog.py)).

---

## Part 2: Ask Copilot (4 min)

**Do:** in the chat, type (with your owner in the URL):

```text
Can you check this repo to see if any of the dependencies have vulnerabilities that can be fixed with Lightwell? https://github.com/GITHUB_OWNER/lightwell-demo-payments-copilot
```

> "No special syntax. A developer asks the way they'd ask a teammate."

**Show:** Copilot picks up the skill (it reads `SKILL.md`), checks `python3`, `git`, and `gh`, confirms `catalog.json`, and clones the repo into `lightwell-clones/`. Each terminal command asks for approval: click **Allow**.

> "It asks before each command only because approvals are on for this demo. In a pipeline you'd approve these up front."

**Show:** the audit result. Expected:

| Library | In the pom | Result |
|---|---|---|
| woodstox-core | `6.0.3` | **Needs update** to `6.0.3.rhlw-00001` |
| org.json | `20220320` | Flagged: base version mismatch, not changed |
| json-path | `2.7.0` | Flagged: the catalog has `2.8.0`, a real upgrade, not changed |
| The rest | | Not in the catalog |

> "One library has a Lightwell build of the exact version the app runs. Two are flagged and left for a person to decide. It doesn't guess."

**Show:** Copilot asks whether to update the `ci-community` profile too. Answer:

```text
Just the default properties.
```

> "You stay in control of the scope. The profile is for a community CI build, not production."

**Presenter notes:**
- org.json is flagged because Lightwell publishes it as `20220320.0.0.rhlw-00007`, and the skill compares the text before `.rhlw`. The GitHub plugin and OpenRewrite demos do move org.json. If asked: "the skill is cautious; a person can make that change."
- json-path: the public feed has a Lightwell build of `2.8.0` only, so moving to it is an upgrade.
- Copilot's wording and order vary between runs and models. What matters: one update, two flagged, and the scope question.

---

## Part 3: The change (2 min)

**Show:** Copilot edits `lightwell-clones/lightwell-demo-payments-copilot/pom.xml`. Open the diff (click the file in the chat's changed-files list):

```diff
-    <woodstox.version>6.0.3</woodstox.version>
+    <woodstox.version>6.0.3.rhlw-00001</woodstox.version>
```

> "Same version, 6.0.3, now the Lightwell build, which fixes CVE-2022-40152. One line, no code changes, no forced upgrade."

**Do:** click **Keep** if VS Code asks.

**Show:** Copilot reruns the audit: woodstox-core is now `[OK UP-TO-DATE]`.

> "It doesn't take its own word for it. The skill reruns the audit to prove the change landed."

---

## Part 4: The pull request (3 min)

**Show:** Copilot asks to commit. Answer `Yes`. Then it asks to push and open a pull request. Answer `Yes`.

> "Every step that leaves the laptop asks first. From here it's plain git: a branch, a commit, a pull request."

**Show:** the PR link in the chat. Open it (or the pulls tab): **Update dependencies to Lightwell remediated versions**, from branch `lightwell-remediation-updates`.

- **Conversation:** Copilot's summary: what changed, what it left alone, and why.
- **Files changed:** only `pom.xml`, one line.
- **Checks:** **Build / mvn verify** passing (about 1 minute).

> "The app's own CI builds and tests the Lightwell version. Green means it works for this app."

**Do:** merge the PR.

> "A person reviewed it, CI proved it, and it's merged."

**Presenter notes:**
- In the videos the repo belonged to a colleague, so the push was refused and the skill forked. Here you own the repo, so the push works directly. If asked, that fallback is in `git-workflow.py`.
- If the PR body has no CVE number, that's expected: the skill writes it from the audit, which has no CVE data.

---

## Part 5: Wrap-up (1 min)

**Show:** the recap slide: press the right arrow in the slideshow (or open [slides/index.html#2](slides/index.html#2)).

> "Your developers ask in their own words, Copilot does the tedious part with a skill, and the fix arrives as a pull request your CI checks and a person approves."

If asked how this compares:

| | GitHub plugin demo | Renovate demo | OpenRewrite demo | GitHub Copilot demo (this one) |
|---|---|---|---|---|
| Started by | A workflow | Renovate's schedule | A workflow | A developer, in plain language |
| Finds Lightwell builds | From its catalog | From the feed | From the feed | From the skill's catalog |
| Scope decision | Every catalog match | Every annotated property | Only libraries in the recipe | Asks the developer |
| Custom code | The plugin | None | None | The skill (instructions and two scripts) |

---

## Reset (before and after each run)

```sh
demos/02-remediation-techniques/github-copilot/reset.sh "$GITHUB_OWNER"
```

It closes open PRs, deletes the `lightwell-remediation-updates` branch, moves `main` back to the `demo-start` tag, deletes the local clone in `~/lightwell-copilot-demo/lightwell-clones/`, and regenerates `catalog.json`. Then start a new chat in VS Code.

## Troubleshooting

| Symptom | Fix |
|---|---|
| Copilot answers from general knowledge and doesn't use the skill | Check that it lists the skill (see setup.md step 4); start a new chat in **Agent** mode, or say "use the lightwell-transform skill" |
| `CATALOG FRESHNESS WARNING` | `catalog.json` is over 48 hours old; run `reset.sh` |
| Commit step prints `git identity not configured` | Set the global `user.name` and `user.email` (setup.md step 1) |
| Audit says woodstox is `[OK UP-TO-DATE]` before any change | `main` has a merged PR; run `reset.sh` |
| Push fails and the skill tries to fork | `gh` is logged in as a different user than `GITHUB_OWNER`; `gh auth switch` |
| PR updated instead of opened | An open PR from an earlier run; run `reset.sh` first |
| Build check fails on the PR | The public feed no longer has `woodstox-core 6.0.3.rhlw-00001` (preflight checks it); update the shared catalog |
| Copilot also edits the `ci-community` profile | It skipped the scope question; say "only the default properties" and let it undo the profile change, or reset and rerun |
