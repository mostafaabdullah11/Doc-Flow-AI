"""Offline capture for text PDFs and English scans, with editable suggestions."""
import io
import os
import re
import shutil
import subprocess
from threading import Lock

import pymupdf
from PIL import Image
from fastapi import HTTPException

pdf_lock = Lock()
TESSERACT = os.getenv("TESSERACT_CMD") or shutil.which("tesseract") or r"C:\Program Files\Tesseract-OCR\tesseract.exe"


def inspect_file(content):
    try:
        if content.startswith(b"%PDF-"):
            with pdf_lock, pymupdf.open(stream=content, filetype="pdf") as pdf:
                if pdf.needs_pass or not 1 <= len(pdf) <= 10 or any(
                    page.rect.is_empty or max(page.rect.width, page.rect.height) > 4000 for page in pdf
                ):
                    raise ValueError
            return "application/pdf", ".pdf"
        with Image.open(io.BytesIO(content)) as image:
            if image.format not in ("JPEG", "PNG") or image.width * image.height > 16_000_000:
                raise ValueError
            kind = image.format
            image.verify()
        return ("image/jpeg", ".jpg") if kind == "JPEG" else ("image/png", ".png")
    except Exception as exc:
        raise HTTPException(422, "Use an unencrypted PDF of 1–10 pages or a JPG/PNG up to 16 megapixels.") from exc


def scan(image):
    result = subprocess.run([TESSERACT, "stdin", "stdout", "-l", "eng", "--psm", "6", "tsv"],
                            input=image, capture_output=True, check=True, timeout=25,
                            creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    lines, scores = {}, []
    for row in result.stdout.decode("utf-8", "replace").splitlines()[1:]:
        fields = row.split("\t", 11)
        if len(fields) == 12 and fields[11].strip() and float(fields[10]) >= 0:
            scores.append(float(fields[10]))
            lines.setdefault(tuple(fields[1:5]), []).append(fields[11])
    return "\n".join(" ".join(words) for words in lines.values()), scores


def read_source(path):
    parts, scores = [], []
    engine = "Tesseract"
    try:
        if path.suffix == ".pdf":
            engine = "PDF text"
            with pdf_lock, pymupdf.open(path) as pdf:
                for page in pdf:
                    text = page.get_text("text", sort=True).strip()
                    if not text:
                        engine = "PDF + Tesseract"
                        scale = min(2.5, 3000 / max(page.rect.width, page.rect.height))
                        image = page.get_pixmap(matrix=pymupdf.Matrix(scale, scale)).tobytes("png")
                        text, confidence = scan(image)
                        scores.extend(confidence)
                    parts.append(text)
        else:
            text, scores = scan(path.read_bytes())
            parts.append(text)
    except (OSError, subprocess.SubprocessError, RuntimeError, ValueError):
        return None, engine, None, "Extraction failed. Check Tesseract and the file, or enter the fields manually."
    text = "\n".join(parts).replace("\x00", "").strip()
    confidence = round(sum(scores) / len(scores), 2) if scores else None
    return text, engine, confidence, None if text else "No text found. Retry or enter the details manually."


def suggestions(text):
    # Only propose values next to recognized labels. The employee verifies them.
    found = {}
    labels = {
        "reference": r"(?:invoice|po|purchase order)\b(?:[ \t]*(?:no\.?|number|#|ref))?[ \t:#-]*(?=[\w/-]*\d)([\w/-]+)",
        "supplier_tax": r"(?:supplier[ \t]+)?tax[ \t]+(?:number|id|no\.?)[ \t:#]+([A-Z0-9][A-Z0-9/-]*)\b",
        "issued": r"(?:invoice date|order date|issue date|date)\s*:?\s*(\d{4}-\d\d-\d\d)",
        "deadline": r"(?:due date|delivery date)\s*:?\s*(\d{4}-\d\d-\d\d)",
        "currency": r"currency\s*:?\s*([A-Z]{3})\b",
    }
    for field, label in labels.items():
        hit = re.search(r"^[ \t]*" + label, text, re.I | re.M)
        if hit:
            found[field] = hit[1].upper() if field == "currency" else hit[1]
    for key, label in [("subtotal", "sub ?total"), ("tax_amount", "tax(?: amount)?|vat"),
                       ("total_amount", "(?:grand )?total(?: amount)?|amount due")]:
        hit = re.search(r"^[ \t]*(?:" + label + r")[ \t:]*([A-Z]{3})?[ \t]*([\d,]+(?:\.\d+)?)", text, re.M | re.I)
        if hit:
            found[key] = hit[2].replace(",", "")
            if hit[1]:
                found.setdefault("currency", hit[1].upper())
    lines = []
    for row in text.splitlines():
        hit = re.fullmatch(r"(.+?)\s+(\d+(?:\.\d+)?)\s+(?:[xX×]\s*)?(\d+(?:\.\d+)?)(?:\s+\d+(?:\.\d+)?)?", row.strip())
        if hit:
            lines.append(dict(description=hit[1], quantity=hit[2], unit_price=hit[3]))
    if lines:
        found["lines"] = lines
    return found
