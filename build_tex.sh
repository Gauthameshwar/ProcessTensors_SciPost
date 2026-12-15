#!/usr/bin/env bash
# Build main.tex
# - Aux/log/bbl live in out/. Refresh Julia code separately with bash regen_highlight.sh.
# - Final PDF is written to out/ and copied to the project root on success
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

TEX="main.tex"
JOB="main"
OUT_PDF="out/${JOB}.pdf"
ROOT_PDF="${JOB}.pdf"

if [[ ! -f "$TEX" ]]; then
  echo "error: missing $TEX" >&2
  exit 1
fi

mkdir -p out

run_pdflatex() {
  pdflatex -no-shell-escape -halt-on-error -interaction=nonstopmode -output-directory=out "$TEX"
}

echo "==> pdflatex (1/3)"
run_pdflatex

echo "==> bibtex"
(
  cd out
  BIBINPUTS=..: BSTINPUTS=..: bibtex "$JOB"
)

echo "==> pdflatex (2/3)"
run_pdflatex

echo "==> pdflatex (3/3)"
run_pdflatex

if [[ ! -f "$OUT_PDF" ]]; then
  echo "error: compile finished but $OUT_PDF was not produced" >&2
  exit 1
fi

cp -f "$OUT_PDF" "$ROOT_PDF"
echo "==> wrote ${OUT_PDF}"
echo "==> copied ${ROOT_PDF}"
