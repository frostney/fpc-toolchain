#!/usr/bin/env python3
"""Programs that calculate with numbers of a range such as -3000000000..100 and compare the result.

The result of an operator can lie outside the range of its operands. A compiler that gives the result the range as its
type decides a comparison with a number outside it without calculating. Each operator is used with numbers that an
inline function knows, which the compiler folds, and with numbers it cannot know: the result itself, and its comparison
with the ends of the range and numbers beside them. Both must give what this script calculates.

  range-operators.py run [--runner CMD] [--suffix .exe] -- FPC OPTION ...
      builds and runs the program with this compiler, at -O- and -O4, with and without checks. Exits with 1 if it does
      not compile or a number is wrong. Run it for each processor before a compiler release.
  range-operators.py write [--checks]
      prints the program.
"""
import argparse
import os
import re
import subprocess
import sys
import tempfile

# Name: lowest and highest number, and how the compiler calculates: in 64 bits with a sign ("signed") or without one
# ("positive", "qword"), or in 32 bits on processors with 32 ("small", "longword").
RANGES = {
    "Below": (-3000000000, 100, "signed"),
    "Above": (0, 5000000000, "positive"),
    "Negative": (-5000000000, -1, "signed"),
    "NoZero": (1, 2**63 - 1, "positive"),
    "Unsigned": (1, 2**64 - 1, "qword"),
    "LongWord": (1, 4000000000, "longword"),
    "Integer": (-2000000000, 100, "small"),
    "Positive": (1, 2000000000, "small"),
    "Middle": (-100000, 100, "small"),
    "Digits": (-9, 9, "small"),
}


def quotient(a, b):
    result = abs(a) // abs(b)
    return result if (a < 0) == (b < 0) else -result


OPERATORS = {
    "X + 1": lambda x, y: x + 1,
    "X + 200": lambda x, y: x + 200,
    "X - 7": lambda x, y: x - 7,
    "X * 2": lambda x, y: x * 2,
    "X * -3": lambda x, y: x * -3,
    "X + Y": lambda x, y: x + y,
    "X - Y": lambda x, y: x - y,
    "X * Y": lambda x, y: x * y,
    "-X": lambda x, y: -x,
    "not X": lambda x, y: ~x,
    "X shl 1": lambda x, y: x * 2,
    "X or 4096": lambda x, y: x | 4096,
    "X xor 5": lambda x, y: x ^ 5,
    "X and Y": lambda x, y: x & y,
    "X or Y": lambda x, y: x | y,
    "X xor Y": lambda x, y: x ^ y,
    "X and -200": lambda x, y: x & -200,
    "Abs(X)": lambda x, y: abs(x),
    "Sqr(X)": lambda x, y: x * x,
    "SarInt64(X, 1)": lambda x, y: x >> 1,
    "X div Y": lambda x, y: quotient(x, y) if y else None,
    "X mod Y": lambda x, y: x - y * quotient(x, y) if y else None,
    "X shr 1": lambda x, y: x >> 1 if x >= 0 else None,
    "X + 5 - Y * 2": lambda x, y: x + 5 - y * 2,
    "(X + X) div 3": lambda x, y: quotient(2 * x, 3),
    "Int64(X) * 2": lambda x, y: x * 2,
}
NEGATIVE = ("X * -3", "-X", "not X", "X and -200")  # can give a negative number for a positive one


def defined(kind, text, x, y, value):
    """Whether Pascal defines this calculation, on processors with 32 and with 64 bits."""
    if max(abs(value), abs(3 * x), abs(3 * y)) >= 2**62:
        return False
    if kind in ("qword", "longword") and (value < 0 or text in NEGATIVE or text in ("Abs(X)", "Sqr(X)")):
        return False
    if kind == "qword" and text == "SarInt64(X, 1)":
        return False
    if kind == "longword":
        return max(value, 2 * x, 2 * y) < 2**32
    return kind != "small" or max(abs(value) + 8, abs(2 * x), abs(2 * y)) < 2**31 - 1


def limits(kind, text, low, high):
    """The ends of the range and numbers beside them, to compare with."""
    largest = 2**63 - 1
    found = {low, 0, min(high, largest), high + 10 if high < 2**62 else largest}
    if kind != "qword":
        found.add(low - 1)
    # the operand without a sign decides how these are compared, and -1 is 2^64 - 1 then
    unsigned = kind in ("qword", "longword") or \
        kind == "positive" and text in ("X and Y", "X or Y", "X xor Y", "Sqr(X)")
    return sorted(number for number in found if number >= 0 or not unsigned)


def functions(name, text, number, result):
    head = "%%s%d(X, Y: T%s): %s; %%s; begin Result := %s end;" % (number, name, result, text)
    return ["function " + head % ("Known", "inline"), "function " + head % ("Unknown", "noinline")]


