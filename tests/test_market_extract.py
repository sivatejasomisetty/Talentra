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


def test_periods_use_the_two_published_combined_columns():
    text = example().replace("600 ", "100 ").replace("616.5 ↑3%", "111.5 ↑12%")
    pairs = market.industry_periods(text)
    assert pairs["Hardware"] == {"prior": 100, "current": 111.5}
    for bad in ("112 ↑12%", "111.5 ↓12%", "111.5 ↑14%"):
        with pytest.raises(ValueError):
            market.industry_periods(text.replace("111.5 ↑12%", bad, 1))


def test_published_pair_directions_and_averages():
    series = json.loads(market.OUTPUT.read_text("utf8"))
    pairs = json.loads(market.PERIOD_OUTPUT.read_text("utf8"))
    assert set(series) == set(pairs)
    assert all(p["current"] == sum(series[k][-2:]) / 2 for k, p in pairs.items())
    assert {k for k, p in pairs.items() if (p["current"] - p["prior"]) *
            (series[k][-1] - series[k][0]) < 0} == {"Banking and finance", "Automotive"}


def test_unreviewed_bytes_fail_before_opening_pdf_and_replay_does_not_write(tmp_path):
    with pytest.raises(ValueError, match="Unreviewed"):
        market.reviewed_extract(b"not a reviewed edition")
    file = tmp_path / "example.json"
    batch = {file: {"Hardware": [1, 2]}}
    assert market.publish(batch, check=False) == 1
    stamp = file.stat().st_mtime_ns
    assert market.publish(batch, check=False) == market.publish(batch, check=True) == 0
    assert file.stat().st_mtime_ns == stamp
    with pytest.raises(ValueError, match="differ"):
        market.publish({file: {"Hardware": [2, 1]}}, check=True)
    assert json.loads(file.read_bytes()) == batch[file]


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


def trend_pages():
    pages = {}
    for page, count in [(8, 28), (9, 24)]:
        rows = [f"Group {chr(65 + page)}{chr(65 + i // 26)}{chr(65 + i % 26)} "
                + "100 " * 12 + "110 112 111 ↑11%" for i in range(count)]
        pages[page] = " ".join([market.HEADER, *rows, "Annexure Industry Data", market.CITY_NOTE])
    return pages


def test_full_industry_annexure():
    rows = market.industry_trends(trend_pages())
    assert len(rows) == 52
    assert rows["Group JAA"] == {"page": 9, "values": [100] * 11 + [110, 112]}
    actual = json.loads(market.TRENDS_OUTPUT.read_text())
    for label, values in json.loads(market.OUTPUT.read_text()).items():
        assert actual[label] == {"page": 8, "values": values}
    pages = trend_pages()
    pages[9] = market.HEADER + " " + pages[9].split("% ", 1)[1]
    with pytest.raises(ValueError, match="Incomplete industry table"):
        market.industry_trends(pages)


@pytest.mark.parametrize("old,new", [
    ("Feb'26 Mar'26", "Mar'26 Feb'26"), ("Group JAA", "Group IAA"),
    ("110 112", "112"), ("111 ↑11%", "110 ↑10%"), ("↑11%", "↓11%"),
    ("↑11%", "↑10%"), ("↑11%", "↑11% extra"), ("100 ", "0 "),
])
def test_invalid_industry_annexure(old, new):
    pages = trend_pages()
    pages[9] = pages[9].replace(old, new, 1)
    with pytest.raises(ValueError):
        market.industry_trends(pages)
