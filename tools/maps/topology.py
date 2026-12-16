"""Static, two-seat corridor screen. Nothing here estimates a win probability."""

from collections import Counter
from dataclasses import dataclass
from heapq import heappop, heappush
from itertools import pairwise
from math import dist, isfinite

NUMBER_LIMIT = 1e9
NODE_LIMIT = 2000
GOAL_LIMIT = 32
PAIR_SIZE = 2
MIN_COST = 1e-6
WORK_LIMIT = 2_000_000


SIDES = ("allied", "central")
LAYERS = ("geometry", "movement", "height", "cover", "visible", "artillery")
LIMITS = {"bypass_multiple": 1.35, "minimum_symmetry": 0.8, "fraction_gap": 0.25}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def text(s):
    require(isinstance(s, str) and s.strip(), f"expected nonempty string, got {s!r}")
    return s


def number(x):
    require(
        type(x) in (float, int) and isfinite(x) and abs(x) <= NUMBER_LIMIT,
        f"expected finite number within +/-1e9, got {x!r}",
    )
    return x


def fields(obj, required, optional=()):
    require(isinstance(obj, dict), "expected object")
    missing = set(required) - obj.keys()
    extra = obj.keys() - set(required) - set(optional)
    require(not missing and not extra, f"missing: {sorted(missing)}; unexpected: {sorted(extra)}")


def array(xs):
    require(isinstance(xs, list), "expected array")
    return xs


def validate(data):
    fields(data, ("version", "name", "units", "nodes", "edges"), ("notes", "sources", "scope", "provenance", "pairs"))
    require(type(data["version"]) is int and data["version"] == 1, "need version 1")
    text(data["name"])
    text(data["units"])
    require(isinstance(data.get("notes", ""), str), "notes must be a string")
    for source in array(data.get("sources", [])):
        text(source)
    require(data.get("scope", "partial") in ("partial", "surveyed", "synthetic"), "bad scope")
    prov = data.get("provenance", {})
    fields(prov, (), LAYERS)
    for source in prov.values():
        text(source)
    nodes, xy, goals = {}, {}, {}
    starts = {side: [] for side in SIDES}
    for n in array(data["nodes"]):
        fields(n, ("id", "x", "y"), ("spawn", "objective", "height", "cover", "visible", "artillery"))
        i = text(n["id"])
        require(i not in nodes, f"duplicate node {i}")
        nodes[i] = n
        xy[i] = number(n["x"]), number(n["y"])
        if "spawn" in n:
            require(n["spawn"] in SIDES, f"unknown side on {i}")
            starts[n["spawn"]].append(i)
        if "objective" in n:
            goal = text(n["objective"])
            require(goal not in goals, f"duplicate objective {goal}")
            goals[goal] = i
        if "height" in n:
            number(n["height"])
        if "cover" in n:
            require(0 <= number(n["cover"]) <= 1, f"cover outside [0,1] on {i}")
        for key in ("visible", "artillery"):
            if key in n:
                fields(n[key], (), SIDES)
                require(all(type(b) is bool for b in n[key].values()), f"expected booleans on {i}")
    require(0 < len(nodes) <= NODE_LIMIT and len(goals) <= GOAL_LIMIT, "need 1..2000 nodes, <=32 objectives")
    pairs = {g: g for g in goals}
    for pair in array(data.get("pairs", [])):
        require(len(array(pair)) == PAIR_SIZE, "expected pair of objective IDs")
        a, b = map(text, pair)
        require(a != b and pairs.get(a) == a and pairs.get(b) == b, "bad or overlapping pair")
        pairs[a], pairs[b] = b, a
    adj = {i: {} for i in nodes}
    for edge in array(data["edges"]):
        fields(edge, ("a", "b"), ("cost",))
        a, b = text(edge["a"]), text(edge["b"])
        require(a in nodes and b in nodes and a != b and b not in adj[a], f"bad endpoints or duplicate edge {a}-{b}")
        cost = number(edge.get("cost", dist(xy[a], xy[b])))
        require(cost >= MIN_COST, f"nonpositive or unsupported tiny cost {a}-{b}")
        adj[a][b] = adj[b][a] = cost
    return nodes, xy, starts, goals, pairs, adj


