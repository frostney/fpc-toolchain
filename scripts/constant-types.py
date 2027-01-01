#!/usr/bin/env python3
"""The types of calculations with constants, compared with those of the same calculations with variables.

An overloaded routine tells the type. Each calculation has an Int64, a QWord or a range of Int64 numbers as an operand.
The others are of the smaller types, whose constants may also count as a number that is written. A shift of a smaller
type is not in the list: its constant result gets the smallest type for its value.

  constant-types.py [--runner CMD] [--suffix .exe] -- FPC OPTION ...
      prints each calculation with another type and exits with 1 if there is one.
"""
import argparse
import os
import shlex
import subprocess
import sys
import tempfile

LARGE = {"Int64": "I", "QWord": "Q", "TPositive": "P", "TSigned": "N"}
SMALL = {"LongInt": "L", "LongWord": "C", "SmallInt": "S", "Word": "W", "ShortInt": "H", "Byte": "B", "TSmall": "R"}
SIGNED = ("Int64", "TSigned", "LongInt", "SmallInt", "ShortInt")
RANGES = ("type TPositive = 1..High(Int64); TSigned = -5..High(Int64); TSmall = 0..100;")
NAMES = {**LARGE, **SMALL}
OPERATORS = ("+", "-", "*", "div", "mod", "and", "or", "xor", "shl", "shr")
UNARY = ("-%s", "not %s", "Abs(%s)", "Sqr(%s)", "Succ(%s)", "Pred(%s)")
PAIRS = ((3, 1), (-3, 1), (3, -1), (5, 3))
LIMIT = 120  # seconds for the compiler or the program


def calculations():
    """Text, calculation with constants, the same with variables, and with a written number for a small operand."""
    result = []
    for left in NAMES:
        if left in LARGE:
            for form in UNARY:
                if left == "QWord" and "Abs" in form:
                    continue  # there is no Abs for it
                constant = form % ("%s(3)" % left)
                result.append((constant, form % (LARGE[left] + "1"), form % (LARGE[left] + "1")))
        for right in NAMES:
            if left in SMALL and right in SMALL:
                continue
            for operator in OPERATORS:
                if operator in ("shl", "shr") and left in SMALL:
                    continue
                for x, y in PAIRS:
                    if x < 0 and left not in SIGNED or y < 0 and (right not in SIGNED or operator in ("shl", "shr")):
                        continue
                    if "QWord" in (left, right) and operator in ("+", "-", "*") and min(x, y) < 0:
                        continue
                    first, second = NAMES[left] + "1", NAMES[right] + "2"
                    numbers = ["(%d)" % x if left in SMALL else first, "(%d)" % y if right in SMALL else second]
                    result.append(("%s(%d) %s %s(%d)" % (left, x, operator, right, y),
                                   "%s %s %s" % (first, operator, second),
                                   "%s %s %s" % (numbers[0], operator, numbers[1])))
    return result


def source():
    lines = ["{$mode objfpc}{$Q-}{$R-}", "program Types;", RANGES]
    for name in ("Int64", "QWord", "LongInt", "LongWord", "SmallInt", "Word", "ShortInt", "Byte"):
        lines.append("function KindOf(N: %s): string; overload; begin KindOf := '%s'; end;" % (name, name))
    lines += ["var " + " ".join("%s1, %s2: %s;" % (letter, letter, name) for name, letter in NAMES.items()),
              "  Count, Wrong: LongInt;", "procedure Check(const What, Known, Unknown, Number: string);",
              "begin", "  Inc(Count);", "  if (Known = Unknown) or (Known = Number) then", "    Exit;",
              "  Inc(Wrong);", "  WriteLn(What, ' is ', Known, ', and ', Unknown, ' with variables');", "end;"]
    rows = calculations()
    for start in range(0, len(rows), 200):
        lines += ["procedure Part%d;" % start, "begin"]
        lines += ["  Check('%s', KindOf(%s), KindOf(%s), KindOf(%s));" % (row[0], *row)
                  for row in rows[start:start + 200]]
        lines.append("end;")
    lines.append("begin")
    lines += ["  %s1 := 3; %s2 := 1;" % (letter, letter) for letter in NAMES.values()]
    lines += ["  Part%d;" % start for start in range(0, len(rows), 200)]
    return "\n".join(lines + ["  WriteLn(Count, ' calculations, ', Wrong, ' with another type');",
                              "  Halt(Ord(Wrong > 0));", "end."]) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--runner", default="", help="starts the program, for example qemu-aarch64-static")
    parser.add_argument("--suffix", default="", help="of the program's name, for example .exe or .wasm")
    parser.add_argument("compiler", nargs="+")
    arguments = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="constant-types-") as directory:
        path, program = os.path.join(directory, "types.pas"), os.path.join(directory, "types" + arguments.suffix)
        with open(path, "w", encoding="ascii") as file:
            file.write(source())
        run = subprocess.run(arguments.compiler + ["-FE" + directory, "-o" + program, path], stdout=subprocess.PIPE,
                             stderr=subprocess.STDOUT, timeout=LIMIT, text=True, errors="replace", check=False)
        if run.returncode:
            sys.exit("the compiler stopped:\n" + "\n".join(
                [line for line in run.stdout.split("\n") if " Error:" in line or "Fatal:" in line][:10]))
        sys.exit(1 if subprocess.run(shlex.split(arguments.runner) + [program], stdin=subprocess.DEVNULL,
                                     timeout=LIMIT, check=False).returncode else 0)


if __name__ == "__main__":
    main()
