# Direct test orders · private host contract

This is a **candidate**, not launch authority. Keep the existing lead route for all
bound runs. Change both copies together, while idle,
only after the [switch checks](#switch-and-rollback). Never issue a job twice.

## Admission

Prep1 clears only Copy 1, Prep2 only Copy 2. Agree the question, independent
readers, route, checkpoint, evidence access, stop conditions and exit reserve
before staging. Pin clearance is separate from final clearance. Only Gemini
handles engine pins. Use matching verified results without duplicate checks. Respect shared settings and the exact approved staging and withdrawal procedure.
Either copy can go first. For overlap, each plan must name the other run and
allow its exact kit. Verify the actual other game, screen and supervisor,
not just a process count. Loads can overlap; no settlement or first picture
is needed for attribution. Neither seat edits settings over the other.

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
SHA-256 **H**. The prep command must be the entire
shell invocation, with no wrapper or extra punctuation. It lowers its own
priority. Never hold a CPU job's shared lock while asking for exclusive quiet.

1. Pilot: `ready N P H`. Stay in the same turn through confirmed handback.
   Read the board directly on bounded waits, not just notifications. Rotation
   is blocked from READY onwards. Do not let an old pilot inherit an order.
2. Assigned prep: `issue N P H` within 300 seconds of clearance. It checks
   READY, peer identity and capacity and writes one immutable issue receipt
   **before** publishing one addressed GO. Match both hashes, minutes and any
   fixture. Only the pilot starts the approved guarded command. Record genuine
   `LOAD_START P …` after GO within 225 seconds of its printed UTC minute.
   The launcher spends that exact order before starting a process. Only brief
   lock acquisition conflicts are retried, never a transaction or a start.
3. Use checked playback for known setup, with a human taking over unfamiliar
   steps and measurements. Report real progress during loading. There is no
   load reservation, acknowledgment, settlement command or wait for the peer.
4. Before routine exit, reserve `exit N P 1` early enough to drain. A CPU
   job in progress yields first. Only one exit may hold the reservation.
5. Monitor through physical closure and guarded restoration. Verify the runner
   proof, CLOSED, zero programs left and either no other game or the exact
   attributed peer. Post exactly `DRAINED P CLOSED programs left 0` as the
   pilot. Then `handback N P 1`. The guard needs both
   proofs. Only confirmation releases the seat. Report handback and preserve
   every receipt; finish the pilot turn only then. If the other pilot has an
   unspent reciprocal GO, verify both copies idle twice. Keep the unused order
   and its active slot for reconciliation, not as evidence of a live peer.

`WAIT` means **no permission**, even with exit status zero. For clean contention
only, observe progress and retry the identical unconfirmed request. Never repeat
an issued order, confirmed exit or start. Never infer nonpublication from
missing output. Inspect ordinary clicks that miss and correct them normally.
For genuine emergency stops the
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
  Under the same gate every CPU admission path must defer on publication
  through handback, even before the runner creates its first marker.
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