def shortest(adj, starts, target=None, omit=(), omit_edges=()):
    """Multi-source Dijkstra. Positive costs, ties stable by node ID."""
    costs, previous, queue = {}, {}, []
    for s in starts:
        if s not in omit:
            costs[s] = 0
            heappush(queue, (0, s))
    while queue:
        cost, a = heappop(queue)
        if cost != costs[a]:
            continue
        if a == target:
            break
        for b, weight in adj[a].items():
            if b in omit or (a, b) in omit_edges or (b, a) in omit_edges:
                continue
            total = cost + weight
            if total < costs.get(b, float("inf")):
                costs[b] = total
                previous[b] = a
                heappush(queue, (total, b))
    return costs, previous


def path_to(previous, end):
    path = [end]
    while path[-1] in previous:
        path.append(previous[path[-1]])
    return path[::-1]


def describe(nodes, xy, path, cost, side):
    """Average at edge endpoints weighted by drawn length; don't fill holes."""
    lengths = [dist(xy[a], xy[b]) for a, b in pairwise(path)]
    length = sum(lengths)

    def average(layer, seat=None):
        values = [nodes[i].get(layer) if not seat else nodes[i].get(layer, {}).get(seat) for i in path]
        if None in values:
            return None
        if not length:
            return values[0] if len(path) == 1 else None
        return sum(w * (a + b) / 2 for w, a, b in zip(lengths, values, values[1:], strict=False)) / length

    heights = [nodes[i].get("height") for i in path]
    ascent = descent = None
    if None not in heights:
        deltas = [b - a for a, b in pairwise(heights)]
        ascent = sum(max(0, d) for d in deltas)
        descent = sum(max(0, -d) for d in deltas)
    other = SIDES[1 - SIDES.index(side)]
    return dict(
        path=path,
        cost=cost,
        drawn_length=length,
        ascent=ascent,
        descent=descent,
        mean_height=average("height"),
        cover=average("cover"),
        own_visible=average("visible", side),
        enemy_visible=average("visible", other),
        own_artillery=average("artillery", side),
        enemy_artillery=average("artillery", other),
    )


def preference(best, bypass):
    """Pareto warning on observed costs and masks; no conversion into a common score."""
    higher = ("cover", "own_visible", "own_artillery")
    lower = ("cost", "enemy_visible", "enemy_artillery")
    directions = []
    for key in higher + lower:
        a, b = best[key], bypass[key]
        if None in (a, b):
            return None
        if a != b:
            directions.append((a > b) == (key in higher))
    if not directions:
        return "tie"
    if all(directions):
        return "best"
    if not any(directions):
        return "bypass"
    return "tradeoff"


@dataclass(frozen=True, slots=True)
class RouteQuery:
    starts: list
    side: str
    goal: str
    tree: tuple


def approach(nodes, xy, adj, *args, **kwargs):
    query = RouteQuery(*args, **kwargs)
    costs, prev = query.tree
    if query.goal not in costs:
        return {"reachable": False, "cost": None}
    path = path_to(prev, query.goal)
    cost = costs[query.goal]
    best = describe(nodes, xy, path, cost, query.side)
    best.update(reachable=True, bypass=None, chokes=[], detours=[])
    if not cost:
        best["choice"] = "already_at_goal"
        return best
    edges = set(pairwise(path))
    # A different source is fine. Forbid all interior nodes AND edges, including
    # the direct one-hop case. This is relative to the chosen shortest path.
    alt, prev = shortest(adj, query.starts, query.goal, set(path[1:-1]), edges)
    limit = LIMITS["bypass_multiple"] * cost
    if query.goal in alt:
        best["bypass"] = describe(nodes, xy, path_to(prev, query.goal), alt[query.goal], query.side)
        best["bypass"]["multiple"] = alt[query.goal] / cost
        best["profile_preference"] = preference(best, best["bypass"])
        if alt[query.goal] <= limit:
            best["choice"] = "viable_bypass"
            return best  # also witnesses a cheap detour for every single deletion

    # Every compulsory edge or interior vertex is on this path. Test each
    # separately: no disjoint bypass need not mean any one point is essential.
    def check(item, **kwargs):
        replacement = shortest(adj, query.starts, query.goal, **kwargs)[0].get(query.goal)
        if replacement is None:
            best["chokes"].append(item)
        elif replacement > limit:
            best["detours"].append(dict(**item, replacement_cost=replacement))

    for i in path[1:-1]:
        check({"node": i}, omit=(i,))
    for edge in pairwise(path):
        check({"edge": list(edge)}, omit_edges=(edge,))
    best["choice"] = "forced" if best["chokes"] else "dominant" if best["detours"] else "no_cheap_disjoint_bypass"
    return best


