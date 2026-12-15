# Observability and diagnosis — Brainstormer

Mode: BRAINSTORM

Persona: `egm-codebase-details`

Work in one fresh, independent session. First read the full persona at `/home/tali/egm-opencode/bundle/agents/codebase_details.md`. Follow its BRAINSTORM instructions and output format, not its later document-review mode.

**FeatureConcept:** A single-player commander tires of returning to the same ground when the best use of the next turn is always the same. Vary what competes for the commander's existing resources, starting with one optional limited order, one staff choice and one alternate reserve deployment, tested separately. Keep a change only if a difference the player can see sometimes makes them choose a different battle, commitment or stopping point without making the campaign easier by default.

Read these files in full, in order, after the persona:

1. `/home/tali/Tali/AI/GreatWar/twwf-extended/docs/egm/concepts_brief.md` — the provisional concept to challenge.
2. `/home/tali/Tali/AI/GreatWar/twwf-extended/BRIEF.md` — owner constraints and scope.
3. `/home/tali/Tali/AI/GreatWar/twwf-extended/docs/01-modding-map.md` — permission limits, documented capabilities and package inventory.
4. `/home/tali/Tali/AI/GreatWar/twwf-extended/docs/02-design-strategy.md` — evidence register, comparison survey, candidate roadmap and test plan.

Use only those readings. No other files, project history, prior conversations, memory, other prompts or reports. No network, shell, agents, edits, game content, installation, saves, profiles, Workshop access or execution. If a required reading is unavailable, return `INCOMPLETE` with the missing path; do not guess. The project is private, single-player and research-only. There is no implemented mod to inspect. Treat the candidate ranking as contestable, not an owner decision.

**Your lens:** How could a future human tester distinguish a change that failed to load, an ineligible task, an ignored offer, a duplicate effect, and a genuinely changed decision? Identify the least evidence that could discriminate between explanations, including what cannot be observed with the documented surfaces. No instrumentation work, external telemetry or requests for game logs.

Return only your independent report in plain English. Follow your persona’s required fields and any no-finding instruction. Where applicable, anchor each point to a heading or evidence ID, distinguish observation from conjecture, and explain what would change the decision. Do not manufacture findings or repeat the roadmap. No implementation or synthesis. Return the text to Claude; remain read-only. Claude saves the response verbatim as `/home/tali/Tali/AI/GreatWar/twwf-extended/docs/egm/goldfish/codebase_details.report.md` outside this reviewer session.

**Owner update (2026-12-15, overrides narrower wording above):** read also `/home/tali/Tali/AI/GreatWar/twwf-extended/OWNER-DECISIONS.md`. The owner wants a wide exploration of what's possible. Challenge the working hypothesis, and also propose bolder directions within your lens (e.g. AI behaviour, campaign events, persistent consequences, new battle types/maps, Lua systems), each with why it would fix the blandness and what it would cost. Game data files may be read for modding (owner has authorisation), but in this review use only the listed readings.
