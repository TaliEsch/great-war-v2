"""Shared scalar, mapping and XML checks for the offline simulator and selector."""

SEATS = ("allied", "central")


def require(ok, message):
    """Reject invalid input even when assertions are disabled."""
    if not ok:
        raise ValueError(message)


def number(x, low=0, high=1e7):
    """Return an int or float within inclusive bounds, never a boolean."""
    require(type(x) in (int, float) and low <= x <= high, f"expected number in [{low},{high}]")
    return x


def integer(x, low=0, high=10000):
    """Require a plain int within inclusive bounds."""
    require(type(x) is int, "integer required")
    return number(x, low, high)


def label(x):
    """Return a bounded, nonblank string without changing its spelling."""
    require(isinstance(x, str) and x.strip() and len(x) <= LABEL_LIMIT, "missing/invalid label")
    return x


def unique_leaves(project, stock, kind):
    """Native mods resolve by filename. Stock can repeat names internally."""
    leaves = {p.name.casefold(): p for p in stock}
    for path in project:
        other = leaves.setdefault(path.name.casefold(), path)
        require(other == path, f"{path}: ambiguous {kind} filename, also {other}")


def unique(items):
    """Build a dictionary without silently overwriting duplicate keys."""
    result = {}
    for key, val in items:
        require(key not in result, f"duplicate key {key}")
        result[key] = val
    return result


def one(node, path):
    """Find exactly one XML element at the relative path."""
    children = node.findall(path)
    require(len(children) == 1, f"expected one {path} in {node.get('Name', node.tag)}")
    return children[0]


def text(node, path="."):
    """Read the stripped, nonblank text of a unique XML element."""
    return label(one(node, path).text).strip()


LABEL_LIMIT = 200
