"""TC-MKT. Exercise the publisher's single and combined month layout."""
import json
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import market_extract as market


def example():
    # Combined values flank the 13 monthly values. Neither belongs in the chart.
    return market.HEADER + " " + " ".join(
        f"{name} 600 " + " ".join(str(i) for i in range(100, 113)) + " 616.5 ↑3%"
        for name in market.INDUSTRIES
    )


def test_monthly_only_and_stable_order():
    out = market.extract(example())
    assert list(out) == list(market.INDUSTRIES.values())
    assert all(points == list(range(100, 113)) for points in out.values())


@pytest.mark.parametrize("edit", [
    lambda s: s.replace("Jan'26", "Jan'25"),
    lambda s: s.replace(" 111 112 ", " 111 ", 1),
    lambda s: s.replace(" 111 112 ", " 111 1 112 ", 1),
    lambda s: s.replace(" 111 112 ", " 111 -2 ", 1),
    lambda s: s.replace(" 111 112 ", " 111 0 ", 1),
    lambda s: s.replace("IT-Hardware", "Unknown"),
    lambda s: s + s,
])
def test_incomplete_or_ambiguous_release_is_rejected(edit):
    with pytest.raises(ValueError):
        market.extract(edit(example()))


def test_published_values():
    rows = json.loads(market.OUTPUT.read_text("utf8"))
    assert len(rows) == 8 and set(rows) == set(market.INDUSTRIES.values())
    assert all(len(r) == 13 and all(type(x) is int and x > 0 for x in r) for r in rows.values())
    assert rows["Software"][::12] == [3565, 3091]
    assert rows["Hardware"][::12] == [647, 489]
    assert rows["Consumer durables"][::12] == [940, 1069]
