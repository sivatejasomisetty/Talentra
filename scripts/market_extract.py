"""Extract the reviewed November 2026 JobSpeak tables on pages 8, 10 and 11."""
import argparse
import json
from pathlib import Path
import re

OUTPUT = Path(__file__).resolve().parents[1] / "frontend/app/market.json"
CITY_OUTPUT = OUTPUT.with_name("cities.json")
CITY_HEADER = ["State", "City", "Oct-Nov'25", "Oct-Nov'26", "Nov'26", "YOY(%)"]
CITY_NOTE = "*All YoY figures compare Oct-Nov 2026 with Oct-Nov 2025"
# Reviewed region headings and row counts. Preserve the PDF's grouping,
# including multi-city areas, even if a shorter name appears in the selector.
REGIONS = {
    10: {"Andhra Pradesh": 3, "Assam": 1, "Bihar": 1, "Chandigarh (UT)": 1,
         "Chhattisgarh": 1, "Dadra & Nagar Haveli (UT)": 1, "Delhi (NCR)": 1,
         "Gujarat": 7, "Jammu & Kashmir": 1, "Jharkhand": 2, "Karnataka": 4,
         "Kerala": 5, "Madhya Pradesh": 4},
    11: {"Maharashtra": 6, "Odisha": 1, "Puducherry (UT)": 1, "Punjab": 2,
         "Rajastan": 4, "Tamil Nadu": 6, "Telangana": 1, "Uttar Pradesh": 6,
         "Uttarakhand": 2, "West Bengal": 2},
}
DISPLAY = {
    "Bangalore/Bengaluru": "Bengaluru", "Calicut/Kozhikode": "Kozhikode",
    "Cannanore/Kannur": "Kannur", "Allahabad/Prayagraj": "Prayagraj",
    "Mysore/Mysuru": "Mysuru", "Trivandrum/Thiruvananthapuram": "Thiruvananthapuram",
    "Nasik/Nashik": "Nashik", "Pondicherry/Puducherry": "Puducherry",
    "Kochi/Cochin": "Kochi", "Kollam/Quilon": "Kollam", "Mangaluru/Mangalore": "Mangaluru",
    "Visakhapatnam/Vizag": "Visakhapatnam", "Vadodara/Baroda": "Vadodara",
    "Tiruchirapalli/Trichy": "Tiruchirappalli", "Varanasi/Benaras": "Varanasi",
    "Hyderabad/Secunderabad": "Hyderabad / Secunderabad",
}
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


def extract_cities(pages):
    result = {}
    for page, regions in REGIONS.items():
        lines = [line.strip() for line in pages[page].splitlines() if line.strip()]
        if lines.count("Annexure City Data") != 1 or lines[-1] != CITY_NOTE:
            raise ValueError("Review city source and period")
        lines.remove("Annexure City Data")
        if lines[:6] != CITY_HEADER:
            raise ValueError("Review city column order")
        i = 6
        for region, length in regions.items():
            if lines[i:i+1] != [region]:
                raise ValueError(f"Unexpected region or row count before {region}")
            i += 1
            for _ in range(length):
                fields = lines[i:i+5]
                i += 5
                if (len(fields) != 5 or not re.fullmatch(r"[A-Za-z][A-Za-z /&]+", fields[0])
                        or not all(re.fullmatch(r"[1-9][0-9]*", x) for x in fields[1:4])
                        or not re.fullmatch(r"[↑↓][0-9]+(?:\.[0-9])?%", fields[4])):
                    raise ValueError(f"Invalid city row in {region}")
                raw, prior, current, _, published = fields
                # The single November observation is ineligible for this comparison.
                delta = 100 * (int(current) - int(prior)) / int(prior)
                signed = float(published[1:-1]) * (1 if published[0] == "↑" else -1)
                tolerance = 0.05 if "." in published else 0.5
                # Index levels and the publisher's change are displayed at different
                # precision. Require their rounding intervals to overlap.
                low = 100 * ((int(current) - 0.5) / (int(prior) + 0.5) - 1)
                high = 100 * ((int(current) + 0.5) / (int(prior) - 0.5) - 1)
                if delta * signed <= 0 or high < signed - tolerance or low > signed + tolerance:
                    raise ValueError(f"City change does not reconcile in {region}")
                name = DISPLAY.get(raw, raw)
                if name in result:
                    raise ValueError(f"Duplicate city in {region}")
                result[name] = dict(region="Rajasthan" if region == "Rajastan" else region,
                                    prior=int(prior), current=int(current), page=page)
        if i != len(lines)-1:
            raise ValueError("Unexpected additional city rows")
    return dict(sorted(result.items()))


def main():
    import pymupdf
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pdf", type=Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    with pymupdf.open(args.pdf) as doc:
        rows = extract(doc[7].get_text())
        cities = extract_cities({page: doc[page-1].get_text() for page in REGIONS})
    for target, series in ((OUTPUT, rows), (CITY_OUTPUT, cities)):
        if args.check:
            if json.loads(target.read_text("utf8")) != series:
                raise SystemExit(f"{target.name} differs from the source report")
        else:
            tmp = target.with_suffix(".tmp")
            tmp.write_bytes((json.dumps(series, indent=2) + "\n").encode())
            tmp.replace(target)
    print(f"Verified 8 sectors, 104 monthly observations and {len(cities)} location pairs")


if __name__ == "__main__":
    main()
