from pathlib import Path
from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.lib.units import inch
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, Preformatted, PageBreak

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "docs" / "BookMyShow_Ticketing_Backend.pdf"

styles = getSampleStyleSheet()
title = ParagraphStyle("TitleCustom", parent=styles["Title"], fontSize=20, leading=24, textColor=colors.HexColor("#8B1E3F"))
heading = ParagraphStyle("HeadingCustom", parent=styles["Heading2"], fontSize=13, leading=16, textColor=colors.HexColor("#334155"), spaceBefore=10)
body = ParagraphStyle("BodyCustom", parent=styles["BodyText"], fontSize=9.2, leading=12)
code = ParagraphStyle("CodeCustom", parent=styles["Code"], fontName="Courier", fontSize=6.8, leading=8.2, leftIndent=8, rightIndent=8, borderPadding=6, backColor=colors.HexColor("#F1F5F9"))

story = [
    Paragraph("BookMyShow Scale Ticketing Backend", title),
    Spacer(1, 0.15 * inch),
    Paragraph("P1 Schema and Concurrency Design / P2 Show Listing Query", heading),
]

schema = (ROOT / "docs" / "schema.md").read_text(encoding="utf-8")
for block in schema.split("\n\n"):
    text = block.strip()
    if not text:
        continue
    if text.startswith("## "):
        story.append(Paragraph(text[3:], heading))
    elif text.startswith("- "):
        for line in text.splitlines():
            story.append(Paragraph(line.lstrip("- ").replace("&", "&amp;"), body))
    else:
        story.append(Paragraph(text.replace("\n", "<br/>"), body))

story.append(PageBreak())
story.append(Paragraph("P1 — Executable MySQL schema", heading))
sql_schema = (ROOT / "sql" / "01_schema.sql").read_text(encoding="utf-8")
story.append(Preformatted(sql_schema, code))

story.append(PageBreak())
story.append(Paragraph("P2 — Shows at a theatre on a date", heading))
p2 = (ROOT / "sql" / "02_shows_on_date.sql").read_text(encoding="utf-8")
story.append(Preformatted(p2, code))

story.append(Spacer(1, 0.15 * inch))
story.append(Paragraph("Timed hold expiry worker", heading))
expiry = (ROOT / "sql" / "03_expire_holds.sql").read_text(encoding="utf-8")
story.append(Preformatted(expiry, code))

story.append(PageBreak())
story.append(Paragraph("Redis atomic seat-lock scripts", heading))
for rel in ("redis/hold_seats.lua", "redis/release_seats.lua"):
    story.append(Paragraph(rel, heading))
    story.append(Preformatted((ROOT / rel).read_text(encoding="utf-8"), code))

story.append(PageBreak())
story.append(Paragraph("Load-test design", heading))
story.append(Paragraph("A k6 ramping-arrival-rate scenario generates 100–1000 requests/second bursts against the popular-show hold endpoint. Performance gates are: HTTP failure rate below 2%, and 95th-percentile latency below 500 ms. A 409 response is the expected result once a seat is held by another user. After the run, inspect MySQL for duplicate `(show_id, seat_id)` rows and verify that booked or held seats never exceed one owner.", body))
story.append(Preformatted((ROOT / "load-tests" / "k6.js").read_text(encoding="utf-8"), code))


def footer(canvas, doc):
    canvas.saveState()
    canvas.setFont("Helvetica", 8)
    canvas.setFillColor(colors.grey)
    canvas.drawString(inch, 0.45 * inch, "BookMyShow Ticketing Backend")
    canvas.drawRightString(A4[0] - inch, 0.45 * inch, f"Page {doc.page}")
    canvas.restoreState()

SimpleDocTemplate(str(OUT), pagesize=A4, rightMargin=0.55 * inch, leftMargin=0.55 * inch, topMargin=0.55 * inch, bottomMargin=0.55 * inch).build(story, onFirstPage=footer, onLaterPages=footer)
print(OUT)
