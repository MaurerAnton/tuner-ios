# SPDX-License-Identifier: GPL-3.0-only
# SPDX-License-Identifier: GPL-3.0-only
"""Web PWA repository hygiene, SPDX, English-only, stub detector, and LOC parity check.

Usage:
    python3 tools/web_tidy.py --spdx AGPL-3.0-only --max-swift-loc 7415 --min-ratio 0.60
"""
import argparse
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WEB = ROOT / "web"
CYRILLIC = re.compile(r'[\u0400-\u04FF\u0500-\u052F]')
STUB_PATTERNS = [
    (re.compile(r'\bTODO\b'), 'TODO marker'),
    (re.compile(r'\bFIXME\b'), 'FIXME marker'),
    (re.compile(r'\bXXX\b'), 'XXX marker'),
    (re.compile(r'throw\s+new\s+Error\s*\(\s*["\']not\s+implemented', re.I), 'not-implemented throw'),
    (re.compile(r'console\.log\s*\(\s*["\']TODO', re.I), 'TODO console'),
]
WEB_TEXT_SUFFIXES = {'.ts', '.tsx', '.js', '.mjs', '.cjs', '.css', '.html', '.md', '.yml', '.yaml', '.sh', '.py'}
NO_SPDX_SUFFIXES = {'.json', '.webmanifest', '.svg'}
NO_SPDX_NAMES = {'LICENSE', 'NOTICE', '.gitignore'}
BINARY_SUFFIXES = {
    '.png', '.jpg', '.jpeg', '.webp', '.ico', '.wav', '.mp3', '.m4a', '.ogg',
    '.ttf', '.otf', '.woff', '.woff2', '.zip', '.gz',
}
EXCLUDED_PARTS = {'node_modules', 'dist', 'coverage', 'test-results', 'playwright-report', '.git', '__pycache__'}


def tracked_files():
    try:
        res = subprocess.run(
            ['git', '-C', str(ROOT), 'ls-files'],
            capture_output=True, text=True, check=True,
        )
        files = [line.strip() for line in res.stdout.splitlines() if line.strip()]
        if files:
            return [ROOT / f for f in files if (ROOT / f).is_file()]
    except (OSError, subprocess.CalledProcessError):
        pass
    found = []
    for p in ROOT.rglob('*'):
        if not p.is_file():
            continue
        rel = p.relative_to(ROOT)
        if any(part in EXCLUDED_PARTS for part in rel.parts):
            continue
        found.append(p)
    return sorted(found)


def is_binary(path: Path) -> bool:
    if path.suffix.lower() in BINARY_SUFFIXES:
        return True
    try:
        return b'\x00' in path.read_bytes()[:4096]
    except OSError:
        return True


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument('--spdx', required=True, help='Required SPDX identifier')
    parser.add_argument('--max-swift-loc', type=int, default=0, help='Reference Swift source LOC for parity')
    parser.add_argument('--min-ratio', type=float, default=0.55, help='Minimum TS web source LOC ratio')
    args = parser.parse_args()

    spdx_token = f'SPDX-License-Identifier: {args.spdx}'
    failures = []
    files = tracked_files()

    web_src_loc = 0
    web_src_files = 0
    web_test_loc = 0
    web_test_files = 0

    for path in files:
        rel = path.relative_to(ROOT).as_posix()
        if any(part in EXCLUDED_PARTS for part in path.relative_to(ROOT).parts):
            continue
        if is_binary(path):
            continue
        try:
            text = path.read_text(encoding='utf-8')
        except UnicodeDecodeError:
            failures.append(f'{rel}: invalid UTF-8')
            continue

        lines = text.splitlines()
        m = CYRILLIC.search(text)
        if m:
            line_no = text[:m.start()].count('\n') + 1
            failures.append(f'{rel}:{line_no}: Cyrillic character forbidden: {m.group(0)!r}')

        if rel.startswith('web/'):
            # SPDX check for TS/JS/CSS/YAML/shell/HTML/MD inside web/
            needs_spdx = (
                path.name not in NO_SPDX_NAMES
                and path.name not in ('package-lock.json', 'tsconfig.json', 'tsconfig.node.json')
                and path.suffix.lower() in WEB_TEXT_SUFFIXES
            )
            if needs_spdx:
                if not any(spdx_token in line for line in lines[:8]):
                    failures.append(f'{rel}: missing "{spdx_token}" in top 8 lines')

            if path.suffix.lower() in ('.ts', '.tsx', '.js', '.mjs'):
                # Check for stubs
                for idx, line in enumerate(lines, 1):
                    for pat, label in STUB_PATTERNS:
                        if pat.search(line):
                            failures.append(f'{rel}:{idx}: forbidden {label}: {line.strip()}')

                if path.suffix.lower() in ('.ts', '.tsx'):
                    is_test = rel.startswith('web/tests/') or rel.startswith('web/e2e/') or rel.endswith('.test.ts') or rel.endswith('.spec.ts')
                    if is_test:
                        web_test_loc += len(lines)
                        web_test_files += 1
                    else:
                        web_src_loc += len(lines)
                        web_src_files += 1

    for req in ('web/package.json', 'web/package-lock.json', 'web/tsconfig.json', 'web/vite.config.ts', 'web/index.html', 'web/PARITY.md', 'web/manifest.webmanifest'):
        if not (ROOT / req).is_file():
            failures.append(f'missing required web file: {req}')

    if web_src_files == 0:
        failures.append('no TypeScript web source files found')
    if web_test_files == 0:
        failures.append('no TypeScript web test files found')

    ratio = 0.0
    if args.max_swift_loc > 0:
        ratio = web_src_loc / args.max_swift_loc
        print(
            f'Web LOC metrics: TS Sources = {web_src_loc} ({web_src_files} files), '
            f'TS Tests = {web_test_loc} ({web_test_files} files), '
            f'Reference Swift LOC = {args.max_swift_loc}, Ratio = {ratio:.2f}x (min {args.min_ratio:.2f}x)'
        )
        if ratio < args.min_ratio:
            failures.append(
                f'Web TS source LOC ({web_src_loc}) is below {args.min_ratio:.2f}x of Swift source LOC ({args.max_swift_loc})'
            )

    if failures:
        for f in failures:
            print(f'ERROR: {f}', file=sys.stderr)
        print(f'web_tidy: FAILED ({len(failures)} error(s))', file=sys.stderr)
        return 1

    print(f'web_tidy: PASSED ({len(files)} files checked, {web_src_loc} TS src LOC, {web_test_loc} TS test LOC)')
    return 0


if __name__ == '__main__':
    sys.exit(main())
