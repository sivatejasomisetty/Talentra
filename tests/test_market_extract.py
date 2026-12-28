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


def city_pages():
    pages = {}
    i = 0
    for page, regions in market.REGIONS.items():
        lines = ["Annexure City Data", *market.CITY_HEADER]
        for region, length in regions.items():
            lines.append(region)
            for _ in range(length):
                name = "Place " + chr(65+i//26) + chr(65+i%26)
                lines.extend([name, "1000", "1100", "3000", "↑10%"])
                i += 1
        pages[page] = "\n".join([*lines, market.CITY_NOTE])
    return pages


def test_city_pairs_exclude_november_and_allow_rounding():
    pages = city_pages()
    pages[10] = pages[10].replace("1000\n1100\n3000\n↑10%", "1099\n1101\n3000\n↑0.1%", 1)
    pages[11] = pages[11].replace("1000\n1100\n3000\n↑10%", "1269\n1212\n3000\n↓5%", 1)
    rows = market.extract_cities(pages)
    assert len(rows) == 63
    assert rows["Place AA"] == dict(region="Andhra Pradesh", prior=1099, current=1101, page=10)
    assert {record["current"] for record in rows.values()} == {1100, 1101, 1212}


@pytest.mark.parametrize("old,new", [
    ("Oct-Nov'25", "Oct-Nov'24"), ("Place AB", "Place AA"), ("Assam", "Bihar"),
    ("1100\n", ""), ("1100", "0"), ("3000", "3,000"), ("1100", "3000"),
    ("↑10%", "↓10%"), ("↑10%", "↑9%"), ("↑10%", "↑10%\nUnexpected"),
    (market.CITY_NOTE, "Other period"),
])
def test_city_table_rejects_invalid_editions(old, new):
    pages = city_pages()
    pages[10] = pages[10].replace(old, new, 1)
    with pytest.raises(ValueError):
        market.extract_cities(pages)
