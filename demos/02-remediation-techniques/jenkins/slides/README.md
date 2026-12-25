# Jenkins demo slides

| Slide | When | Source |
|---|---|---|
| [opening.png](opening.png) | Start of Part 1: the three questions, no results | [opening.html](opening.html) |
| [recap.png](recap.png) | Wrap-up: results, the Woodstox change, takeaways | [recap.html](recap.html) |

To present, open [index.html](index.html) in a browser: it plays the slides in order as a slideshow. Press F for full screen, the right arrow, Space, or a click for the next slide, and the left arrow to go back. `index.html#2` opens on the recap. The player is shared by all demos: [demos/slideshow.js](../../../slideshow.js).

The PNGs are 1920×1080. To re-render after editing, use the command in the [Lightwell walkthrough's slides README](../../../00-getting-started/lightwell-walkthrough/slides/README.md), with `02-remediation-techniques/jenkins` in place of `00-getting-started/lightwell-walkthrough`.

The recap hardcodes facts that drift with the public Lightwell feed and the app: **2 updates**, **4 CVEs fixed**, **9 tests pass**, and **6.0.3.rhlw-00001**. After a feed change, check them against the rehearsal's PR and PR build log. If you change a fact on a slide, change it in the Jenkins demo script too.
