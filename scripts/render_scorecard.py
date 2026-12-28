"""Print the generated team review with Python-Markdown and backend Playwright."""
from pathlib import Path
import re
import subprocess
import tempfile

import markdown

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "docs/presentation/Talentra-review.pdf"


def sections(file):
    text = (ROOT / "docs" / file).read_text(encoding="utf8")
    # Local Markdown references remain navigable in the source documents.
    text = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", text)
    return re.split(r"(?m)(?=^## )", text)


def render():
    score, results, phases, method, inventory, signoff = sections("scorecard.md")
    intro, steps, owners, partners, example = sections("stakeholders.md")
    score = score.split("Stakeholder guide")[0]
    # Local links are omitted in print. Keep evidence pointers in the two
    # source documents and use the page width for each decision and risk.
    owners = re.sub(r"\| (Evidence|Review|---) \|$", "|", owners, flags=re.M)
    sheets = [
        ("Benchmark", score + results),
        ("Docket review", phases + inventory),
        ("Decision process", method + signoff + "\n" + example),
        ("Stakeholder analysis", intro + steps + partners),
        ("Access review", owners),
    ]
    style = """
    @page {size:A4; margin:0}
    * {box-sizing:border-box}
    body {margin:0; color:#211f1d; font:10.6pt/1.43 Arial; print-color-adjust:exact}
    article {width:210mm;height:296.8mm; padding:13mm 15mm 17mm; break-after:page;position:relative}
    article:last-child {break-after:auto}
    header, footer {display:flex;align-items:baseline;justify-content:space-between;
       font:9pt Consolas,monospace;letter-spacing:.04em}
    header {border-bottom:1px solid #8b867c;padding-bottom:3mm;margin-bottom:6mm}
    header strong {font: bold 17pt Arial;letter-spacing:-.05em}
    header strong:first-letter {color:#fa5426}
    footer {border-top:1px solid #b7b3a9;padding-top:3mm;position:absolute;bottom:9mm;left:15mm;right:15mm}
    h1,h2 {font:normal 20pt/1.08 Georgia;letter-spacing:-.04em;margin:5mm 0 3mm}
    h1, main>h2:first-child {font-size:30pt}
    h1+p {background:#eeecfa;border-left:3px solid #5146cf;padding:3mm 4mm}
    p,ol {margin:2.5mm 0 3.5mm}
    ol {padding-left:5mm}
    li {margin-bottom:2mm}
    li::marker, strong {color:#4037ad}
    table {border-collapse:collapse;width:100%;font:9.3pt/1.27 Arial}
    th,td {text-align:left;padding:2.1mm 1.8mm;vertical-align:top;border-bottom:1px solid #ddd9d0}
    th {background:#eeecfa;color:#4037ad}
    td:first-child {font-weight:bold}
    tr:nth-child(even) {background:#f8f7f2}
    .p2 td:first-child {white-space:nowrap}
    .p2 td,.p4 td,.p5 td {padding:1.7mm 1.5mm}
    .p5 td:first-child {width:15%}
    .p5 td:nth-child(2),.p5 td:nth-child(3) {width:27%}
    .p4,.p2 {font-size:9.8pt}
    .p1 td,.p3 td,.p5 td {padding:2.4mm 1.6mm}
    """
    html = f'<!doctype html><html lang="en"><meta charset="utf-8"><title>Talentra | Team review</title><style>{style}</style>'
    for i, (title, text) in enumerate(sheets, 1):
        content = markdown.markdown(text, extensions=["tables"])
        html += (f'<article class="p{i}"><header><strong>Talentra</strong><span>{title.upper()}</span></header>'
                 f'<main>{content}</main><footer><span>DATABASE DESIGN / TEAM REVIEW</span>'
                 f'<span>{i:02d} / {len(sheets):02d}</span></footer></article>')
    return html + "</html>"


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as folder:
        source = Path(folder) / "review.html"
        source.write_text(render(), encoding="utf8")
        subprocess.run(["node", "-e", """
        const {chromium}=require('playwright');
        (async()=>{
          const browser=await chromium.launch({channel:'chrome'});
          try {
            const p=await browser.newPage();
            await p.emulateMedia({media:'print'});
            await p.goto(process.argv[1]);
            const gaps=await p.locator('article').evaluateAll(elements=>elements.map(e=>
              Math.round(e.querySelector('footer').getBoundingClientRect().top-
                         e.querySelector('main').getBoundingClientRect().bottom)));
            console.log('Footer clearance in pixels',gaps);
            if(gaps.some(g=>g<8))throw Error('Review pagination');
            await p.pdf({path:process.argv[2],preferCSSPageSize:true,printBackground:true});
          }finally{await browser.close();}
        })();
        """, source.as_uri(), str(OUTPUT)], cwd=ROOT / "backend", check=True)