def point_data(node):
    result = {k: node.get(k) for k in ("id", "x", "y", "height", "cover")}
    for layer in ("visible", "artillery"):
        result[layer] = {s: node.get(layer, {}).get(s) for s in SIDES}
    return result


def compare(a, b):
    if not (a["reachable"] and b["reachable"]):
        return {"symmetry": None}
    lo, hi = sorted((a["cost"], b["cost"]))
    result = {
        "symmetry": lo / hi if hi else 1.0,
        "choice_gap": (a["choice"] == "viable_bypass") != (b["choice"] == "viable_bypass"),
    }
    for k in (
        "cost",
        "ascent",
        "mean_height",
        "cover",
        "own_visible",
        "enemy_visible",
        "own_artillery",
        "enemy_artillery",
    ):
        result[k + "_delta"] = None if None in (a[k], b[k]) else a[k] - b[k]
    return result


def gate(blockers, missing, warnings):
    return {
        "status": "blocked" if blockers else "incomplete" if missing else "review" if warnings else "screened",
        "blockers": blockers,
        "missing": sorted(set(missing)),
        "warnings": warnings,
        "balance": "unverified",
    }


def check_scope(data, units, scope, expected, missing):
    if expected is not None:
        require(units == expected, "coordinate unit mismatch")
    if units not in ("game", "synthetic"):
        missing.append("supported_scale")
    if scope == "synthetic" and units == "game":
        missing.append("non_synthetic_survey")
    if scope == "surveyed":
        require(units == "game", "surveyed requires game units")
    if scope == "partial":
        missing.append("complete_survey")
    for layer in LAYERS:
        if layer not in data.get("provenance", {}):
            missing.append("source:" + layer)


def layer_holes(nodes):
    holes = {}
    for key in LAYERS[2:]:
        for seat in SIDES if key in ("visible", "artillery") else [None]:
            absent = [i for i, n in nodes.items() if key not in n or (seat and seat not in n[key])]
            if absent:
                holes[key + (":" + seat if seat else "")] = sorted(absent)
    return holes


def compare_routes(routes, pairs, points, warnings):
    comparisons, scores = [], []
    for name, sides in routes.items():
        other = pairs[name]
        row = compare(sides["allied"], routes[other]["central"])
        for key in ("visible", "artillery"):
            a, b = points[name][key]["allied"], points[other][key]["central"]
            if None not in (a, b) and a != b:
                warnings.append(f"objective_{key}_gap:{name}:{other}")
        comparisons.append(dict(allied=name, central=other, **row))
        if row["symmetry"] is None:
            continue
        scores.append(row["symmetry"])
        if row["symmetry"] < LIMITS["minimum_symmetry"]:
            warnings.append(f"cost_gap:{name}:{other}")
        if row["choice_gap"]:
            warnings.append(f"choice_gap:{name}:{other}")
        for key in ("cover", "own_visible", "enemy_visible", "own_artillery", "enemy_artillery"):
            gap = row[key + "_delta"]
            if gap is not None and abs(gap) > LIMITS["fraction_gap"]:
                warnings.append(f"{key}_gap:{name}:{other}")
    symmetry = sum(scores) / len(scores) if scores and len(scores) == len(routes) else None
    return comparisons, symmetry


