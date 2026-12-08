---
name: docs-latex-pdf-studio
description: >-
  Publication-grade generation and visual verification of LaTeX (English and
  Unicode/Bangla), PDFs, charts/diagrams, DOCX, XLSX, and PPTX deliverables for
  HiWayS-by-QASAS (reports, proposals, pitch decks, receipts, and technical docs).
---

# Docs, LaTeX & PDF Studio

## 1. Environment Check First
- Check installed tools before choosing a pipeline: `which xelatex lualatex pdflatex latexmk pandoc weasyprint pdftoppm pdftotext convert magick python3`.
- Install missing Python libraries inside a local `.venv` (never pollute system Python). If a required system tool cannot be installed, explain why and use the best available verified alternative.

## 2. LaTeX & Unicode / Bangla Rules
- **Engine:** Use `xelatex` or `lualatex` with `fontspec` for any Unicode / Bangla / multilingual document; use `pdflatex` only for pure ASCII/English docs.
- **Verified Fonts:** Run `fc-list :lang=bn` (or the target language code) to confirm an actually installed font (e.g., `Noto Serif Bengali`, `Noto Sans Bengali`, `Kalpurush`) before referencing it in `.tex`—never guess font names.
- **Clean Structure & Packages:** Use `geometry`, `booktabs` (clean publication tables, no vertical grid clutter), `graphicx`, `hyperref`, `amsmath`, and `biblatex`/`bibtex`. Avoid `-shell-escape` (`minted`) unless explicitly needed. Organize multi-section work into `main.tex`, `sections/`, `figures/`, `refs.bib`.
- **Compile & Read Logs:** Build with `latexmk -xelatex -interaction=nonstopmode` (or `-pdf`), run until cross-references settle, and inspect the `.log` file to fix errors, undefined references, and severe overfull/underfull hboxes.

## 3. PDF, Office & Visual Assets
- **PDF Pipelines:** LaTeX for academic/formal/technical docs; HTML+CSS via `weasyprint` or headless Chromium for modern business reports, ride invoices, and receipts; `pypdf`/`qpdf` for merging/splitting.
- **Charts & Diagrams:** `matplotlib`, `plotly` (static export), Graphviz, Mermaid CLI, or clean hand-crafted SVG. Use vector SVG/PDF for diagrams and 200–300 DPI PNG for raster images with clean typography and zero overlapping labels.
- **Office Files:** `.docx` via `python-docx`/`pandoc`; `.xlsx` via `openpyxl`/`pandas` (preserving real Excel formulas and formatted column widths); `.pptx` via `python-pptx`.

## 4. Mandatory Visual & Content Verification
Never deliver a generated PDF, image, or document blindly:
- **PDFs:** Check page count, run `pdftotext` to confirm real extractable text, and rasterize pages (`pdftoppm -png -r 150`) to visually inspect for clipped text, broken Bangla conjuncts/glyphs, table overflow, or awkward page breaks.
- **Office / Images:** Re-open/validate programmatically and inspect rendered visuals.
- **Delivery:** Save final artifacts in a clean `docs/` or `output/` folder with descriptive filenames (never commit temporary LaTeX build junk like `.aux`/`.fdb_latexmk`/`.fls`) and report exact file paths. Never fabricate citations, numbers, or data.
