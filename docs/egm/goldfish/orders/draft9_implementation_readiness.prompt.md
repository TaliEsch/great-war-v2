# EGM orders · Stage 9 · implementation_readiness

Mode: REVIEW. One fresh independent session. Read and follow `/home/tali/egm-opencode/bundle/agents/implementation_readiness.md`. Apply `/home/tali/egm-opencode/bundle/resources/document_standards/implementation-readiness-standard.md`.

Target: `/home/tali/Tali/AI/GreatWar/twwf-wt-W30/docs/designs/orders.md` at commit `efc006e4c88c9b226268e7cd8ace4a7594c60f61` (SHA-256 `202d79e601f4b60191deec48bdb1bbaefd7399e454b645d9f6f6144675550825`). Review only the Detailed Implementation Plan, lines 75–98 inclusive (`git show` piped through `sed -n '75,98p'`). Do not read the earlier feature section. Preserve one-based line numbers. Use `git -C /home/tali/Tali/AI/GreatWar/twwf-wt-W30 show efc006e4c88c9b226268e7cd8ace4a7594c60f61:<repo-relative-path>` for the exact revision of the target and baseline; ignore later changes.

Read only these additional baseline documents at the same revision, without recursing into links or opening URLs:

* `/home/tali/Tali/AI/GreatWar/twwf-wt-W30/docs/designs/strategy.md`
* `/home/tali/Tali/AI/GreatWar/twwf-wt-W30/docs/designs/campaign-v2.md`
* `/home/tali/Tali/AI/GreatWar/twwf-wt-W30/mod/Data/luaversions/current/lua/V2/README.md`
* `/home/tali/Tali/AI/GreatWar/twwf-wt-W30/mod/Data/luaversions/current/lua/MapScripts/README.md`
* `/home/tali/Tali/AI/GreatWar/twwf-wt-W30/docs/designs/campaign-fronts.md`
* `/home/tali/Tali/AI/GreatWar/twwf-wt-W30/docs/03-code-study.md`
* `/home/tali/Tali/AI/GreatWar/twwf-wt-W30/docs/research/forts.md`
* `/home/tali/Tali/AI/GreatWar/twwf-wt-W30/docs/designs/paired-objectives.md`
* `/home/tali/Tali/AI/GreatWar/twwf-wt-W30/mod/Data/luaversions/current/lua/V2/Mechanics/README.md`
* `/home/tali/Tali/AI/GreatWar/twwf-wt-W30/BRIEF.md`
* `/home/tali/Tali/AI/GreatWar/twwf-wt-W30/OWNER-DECISIONS.md`
* `/home/tali/Tali/AI/GreatWar/twwf-wt-W30/ARCHITECTURE.md`

Check claims against the baseline using read-only git grep/show for the tracked mod/ and tools/ sources at the target revision. Distinguish proposed new files from the existing code the plan relies on. Do not consult later implementations.

Work read-only. No history, concept brief, other prompts or reports, external research, game files, private work directories, builds, launches, delegation or writes. Return the complete persona output in plain Markdown to Claude for `docs/egm/goldfish/orders/draft9_implementation_readiness.report.md`. Give precise target lines for findings. Distinguish evidence from inference; do not force findings.
