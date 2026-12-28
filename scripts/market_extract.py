"""Extract the reviewed November 2026 JobSpeak industry series from page 8."""
import argparse
import json
from pathlib import Path
import re

OUTPUT = Path(__file__).resolve().parents[1] / "frontend/app/market.json"
HEADER = ("Industry Oct- Nov'25 Nov'25 Dec'25 Jan'26 Feb'26 Mar'26 Apr'26 May'26 Jun'26 "
          "Jul'26 Aug'26 Sep'26 Oct'26 Nov'26 Oct- Nov'26 YOY(%)")
INDUSTRIES = {
    "IT-Software/Software Services": "Software",
    "IT-Hardware & Networking": "Hardware",
    "Banking/Financial Services/Broking": "Banking and finance",
    "Consumer Durables": "Consumer durables",
    "Auto/Auto Ancillary": "Automotive",
    "Medical/Healthcare/Hospital": "Healthcare",
    "Education/Teaching/Training": "Education",
    "Hotels/Restaurants/Airlines/Travel": "Hospitality and travel",
}


def extract(text):
    page = " ".join(text.split())
    if not page.startswith(HEADER) or page.count(HEADER) != 1:
        raise ValueError("Review the report period and column order")
    rows = {}
    for source, label in INDUSTRIES.items():
        if page.count(source) != 1:
            raise ValueError(f"Expected exactly one {label} row")
        fields = page.split(source, 1)[1].split()[:16]
        if (len(fields) != 16 or not re.fullmatch(r"[↑↓][0-9]+%", fields[-1])
                or not all(re.fullmatch(r"[0-9]+(?:[.]5)?", fields[k]) for k in (0, 14))
                or not all(re.fullmatch("[1-9][0-9]*", x) for x in fields[1:14])):
            raise ValueError(f"Invalid monthly sequence for {label}")
        rows[label] = list(map(int, fields[1:14]))
    return rows


def main():
    import pymupdf
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pdf", type=Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    with pymupdf.open(args.pdf) as doc:
        rows = extract(doc[7].get_text())
    if args.check:
        if json.loads(OUTPUT.read_text("utf8")) != rows:
            raise SystemExit("Market series differs from the source report")
    else:
        tmp = OUTPUT.with_suffix(".tmp")
        tmp.write_bytes((json.dumps(rows, indent=2) + "\n").encode())
        tmp.replace(OUTPUT)
    print("Verified 8 sectors and 104 monthly index observations")


if __name__ == "__main__":
    main()
