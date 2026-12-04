#!/usr/bin/env python3
"""Solves the Sudoku on screen, for the device checks that play a whole game.

As a command it reads a screen outline on stdin (the text `outline()` gives)
and prints the keys to tap, in order, to fill every empty square:

  cell-2,digit-6,cell-4,digit-9,...
"""
import re
import sys


def solve(cells):
    """Fills the empty squares of an 81-item list in place. True if the puzzle has a solution."""
    if 0 not in cells:
        return True
    index = cells.index(0)
    row, col = divmod(index, 9)
    seen = {cells[row * 9 + i] for i in range(9)} | {cells[i * 9 + col] for i in range(9)}
    seen |= {cells[(row // 3 * 3 + i) * 9 + col // 3 * 3 + j] for i in range(3) for j in range(3)}
    for digit in range(1, 10):
        if digit not in seen:
            cells[index] = digit
            if solve(cells):
                return True
    cells[index] = 0
    return False


def main():
    found = dict(re.findall(r'#cell-(\d+)(?: "(\d?)")?', sys.stdin.read()))
    if len(found) != 81:
        raise SystemExit(f"the outline shows {len(found)} squares, not 81")
    cells = [int(found[str(index)] or 0) for index in range(81)]
    solution = list(cells)
    if not solve(solution):
        raise SystemExit("the board in the outline has no solution")
    keys = [f"cell-{index},digit-{solution[index]}" for index in range(81) if cells[index] == 0]
    print(",".join(keys))


if __name__ == "__main__":
    main()
