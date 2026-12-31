#!/usr/bin/env python3
"""Reconstruct the final text screen from a raw ANSI capture.

Supports the cursor positioning and erase sequences ratatui/crossterm and
the tui ANSI backend emit (CUP/CHA/VPA, relative moves, ED/EL, ICH/DCH,
save/restore cursor, SGR ignored). Wide/combining width is not modelled;
braille glyphs are single cells. Colors are dropped; use tui SVG snapshots
or the raw capture when color matters.

Usage: ansi_screen.py [--cols 120] [--rows 30] capture.raw
"""
import argparse
import os
import sys


def render_screen(data, cols, rows):
    if isinstance(data, bytes):
        text = data.decode("utf-8", errors="replace")
    else:
        text = data
    grid = [[" "] * cols for _ in range(rows)]
    r = c = 0
    saved = (0, 0)

    def clamp_row(x):
        return min(rows - 1, max(0, x))

    def clamp_col(x):
        return min(cols - 1, max(0, x))

    i = 0
    n = len(text)
    while i < n:
        ch = text[i]
        if ch == "\x1b":
            if i + 1 < n and text[i + 1] == "[":
                j = i + 2
                while j < n and not ("@" <= text[j] <= "~"):
                    j += 1
                if j >= n:
                    break
                params = text[i + 2:j].lstrip("?<=>!")
                final = text[j]
                i = j + 1
                parts = []
                for token in params.split(";"):
                    try:
                        parts.append(int(token))
                    except ValueError:
                        parts.append(0)

                def p(k, default=1):
                    return parts[k] if k < len(parts) and parts[k] else default

                if final in "Hf":
                    r = clamp_row(p(0) - 1)
                    c = clamp_col(p(1) - 1)
                elif final == "G":
                    c = clamp_col(p(0) - 1)
                elif final == "d":
                    r = clamp_row(p(0) - 1)
                elif final == "A":
                    r = clamp_row(r - p(0))
                elif final == "B":
                    r = clamp_row(r + p(0))
                elif final == "C":
                    c = clamp_col(c + p(0))
                elif final == "D":
                    c = clamp_col(c - p(0))
                elif final == "E":
                    r = clamp_row(r + p(0))
                    c = 0
                elif final == "F":
                    r = clamp_row(r - p(0))
                    c = 0
                elif final == "J":
                    if p(0) == 2 or p(0) == 3:
                        grid = [[" "] * cols for _ in range(rows)]
                    elif p(0) == 0:
                        for x in range(c, cols):
                            grid[r][x] = " "
                        for row in range(r + 1, rows):
                            grid[row] = [" "] * cols
                    elif p(0) == 1:
                        for row in range(0, r):
                            grid[row] = [" "] * cols
                        for x in range(0, c + 1):
                            grid[r][x] = " "
                elif final == "K":
                    mode = p(0, 0)
                    if mode == 0:
                        for x in range(c, cols):
                            grid[r][x] = " "
                    elif mode == 1:
                        for x in range(0, c + 1):
                            grid[r][x] = " "
                    elif mode == 2:
                        grid[r] = [" "] * cols
                elif final == "X":
                    for x in range(c, min(cols, c + p(0))):
                        grid[r][x] = " "
                elif final == "P":
                    shift = p(0)
                    grid[r] = (grid[r][:c] + grid[r][c + shift:] + [" "] * shift)[:cols]
                elif final == "@":
                    shift = p(0)
                    grid[r] = (grid[r][:c] + [" "] * shift + grid[r][c:])[:cols]
                elif final == "s":
                    saved = (r, c)
                elif final == "u":
                    r, c = saved
                continue
            i += 2
            continue
        if ch == "\r":
            c = 0
            i += 1
            continue
        if ch == "\n":
            r = clamp_row(r + 1)
            i += 1
            continue
        if ch == "\b":
            c = clamp_col(c - 1)
            i += 1
            continue
        if ch == "\t":
            c = clamp_col((c // 8 + 1) * 8)
            i += 1
            continue
        if ch >= " ":
            if 0 <= r < rows and 0 <= c < cols:
                grid[r][c] = ch
            c += 1
            if c >= cols:
                c = cols - 1
        i += 1

    return "\n".join("".join(row).rstrip() for row in grid) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("capture", help="raw ANSI capture file")
    parser.add_argument("--cols", type=int, default=80)
    parser.add_argument("--rows", type=int, default=24)
    parser.add_argument("--out", default="-")
    args = parser.parse_args()
    with open(args.capture, "rb") as fh:
        screen = render_screen(fh.read(), args.cols, args.rows)
    if args.out == "-":
        sys.stdout.write(screen)
    else:
        with open(args.out, "w", encoding="utf-8") as fh:
            fh.write(screen)


if __name__ == "__main__":
    main()