def check_route(r, label, scope, counts, issues):
    blockers, missing, warnings = issues
    if r["reachable"] and None in r["spawn_costs"].values():
        warnings.append("disconnected_exit:" + label)
    if not r["reachable"]:
        # An omitted corridor on an unfinished survey isn't proof of a cut.
        if scope == "partial":
            r["reachable"] = None
            missing.append("unconfirmed_path:" + label)
        else:
            blockers.append("unreachable:" + label)
    else:
        counts.update(x["node"] for x in r["chokes"] if "node" in x)
        if r["choice"] != "viable_bypass":
            warnings.append(r["choice"] + ":" + label)
        elif r["profile_preference"] in ("best", "bypass"):
            warnings.append("profile_dominance:" + label)


def analyse(data, expected=None, gaps=()):
    nodes, xy, starts, goals, pairs, adj = validate(data)
    missing, warnings, blockers = list(gaps), [], []
    scope = data.get("scope", "partial")
    units = data["units"]
    check_scope(data, units, scope, expected, missing)
    holes = layer_holes(nodes)
    missing.extend(holes)
    if scope == "partial" and not data["edges"]:
        missing.append("movement_edges")
    if not goals:
        missing.append("objectives")
    for side in SIDES:
        if not starts[side]:
            missing.append("spawn:" + side)
    if len(set(xy.values())) != len(nodes):
        warnings.append("coincident_nodes")
    isolated = sorted(i for i in nodes if not adj[i])
    trees = {s: shortest(adj, starts[s]) for s in SIDES}
    inaccessible = sorted(nodes.keys() - trees["allied"][0].keys() - trees["central"][0].keys())
    if isolated:
        warnings.append("isolated_nodes")
    if inaccessible:
        warnings.append("unserved_component")
    # Cap worst-case repeated Dijkstra work for a corridor, not pixel, graph.
    steps = sum(len(path_to(t[1], end)) for t in trees.values() for end in goals.values())
    require(
        steps * (len(nodes) + 2 * len(data["edges"])) <= WORK_LIMIT,
        "replacement budget exceeded: reduce to surveyed corridors",
    )
    issues = (blockers, missing, warnings)
    routes, counts = {}, Counter()
    points = {name: point_data(nodes[i]) for name, i in goals.items()}
    for name, goal in sorted(goals.items()):
        routes[name] = {}
        to_goal = shortest(adj, [goal])[0]
        for side in SIDES:
            if not starts[side]:
                routes[name][side] = {"reachable": None, "cost": None}
                continue
            r = approach(nodes, xy, adj, starts[side], side, goal, trees[side])
            routes[name][side] = r
            label = f"{side}:{name}"
            r["spawn_costs"] = {i: to_goal.get(i) for i in starts[side]}
            check_route(r, label, scope, counts, issues)
    comparisons, symmetry = compare_routes(routes, pairs, points, warnings)
    return dict(
        version=1,
        name=data["name"],
        units=units,
        scope=scope,
        sources=data.get("sources", []),
        notes=data.get("notes"),
        provenance=data.get("provenance", {}),
        thresholds=LIMITS,
        nodes=len(nodes),
        edges=len(data["edges"]),
        starts=starts,
        isolated=isolated,
        objective_points=points,
        inaccessible=inaccessible,
        layer_holes=holes,
        objectives=routes,
        comparisons=comparisons,
        movement_symmetry=symmetry,
        choke_node_uses=dict(counts),
        gate=gate(blockers, missing, warnings),
    )


def projection(report):
    require(report.get("objectives") and all(report["starts"].values()), "W1 needs both seats and goals")
    require(report["units"] in ("game", "synthetic"), "unsupported scale for projection")
    require(
        all(seat["reachable"] is not None for r in report["objectives"].values() for seat in r.values()),
        "W1 cannot encode unknown paths as unreachable",
    )
    return dict(
        version=1,
        units=report["units"],
        objectives=[
            dict(id=name, allied_cost=r["allied"]["cost"], central_cost=r["central"]["cost"])
            for name, r in report["objectives"].items()
        ],
    )
