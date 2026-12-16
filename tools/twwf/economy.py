"""Offline settlement assumptions, not AI policy, engine receipts or a campaign.

See docs/designs/{upkeep,preparation}.md (GC 210/11248, AI 2391-2419,
Players and Factory Construction I), docs/tests/preparation.md (P5 only),
and docs/research/scale-parity.md (stock points, prices and Science Grants).
No unrelated income, caps on balances, difficulty modifiers or free unlocks.
"""

from dataclasses import dataclass, replace

from .sim import Scenario, group
from .validation import SEATS, integer, label, require

STOCK_LOT = 500
ATTACK = 100
ORDERS = 5


@dataclass(frozen=True)
class Account:
    """One seat. Start with 3 RP (1914) or 1 (1916); refusals return self."""

    gold: int
    supply: int
    research: int
    orders: int = ORDERS
    science: bool = False
    unlocked: frozenset[str] = frozenset()
    local: int = 0

    def __post_init__(self):
        for amount in (self.gold, self.supply, self.research, self.local):
            require(type(amount) is int and amount >= 0, "invalid balance")
        integer(self.orders, 0, ORDERS)
        require(type(self.science) is bool, "invalid grant")
        require(isinstance(self.unlocked, frozenset), "expected frozen tech IDs")
        for tech in self.unlocked:
            label(tech)

    def convert(self, *, human: bool, tenths: int, player_lot: int = STOCK_LOT):
        """Model a paid order, not the AI's decision or its unchecked cache.

        Only the player reads the override. Use 0.3 or 0.4 and AI half-up
        rounding; assume both seats share the five-order allowance per tick.
        """
        require(type(human) is bool, "invalid role")
        integer(tenths, 3, 4)
        integer(player_lot, 1)
        cost = player_lot if human else STOCK_LOT
        if not self.orders or self.gold < cost:
            return self
        credit = (cost * tenths + 5) // 10
        return replace(
            self,
            gold=self.gold - cost,
            supply=self.supply + credit,
            orders=self.orders - 1,
        )

    def attack(self):
        """Only a paid attack spends national Supply; not a planning gate."""
        if self.supply < ATTACK:
            return self
        return replace(self, supply=self.supply - ATTACK)

    def advance(self):
        """One elapsed earning interval, not a possibly repeated callback."""
        return replace(self, research=self.research + 1 + self.science, orders=ORDERS)

    def grant(self):
        """One Science Grants receipt per seat; bonus starts at the next tick."""
        if self.science:
            return self
        return replace(self, research=self.research + 1, science=True)

    def unlock(self, tech: str, cost: int):
        """Caller supplies an otherwise eligible node at its stock price."""
        label(tech)
        integer(cost, 0, 5)
        if tech in self.unlocked or self.research < cost:
            return self
        return replace(self, research=self.research - cost, unlocked=self.unlocked | {tech})


def holdings(
    accounts: dict[str, Account],
    case: Scenario,
    stocks: dict[str, int],
    lost: str | None = None,
) -> dict[str, Account]:
    """Project one-loss ownership; None restores opening control, not old funds.

    Stress assumption only: each exit carries a fixed local stock, not pipeline
    capacity or national credit. No evidence of native stock transfer (P7).
    Rebuild from the full snapshot, never pay out per capture notification.
    """
    require(accounts.keys() == case.seats.keys() == set(SEATS), "expected both seats")
    require(all(isinstance(account, Account) for account in accounts.values()), "expected Account for each seat")
    require(stocks.keys() == case.exits.keys(), "expected stock for each exit")
    owners = case.starts(lost)
    return {
        side: replace(account, local=sum(integer(stocks[key]) for key in group(owners, side)))
        for side, account in accounts.items()
    }
