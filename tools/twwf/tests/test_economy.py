"""Prefix conservation checks; frozen evidence values, not reducer constants."""

import unittest
from dataclasses import replace
from xml.etree import ElementTree

from hypothesis import example, given, settings
from hypothesis import strategies as st

from tools.sim.data import synthetic
from tools.sim.paired import PRESSURE, Pool
from tools.twwf import economy, package
from tools.twwf.sim import Scenario
from tools.twwf.validation import SEATS, text

ORDER_LIMIT = 5  # P5 tooltip; AI:2391-2419.
bounded = settings(max_examples=64, derandomize=True, database=None, deadline=None)
transactions = st.lists(st.sampled_from(("buy", "attack", "tick")), min_size=1, max_size=50)
prices = {"a": 0, "b": 1, "c": 2, "d": 3, "e": 4, "f": 5}
research = st.lists(st.sampled_from(("tick", "grant", *prices)), min_size=1, max_size=60)


class EconomyTest(unittest.TestCase):
    @bounded
    @given(
        gold=st.integers(0, 6000),
        supply=st.integers(0, 500),
        rate=st.sampled_from((3, 4)),
        actions=transactions,
    )
    @example(500, 100, 4, ["attack", "attack", "buy", "buy", "attack", "attack", "attack"])
    @example(3000, 99, 3, ["attack", *["buy"] * 6, "tick", "buy", "buy"])
    @example(499, 0, 3, ["buy", "attack"])
    def test_stock_costs_and_exhaustion(self, gold, supply, rate, actions):
        # Independent order capacity from opening cash and purchases this turn.
        accounts = dict.fromkeys((True, False), economy.Account(gold, supply, 1))
        purchases = attacks = used = turns = 0
        available = supply
        for action in actions:
            if action == "buy":
                if purchases < gold // 500 and used < ORDER_LIMIT:
                    purchases += 1
                    used += 1
                accounts = {role: account.convert(human=role, tenths=rate) for role, account in accounts.items()}
            elif action == "attack":
                attacks = min(attacks + 1, available // 100)
                accounts = {role: a.attack() for role, a in accounts.items()}
            else:
                turns += 1
                used = 0
                accounts = {role: a.advance() for role, a in accounts.items()}
            available = supply + purchases * {3: 150, 4: 200}[rate]
            self.assertEqual(accounts[True], accounts[False])
            actual = accounts[True]
            self.assertGreaterEqual(actual.supply, 0)
            self.assertEqual(actual.supply + 100 * attacks, available)
            self.assertEqual(actual.gold + 500 * purchases, gold)
            self.assertEqual(actual.orders + used, ORDER_LIMIT)
            self.assertEqual(actual.research, 1 + turns)

    def test_pilot_is_not_a_parity_control(self):
        # P5 (one May 1916 Allied order) vs stock declarations, not a P6 receipt.
        root = ElementTree.parse(package.ROOT / "mod" / package.SUPPLY).getroot()
        lot = int(text(root, "GameConstantsClass/StrategicPurchaseSupplyCostResources"))
        opening = economy.Account(6000, 2000, 1)
        player = opening.convert(human=True, tenths=4, player_lot=lot)
        ai = opening.convert(human=False, tenths=4, player_lot=lot)
        self.assertEqual(player, economy.Account(5000, 2400, 1, 4))
        self.assertEqual(ai, economy.Account(5500, 2200, 1, 4))
        self.assertEqual(ai, opening.convert(human=True, tenths=4))
        short = replace(opening, gold=999)
        self.assertEqual(short.convert(human=True, tenths=4, player_lot=lot), short)
        self.assertEqual(short.convert(human=False, tenths=4, player_lot=lot), economy.Account(499, 2200, 1, 4))

    @bounded
    @given(start=st.sampled_from((1, 3)), actions=research)
    @example(1, ["a", "a", "b", "c", "grant", "grant", "tick", "c", "c", "tick"])
    @example(3, ["tick"] * 20 + ["grant", "grant", *prices] + ["tick", "grant"] * 19)
    def test_research_receipts(self, start, actions):
        account = economy.Account(0, 0, start)
        learned = set()
        earned = start
        for n, event in enumerate(actions, 1):
            spent = sum(prices[tech] for tech in learned)
            if event == "tick":
                account = account.advance()
            elif event == "grant":
                account = account.grant()
            else:
                if spent + prices[event] <= earned:
                    learned.add(event)
                account = account.unlock(event, prices[event])
            prefix = actions[:n]
            earned = start + prefix.count("tick")
            if "grant" in prefix:
                earned += 1 + prefix[prefix.index("grant") :].count("tick")
            self.assertEqual((account.gold, account.supply), (0, 0))
            self.assertEqual(account.unlocked, learned)
            self.assertEqual(account.science, "grant" in prefix)
            self.assertGreaterEqual(account.research, 0)
            self.assertEqual(account.research + sum(prices[t] for t in learned), earned)

    @staticmethod
    def capture_case():
        return Scenario(
            {"allied": "AB", "central": "XY"},
            dict(zip("abcdef", ("allied",) * 3 + ("central",) * 3, strict=True)),
            {"a": "A", "b": "A", "c": "B", "d": "X", "e": "Y"},
            {},
            lambda path, goal: (path, goal),
        )

    @bounded
    @given(
        stocks=st.lists(st.integers(0, 1200), min_size=6, max_size=6),
        losses=st.lists(st.sampled_from((None, "A", "B", "X", "Y")), max_size=24),
    )
    @example([10, 20, 30, 40, 50, 60], ["A", "A", None, "Y", None, "B", "X"])
    def test_capture_moves_local_stock_only(self, stocks, losses):
        # Each state is relative to launch, not a stack of cumulative losses.
        case = self.capture_case()
        depots = dict(zip("abcdef", stocks, strict=True))
        a, b, c, d, e, _ = stocks
        net = {None: 0, "A": -a - b, "B": -c, "X": d, "Y": e}
        accounts = {
            "allied": economy.Account(780, 500, 3),
            "central": economy.Account(0, 1, 1),
        }
        for lost in (None, *losses, None):
            before = accounts.copy()
            accounts = economy.holdings(accounts, case, depots, lost)
            allied = a + b + c + net[lost]
            self.assertEqual(accounts["allied"], replace(before["allied"], local=allied))
            self.assertEqual(
                accounts["central"],
                replace(before["central"], local=sum(stocks) - allied),
            )
            # Recapture must not restore spent national resources or repeat grants.
            self.assertEqual(accounts["central"].attack(), accounts["central"])
            accounts["allied"] = accounts["allied"].attack()
            accounts["central"] = accounts["central"].grant()
            self.assertEqual(accounts["allied"].supply, max(0, before["allied"].supply - 100))
            self.assertEqual(accounts["allied"].local, allied)
            self.assertEqual(accounts["central"].local, sum(stocks) - allied)
            self.assertEqual(accounts["central"].research, 2)

    def test_invalid_holdings(self):
        case = self.capture_case()
        accounts = dict.fromkeys(SEATS, economy.Account(0, 0, 1))
        depots = dict.fromkeys(case.exits, 10)
        with self.assertRaises(ValueError):
            economy.holdings(accounts, case, {**depots, "f": -1})
        with self.assertRaises(ValueError):
            economy.holdings(accounts, case, {"a": 10})
        with self.assertRaises(ValueError):
            economy.holdings(accounts, case, depots, "Z")
        with self.assertRaises(ValueError):
            economy.holdings({"allied": accounts["allied"]}, case, depots)
        with self.assertRaises(ValueError):
            economy.holdings({**accounts, "central": None}, case, depots)

    def test_invalid_receipts(self):
        account = economy.Account(0, 0, 1)
        for rate in (2, 5):
            with self.assertRaises(ValueError):
                account.convert(human=True, tenths=rate)
        with self.assertRaises(ValueError):
            account.convert(human=1, tenths=3)
        with self.assertRaises(ValueError):
            replace(account, science=0)
        for tech in ("", "  ", 1):
            with self.assertRaises(ValueError):
                account.unlock(tech, 1)
            with self.assertRaises(ValueError):
                replace(account, unlocked=frozenset({tech}))
        with self.assertRaises(ValueError):
            account.unlock("a", 6)
        for invalid in (-1, 6, True, 1.5):
            with self.assertRaises(ValueError):
                replace(account, orders=invalid)
        for invalid in (-1, True, 1.5):
            with self.assertRaises(ValueError):
                replace(account, supply=invalid)
            with self.assertRaises(ValueError):
                account.unlock("a", invalid)
            with self.assertRaises(ValueError):
                account.convert(human=True, tenths=3, player_lot=invalid)

    @bounded
    @given(
        seat=st.sampled_from(SEATS),
        price=st.integers(1, 20),
        setup=st.integers(0, 12),
        orders=st.lists(st.integers(0, 3), min_size=2, max_size=8),
    )
    def test_paired_reserve_is_charged_once(self, seat, price, setup, orders):
        unit = replace(synthetic().units[seat], price=price, setup=setup)
        budget = 8 * setup + 2 * price
        for human in (True, False):
            opening = PRESSURE["concentrated"]
            with self.assertRaisesRegex(ValueError, "insufficient supply"):
                Pool(unit, seat, human, opening, budget - 1, "offset", 0)
            pool = Pool(unit, seat, human, opening, budget, "offset", 0)
            pool.send(orders[0], 5)
            receipt = pool.ledger()
            self.assertEqual(receipt["supply"], budget)
            for turn, point in enumerate(orders[1:], 2):
                with self.assertRaisesRegex(ValueError, "reserve already spent"):
                    pool.send(point, 5 * turn)
                self.assertEqual(pool.ledger(), receipt)
