# W27 · Verdun supply reservation · 16 Dec 2026

**Synthetic replay only.** [Decision, sources and unmet adapter contract](../designs/preparation.md). No installed mod, in-game proof, payment, strategic attack interception, native reload, calibration, AI decision or battle simulation. No live Core operation or registration. The fixture is separate from `tools/check`.

## Reproduce

From this checkout's root with the supplied read-only check environment and private 0700 `work/`. Use the ticket returned by `wait` in place of `TICKET`:

```sh
/usr/bin/node /home/tali/.local/lib/node_modules/@openchamber/web/build/bin/heavy.cjs wait 'W27 fail closed replay'
/usr/bin/node /home/tali/.local/lib/node_modules/@openchamber/web/build/bin/heavy.cjs claim TICKET -- taskset -c 0 nice -n 15 bash -ec 'umask 077; export TWWF_CHECK_ENV=/home/tali/Tali/AI/GreatWar/twwf-extended/work/checks OPENBLAS_NUM_THREADS=1; { "$TWWF_CHECK_ENV/usr/bin/lua5.1" -v; time "$TWWF_CHECK_ENV/usr/bin/lua5.1" tools/lua/preparation.lua; time tools/check; } >work/w27-review.log 2>&1'
```

Private `work/w27-review.log`: Lua 5.1.5 standalone 0.095 s, 203 synthetic starts, 41 Store restore copies, 13 invalid restores rejected. Shared gate 6.102 s, 16 mod Lua files linted, 48 Python + four guard cases, front-memory and crises replays. `work/check-report.2staWMfS/duplicates.txt` (0 duplicate lines). Counts are not independent campaign trials.

## What changed in the comparison

* Both ordered directions × starting Supply 549, 550, 600, 650, 2,000 × qualifying round-21 attack or none = **20 matched ledger pairs** against doing nothing. No other income or bills. Four below the admission floor leave the ledger unchanged. Eight with an attack are 25 Supply ahead (50 paid plus 25 discounted fee instead of 100); eight without it are 50 behind. At 600, an intermediate 100 bill instead leaves 450 vs 500 before readiness. These are counterfactuals from recorded requests with synthetic confirmations, not measured win rates or a recommended balance change.
* `tools/lua/harness.lua` loads the shared V2 libraries with fixture globals. Real `Hooks.start`, Store, Core dispatch and validators; `Hooks.receive` for opening round and ownership. All enriched advances, identities and receipts are supplied **after** the absent adapter boundary. Only local recorders for `prep_choice` and `prep_discount`. No `region`, native writes, state alias or second application. A plain-state copy is not evidence of actual signal order or serialization. Structural validation cannot authenticate a forged but internally consistent history.
* Both directions × manual/auto labels, duplicate offers, payments, advances, attacks and confirmations; reload at each phase. Missing and wrong IDs, owners, direction, attacker, role and continuity; stale but arithmetically correct debit, wrong currency, insufficient funds, generic success, late payment, cancellation, premature attack, skipped and stale rounds, either endpoint changing twice, bad request, fee, mode or battle, no receipt, unknown outcome then late success. Only exact Verdun → Metz and the mirror are skipped. Without an auto fee, a later manual attempt **cannot** claim the benefit. Same arithmetic for either strategic side; no AI-only discount or demonstrated access for AI.
* PR #16 regressions: `?`, wrong case, padded names, self edges and an unlisted distinct edge all close readiness before a subsequent valid attack with a new battle ID. A missing, unknown or mirror payment ID closes the sole offer before a valid same-round correction; advancing through round 21 cannot produce a discount.
* Next gate for lead: require attributable, isolated debit and per-order settlement plus fresh ownership and pre-fee correlation on both modes; otherwise no paid test. If proven, compare unchanged vs declined vs paid, uninterrupted vs supported reload, both starts/sides/controllers, Soldier then harder. Capture balances before choice and order, actual fee and after, any interruption, other-front control, second attack and round-22 expiry. Stop on extra credit, lost ordinary choice, AI-only treatment, unknown origin or changed ordinary battle costs. Without this evidence keep out of trial.