def source(checks):
    code, tests = [], []
    for name, (low, high, kind) in RANGES.items():
        numbers = sorted({n for n in (low, low + 1, -50, -1, 0, 1, 2, 7, 50, high // 2, high - 1, high)
                          if low <= n <= high})
        for text, calculate in OPERATORS.items():
            cases = [(x, y, calculate(x, y)) for x in numbers for y in (numbers[0], numbers[len(numbers) // 2],
                                                                      numbers[-1])]
            cases = [case for case in cases if case[2] is not None and defined(kind, text, *case)]
            if not cases:
                continue
            cases = sorted({*cases[::max(1, len(cases) // 5)][:5], cases[-1]})
            uses = [(text, "Int64", lambda value: value)]
            for limit in limits(kind, text, low, high):
                uses.append(("%s > %d" % (text, limit), "Boolean", lambda value, k=limit: value > k))
                uses.append(("%s < %d" % (text, limit), "Boolean", lambda value, k=limit: value < k))
            for use, result, expected in uses:
                number = len(code) // 2 + 1
                code += functions(name, use, number, result)
                for x, y, value in cases:
                    tests.append("  Check('T%s %s, %d, %d', %s);" % (name, use, x, y, ", ".join(
                        "Ord(%s)" % part if result == "Boolean" else part for part in (
                            "Known%d(%d, %d)" % (number, x, y),
                            "Unknown%d(Number(%d), Number(%d))" % (number, x, y), str(expected(value))))))
    state = "+" if checks else "-"
    lines = ["{ written by scripts/range-operators.py write%s }" % (" --checks" if checks else ""),
             "program rangeoperators;", "", "{$mode objfpc}{$inline on}{$Q%s}{$R%s}" % (state, state), "", "uses",
             "  SysUtils;", "", "type"]
    lines += ["  T%s = %d..%s;" % (name, low, "High(QWord)" if high == 2**64 - 1 else high)
              for name, (low, high, _) in RANGES.items()]
    lines += ["", "var", "  Zero: Int64;", "  Count, Wrong: LongInt;", "", "{ a number that the compiler cannot know }",
              "function Number(A: Int64): Int64; noinline;", "begin", "  Result := A + Zero;", "end;", "",
              "procedure Check(const What: string; Known, Unknown, Expected: Int64); noinline;", "begin",
              "  Inc(Count);", "  if (Known = Expected) and (Unknown = Expected) then", "    Exit;", "  Inc(Wrong);",
              "  if Wrong <= 20 then",
              "    WriteLn(What, ': known ', Known, ', unknown ', Unknown, ', expected ', Expected);", "end;", ""]
    lines += code + [""]
    parts = range(0, len(tests), 60)
    for start in parts:
        lines += ["procedure Part%d;" % (start // 60), "begin"] + tests[start:start + 60] + ["end;", ""]
    lines += ["begin", "  Zero := ParamCount;"] + ["  Part%d;" % (start // 60) for start in parts]
    lines += ["  if Wrong > 0 then", "  begin", "    WriteLn(Wrong, ' of ', Count, ' results are wrong');",
              "    Halt(1);", "  end;", "  WriteLn('range operators ok, ', Count, ' results');", "end."]
    return "\n".join(lines) + "\n"


def build_and_run(directory, checks, level, arguments):
    label = "%s %s" % ("with checks" if checks else "without checks", level)
    where = os.path.join(directory, "%d%s" % (checks, level))
    os.mkdir(where)
    path = os.path.join(where, "rangeoperators")
    with open(path + ".pas", "w") as file:
        file.write(source(checks))
    program = path + arguments.suffix
    built = subprocess.run(arguments.compiler + [level, "-FE" + where, "-o" + program, path + ".pas"],
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
    if built.returncode or not os.path.exists(program):
        errors = [line for line in built.stdout.splitlines() if "Error" in line or "Fatal" in line]
        return False, "%s: does not compile\n  %s" % (label, "\n  ".join(errors[:5] or ["no message"]))
    ran = subprocess.run(arguments.runner.split() + [program], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                         text=True, errors="replace")
    done = re.search(r"^range operators ok, \d+ results", ran.stdout, re.MULTILINE)
    if ran.returncode or not done:
        return False, "%s: exit %d\n  %s" % (label, ran.returncode, "\n  ".join(ran.stdout.split("\n")[:22]))
    return True, "%s: %s" % (label, done[0])


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    write = commands.add_parser("write")
    write.add_argument("--checks", action="store_true")
    run = commands.add_parser("run")
    run.add_argument("--runner", default="", help="starts each program, for example qemu-aarch64-static")
    run.add_argument("--suffix", default="", help="of a program's name, for example .exe or .wasm")
    run.add_argument("compiler", nargs="+")
    arguments = parser.parse_args()
    if arguments.command == "write":
        sys.stdout.write(source(arguments.checks))
        return 0
    good = True
    with tempfile.TemporaryDirectory() as directory:
        for checks in (False, True):
            for level in ("-O-", "-O4"):
                right, text = build_and_run(directory, checks, level, arguments)
                print(text, flush=True)
                good = good and right
    return 0 if good else 1


if __name__ == "__main__":
    sys.exit(main())
