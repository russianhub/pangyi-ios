#!/usr/bin/env python3
"""
Generates China Software Copyright (软著) source code identification material:
- Collects proprietary Swift & backend JS source files (excluding tests/third-party data)
- Strips blank lines and leading license boilerplate
- Formats into standard 50 lines/page, first 30 pages + last 30 pages (60 pages / 3000 lines total)
  with page headers: "旁译俄语 · Pangyi 软件 V1.0  第 X 页"
"""

from __future__ import annotations

import argparse
from pathlib import Path

LINES_PER_PAGE = 50
HALF_PAGES = 30
HEADER_TITLE = "旁译俄语 · Pangyi iOS 客户端与服务端核心程序 V1.0"


def collect_source_lines(repo_root: Path) -> tuple[list[str], int]:
    files: list[Path] = []
    for folder, pattern in [
        ("Sources/PangyiCore", "*.swift"),
        ("App", "**/*.swift"),
        ("backend/src", "*.mjs"),
    ]:
        base = repo_root / folder
        if base.is_dir():
            files.extend(sorted(base.glob(pattern)))

    lines: list[str] = []
    for f in files:
        rel = f.relative_to(repo_root).as_posix()
        lines.append(f"// ===== File: {rel} =====")
        for raw in f.read_text(encoding="utf-8", errors="ignore").splitlines():
            stripped = raw.rstrip()
            if stripped.strip():
                lines.append(stripped)
    return lines, len(files)


def paginate(selected_lines: list[str]) -> str:
    total_pages = (len(selected_lines) + LINES_PER_PAGE - 1) // LINES_PER_PAGE
    chunks: list[str] = []
    for p in range(total_pages):
        page_lines = selected_lines[p * LINES_PER_PAGE : (p + 1) * LINES_PER_PAGE]
        chunks.append(f"【{HEADER_TITLE}】 第 {p + 1} 页 / 共 {total_pages} 页")
        chunks.extend(page_lines)
        chunks.append("")
    return "\n".join(chunks) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate 60-page software copyright source code material")
    parser.add_argument("--repo-root", type=Path, default=Path("."))
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()

    all_lines, file_count = collect_source_lines(args.repo_root.resolve())
    max_lines = LINES_PER_PAGE * HALF_PAGES * 2  # 3000 lines

    if len(all_lines) <= max_lines:
        selected = all_lines
    else:
        first_half = all_lines[: LINES_PER_PAGE * HALF_PAGES]
        second_half = all_lines[-(LINES_PER_PAGE * HALF_PAGES) :]
        selected = first_half + second_half

    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(paginate(selected), encoding="utf-8")
    print(
        f"[CopyrightDoc] Collected {len(all_lines)} non-empty lines from {file_count} proprietary source files -> "
        f"wrote {len(selected)} lines ({(len(selected) + LINES_PER_PAGE - 1) // LINES_PER_PAGE} pages) to {args.output}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
