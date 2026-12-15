#!/usr/bin/env bash
# Local only: python3 -m venv .venv-minted && .venv-minted/bin/pip install -e ./ptjulia_pygments
set -euo pipefail
cd "$(dirname "$0")"
exec .venv-minted/bin/python -B - "$@" <<'PY'
import argparse
import re
from pathlib import Path

from pygments import highlight
from pygments.formatters import LatexFormatter
from ptjulia.lexer import ProcessTensorsJuliaLexer
from ptjulia.style import ProcessTensorsJuliaStyle

parser = argparse.ArgumentParser(description="Refresh the manuscript's frozen Julia listings")
parser.add_argument("--check", action="store_true", help="report stale files without writing")
args = parser.parse_args()
dest = Path("listings/highlighted")
lexer = ProcessTensorsJuliaLexer()
block = LatexFormatter(style=ProcessTensorsJuliaStyle, commandprefix="PYG")
inline = LatexFormatter(commandprefix="PYG", nowrap=True)
files = {dest / "ptjulia.pygstyle": block.get_style_defs().strip() + "\n"}
names = set()

# Read the paper, not the executable examples (which include extra setup).
chapters = re.findall(r"^\\input\{([A-Za-z0-9_-]+)\}", Path("main.tex").read_text(), re.M)
for chapter in chapters:
    path = Path(chapter + ".tex")
    lines = iter(enumerate(path.read_text(encoding="utf8").splitlines(), 1))
    pair = None
    for number, line in lines:
        line = re.split(r"(?<!\\)%", line)[0].strip()
        names.update(re.findall(r"\\jlinline\{([^{}]+)\}", line))
        if line == r"\end{julialistingpair}":
            pair = None
            continue
        start = re.match(r"\\begin\{(juliacode|julialistingpair)\}", line)
        if not start:
            continue
        where = f"{path}:{number}"
        options = line[start.end():].strip()
        if not options.startswith("["):
            raise SystemExit(f"{where}: expected listing options")
        while not options.endswith("]"):
            _, extra = next(lines, (None, None))
            if extra is None or r"\end{" in extra:
                raise SystemExit(f"{where}: unfinished listing options")
            options += " " + re.split(r"(?<!\\)%", extra)[0].strip()
        label = re.search(r"\blabel\s*=\s*\{(lst:[\w-]+)\}", options)
        if start[1] == "julialistingpair":
            if not label or pair:
                raise SystemExit(f"{where}: missing pair label or nested pair")
            pair = label[1]
            continue
        key = pair if options == "[paired]" else label[1] if label else None
        if not key:
            raise SystemExit(f"{where}: missing listing label")
        target = dest / (key.replace(":", "-") + ".pygtex")
        if target in files:
            raise SystemExit(f"{where}: duplicate listing {key}")
        body = []
        for _, raw in lines:
            if raw.strip() == r"\end{juliacode}":
                break
            body.append(raw)
        else:
            raise SystemExit(f"{where}: unterminated juliacode")
        files[target] = highlight("\n".join(body), lexer, block)
    if pair:
        raise SystemExit(f"{path}: unclosed pair {pair}")

if len(files) == 1:
    raise SystemExit("No listings found; refusing to overwrite the generated files")
for name in sorted(names):
    if not re.fullmatch(r"[A-Za-z_]\w*!?", name):
        raise SystemExit(f"Expected a Julia identifier in jlinline: {name}")
    # Suppress TeX's end-of-line space before following punctuation.
    files[dest / "inline" / (name + ".pygtex")] = highlight(name, lexer, inline).rstrip() + "%\n"

stale = set(dest.glob("lst-*.pygtex")).union(dest.glob("inline/*.pygtex")) - files.keys()
changed = [p for p, text in files.items() if not p.exists() or p.read_text(encoding="utf8") != text]
if args.check and (changed or stale):
    raise SystemExit("Run bash regen_highlight.sh to refresh:\n" + "\n".join(map(str, sorted(stale.union(changed)))))
for path in changed:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(files[path], encoding="utf8")
for path in stale:
    path.unlink()
print(f"{len(files)-len(names)-1} listings, {len(names)} inline names, 1 style; "
      f"{len(changed)} updated, {len(stale)} obsolete")
PY
