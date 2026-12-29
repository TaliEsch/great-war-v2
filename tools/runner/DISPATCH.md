# Direct test orders · private host contract

This is a **candidate**, not launch authority. Keep the existing lead route for all
bound runs, including P254a and P261a. Change both copies together, while idle,
only after the [switch checks](#switch-and-rollback). Never issue a job twice.

## Admission

Prep1 clears only Copy 1, Prep2 only Copy 2. Agree the question, independent
readers, route, checkpoint, evidence access, stop conditions and exit reserve
before staging. Pin clearance is separate from final clearance. Only Gemini
handles engine pins. No stage, withdrawal or settings change beside a game.
Either copy can go first. For overlap, each plan must name the other run and
allow its exact kit and ordinary settled play. Verify the actual other game,
not just a process count. The second start requires a settled field or menu,
no pending transition, and an independently attributed screen and supervisor.

The seat's prep chat keeps the proof of **final** clearance as `proof` and binds
its SHA-256 in `clearance.json`. Use a fresh, physical private directory under
`~/setup/gw-schedule/orders/<run>`; never copy a prior ticket. Keep directories
0700, regular files 0600, one link, no aliases. The exact JSON is ASCII, sorted
keys, no spaces, LF terminated, with these fields only:

- `seat` (string `1` or `2`), `run`, `proof`, integer `approved` (UTC epoch
  seconds), integer `minutes` (1–120), `pair` (other ID or empty string).
- `extra`: Copy 2 uses an empty array. Copy 1 uses four strings: absolute ZIP,
  its SHA-256, the agreed fixture option and its name (both empty if unused).
  A capture name belongs in the route and order. Never prelist it.

Give the pilot the approved exact launch command and clearance digest before
READY. Check the synthetic evidence pair independently, preserve it separately
and verify the actual evidence folder and fresh identity. A checklist, hash or
board label alone grants nothing. `seat_origin.py` checks the assigned live
Prep session and its exact running invocation, and binds the pilot service,
process ancestry, start tick and launcher. It does not authenticate arbitrary
programs against a hostile user with the same account.

## Orders and windows after the switch

Use the literal prefix `python3 -IB ~/Tali/AI/GreatWar/seat.py` followed by one
operation. Substitute only the agreed seat **N**, run **P**, lowercase clearance
SHA-256 **H** and transition number **I**. The prep command must be the entire
shell invocation, with no wrapper or extra punctuation. It lowers its own
priority. Never hold a CPU job's shared lock while asking for exclusive quiet.

1. Pilot: `ready N P H`. Stay in the same turn through confirmed handback.
   Read the board directly on bounded waits, not just notifications. Rotation
   is blocked from READY onwards. Do not let an old pilot inherit an order.
2. Assigned prep: `issue N P H` within 300 seconds of clearance. It reserves
   quiet, verifies READY and capacity and writes one immutable issue receipt
   **before** publishing one addressed GO. Match both hashes, minutes and any
   fixture. Only the pilot starts the approved guarded command. Record genuine
   `LOAD_START P …` after GO within 225 seconds of its printed UTC minute.
   The launcher spends that exact order before starting a process.
3. First usable view: put `SETTLED P 0 <actual observation>` in the phase log
   with UTC time, then post the **identical** text as the pilot's board body.
   Confirm `settled N P 0`. Only that confirmation releases quiet. Never count
   a modal, pending restart or load screen as settled.
4. Before each later load use `load N P I`, starting at 1 and advancing by one.
   Wait for confirmation **before** the action. Report and confirm `settled`
   as above with the same index. Reserve the final `exit N P I` early enough
   to drain. No check, other load or routine exit can overlap that reservation.
5. Monitor through physical closure and guarded restoration. Verify the runner
   proof, CLOSED, zero programs left and either no other game or the exact
   attributed peer. Post exactly `DRAINED P CLOSED programs left 0` as the
   pilot. Then `handback N P I` with the exit index. The guard needs both
   proofs. Only confirmation releases the seat. Report handback and preserve
   every receipt; finish the pilot turn only then.

`WAIT` means **no permission**, even with exit status zero. For clean contention
only, observe progress and retry the identical unconfirmed request. Never repeat
an issued order, a confirmed window, start, action or failed helper. On missing
or ambiguous output, halt; never assume no publication. For a live run the
[operator stop rules](../../workers/README.md#p-workers-only) override all waits:
immediate flushed STOP, no further input or pictures. No lock is needed to stop.
45 seconds reminds, 120 investigates, 225 shuts down. No synthetic observations.
A crash, expired approval or interrupted publication leaves custody blocked;
no lease times out. Escalate to the lead for separate idle reconciliation.

## Switch and rollback

- Rehearse both launch orders, contention, duplicate and stale requests, missed
  notifications, emergency stop and verified drain on inert seats. Recheck
  both pilot identities, both prep origins, CPU exclusion, refresh and addressed
  delivery. Review **all** bytes from `release_guard.render`, both session
  variants, operator guards, clearance and the private scheduler dependencies.
- Coordinator independently approves the exact rendering before PR. After
  gated squash, repeat from the clean squash and compare bytes and replay.
  Require a separate deployment decision, idle pilots, drained reservations,
  both copies STOCK, no jobs, both guides updated and both readbacks complete.
- Only Coordinator switches, under all host maintenance locks with CPU admission
  held. Preserve predecessor bytes, permissions and hashes privately. Provision
  physical gate, CPU, board and refresh locks once, never unlink them. Install
  the verified scheduler, refresh and both guard sets together. Check hashes,
  both idle inventories and refusal without a fresh order **before** release.
- Any partial failure: keep the hold, confirm both copies closed, restore the
  entire matching predecessor set under the same locks, independently recheck
  both copies and guides. Preserve tickets and board history. No fallback or
  issuer change for an existing ID, even if launch was never observed.
