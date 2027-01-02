#!/usr/bin/env python3
"""Programs that use quotients, remainders and Currency amounts in many ways, for the compiler's arithmetic.

A wrong type or scale of a quotient often shows only in what comes after the division: a conversion, a sum, a
comparison or a second division. Each use is calculated with constants, with known numbers in an inline function, which
the compiler folds, and with numbers it cannot know. All must give the number that this script calculates.

The type "amounts" has no div or mod: its programs add, subtract, multiply and divide (/) Currency numbers, whole
numbers and whole numbers converted to Currency.

  quotient-uses.py run [--runner CMD] [--suffix .exe] [--jobs N] [--seed N] [--type NAME ...] -- FPC OPTION ...
      builds and runs every program with this compiler, at -O- and -O4, with and without checks. Exits with 1 if a
      program does not compile or a number is wrong. Run it for each processor before a compiler release.
  quotient-uses.py write NAME [--checks] [--seed N]
      prints the program of one type.
  quotient-uses.py smoke
      prints scripts/smoke-quotuse.pas, the small part that every build runs. ci.yml checks that the file is current.
"""
import argparse
import concurrent.futures
import operator
import os
import random
import re
import subprocess
import sys
import tempfile
from fractions import Fraction

LOW, HIGH = -2**63, 2**63 - 1
SCALE = 10000  # of a Currency number
MONEY = "Currency"

# Name: Pascal type and its lowest and highest number. The first five reach below Low(LongInt).
TYPES = {
    "currency": (MONEY, LOW, HIGH),
    "negative": ("-5000000000..-1", -5000000000, -1),
    "both": ("-5000000000..5000000000", -5000000000, 5000000000),
    "below": ("-3000000000..100", -3000000000, 100),
    "lowest": ("Low(Int64)..-3000000000", LOW, -3000000000),
    "far": ("-5000000000..-4000000000", -5000000000, -4000000000),
    "positive": ("1..5000000000", 1, 5000000000),
    "int64": ("Int64", LOW, HIGH),
    "longint": ("LongInt", -2**31, 2**31 - 1),
}
PROGRAMS = tuple(TYPES) + ("amounts",)
CONVERSIONS = (("ShortInt", 8, True), ("Byte", 8, False), ("SmallInt", 16, True), ("Word", 16, False),
               ("LongInt", 32, True), ("LongWord", 32, False), ("Int64", 64, True), ("QWord", 64, False))
COMPARISONS = ((">", operator.gt), ("<", operator.lt), ("=", operator.eq),
               (">=", operator.ge), ("<=", operator.le), ("<>", operator.ne))
NUMBERS = (-50, -10, -1, 0, 1, 7, 50, 100, -255, -256, -65536, 2147483648, -2147483648, -2147483649, 4294967296,
           -4294967296, -4294967297, -3000000001, -4500000000, -4999999999, -2**62)
AMOUNTS = (75000, -75000, 3000000000, -3000000000, 2147483647, 2147483648, -2147483648, -2147483649, 123456789,
           -123456789, 1, -1, 9999, 20000, HIGH, LOW, 1000000000000, -1000000000007, 655360000, 327680000, 2550000,
           1280000)
DIVISORS = (1, -1, 2, -2, 3, -7, 100, 10000, -65536, 1000000007)
MONEY_DIVISORS = (20000, -20000, 10000, -10000, 7000, 30000, -3, 1000000, 100000000, 5000)
FIXED = (1, -1, 2, -2, 3, 7, -8, 100, 10000, 5000000000, -5000000000)
AMOUNT_VALUES = (7, -3, Fraction(5, 2), Fraction(-3, 2))
MONEY_FIXED = (10000, -10000, 20000, -20000, 30000, 1000000, 5000, -7000)


def wrap(value, bits=64, signed=True):
    value &= (1 << bits) - 1
    return value - (1 << bits) if signed and value >> (bits - 1) else value


def quotient(a, b):
    q = abs(a) // abs(b)
    return q if (a < 0) == (b < 0) else -q


def remainder(a, b):
    return a - quotient(a, b) * b


def literal(value, money=False):
    if not money:
        return "Low(Int64)" if value == LOW else str(value)
    if value in (LOW, HIGH):
        return "Low(Currency)" if value == LOW else "High(Currency)"
    return "%s%d.%04d" % ("-" if value < 0 else "", abs(value) // SCALE, abs(value) % SCALE)


def uses(name):
    """The uses of a result X: Pascal text, whether it gives a Currency number, and its value for X and B."""
    _, low, high = TYPES[name]
    money = name == "currency"
    one = SCALE if money else 1
    # a number that twice the largest results pass, at or near an end of the range
    top = 100 * SCALE if money else high if high < HIGH else 5000000000
    bottom = -100 * SCALE if money else low if low > LOW else -5000000000
    found = []

    def add(text, value, gives_money=False):
        found.append((text, gives_money, value))

    # a Currency is converted with Trunc, since a cast to a smaller type is refused
    number = "Trunc(X)" if money else "X"
    for target, bits, signed in CONVERSIONS:
        add("Int64(%s(%s))" % (target, number), lambda x, b, n=bits, s=signed: wrap(wrap(quotient(x, one), n, s)))
        if bits < 64:
            add("Int64(%s(%s))+1" % (target, number),
                lambda x, b, n=bits, s=signed: wrap(quotient(x, one), n, s) + 1)
    for text, value in (("(X)+B", lambda x, b: x + b), ("(X)+1", lambda x, b: x + one), ("B-(X)", lambda x, b: b - x),
                        ("(X)*2", lambda x, b: x * 2), ("(X)*(-3)", lambda x, b: x * -3), ("-(X)", lambda x, b: -x),
                        ("(X) div 3", lambda x, b: quotient(x, 3 * one) * one),
                        ("(X) mod 3", lambda x, b: remainder(x, 3 * one)),
                        ("(X) div -1", lambda x, b: quotient(x, -one) * one),
                        ("(X) div B", lambda x, b: quotient(x, b) * one), ("(X) mod B", remainder)):
        add(text, value, money)
    if not money:
        add("(X)*B", lambda x, b: x * b)
        add("(X) shl 3", lambda x, b: x * 8)
        add("(X) and 255", lambda x, b: x & 255)
        add("Ord((X) shl 1>%s)" % literal(top), lambda x, b: int(x * 2 > top))
    for sign, compare in COMPARISONS:
        add("Ord((X)%s0)" % sign, lambda x, b, c=compare: int(c(x, 0)))
        if sign in "><=":
            add("Ord((X)%sB)" % sign, lambda x, b, c=compare: int(c(x, b)))
    for text, value in (("(X)*2>%s", lambda x, b: x * 2 > top), ("(X)+50>%s", lambda x, b: x + 50 * one > top)):
        add("Ord(%s)" % text % literal(top, money), lambda x, b, f=value: int(f(x, b)))
    for text, value in (("(X)*2<%s", lambda x, b: x * 2 < bottom), ("(X)-50<%s", lambda x, b: x - 50 * one < bottom)):
        add("Ord(%s)" % text % literal(bottom, money), lambda x, b, f=value: int(f(x, b)))
    return found


def fits(name, checks, text, a, by, b, result, value):
    """Whether Pascal defines this calculation, on processors with 32 and with 64 bits."""
    if (a == LOW and by == -1) or not LOW <= result <= HIGH:
        return False
    if (result == LOW and ("div -1" in text or b == -1)) or (checks and not LOW <= value <= HIGH):
        return False
    if name == "longint":
        # a processor with 32 bits calculates with 32, and Low(LongInt) div -1 stops some processors
        step = result * 8 if "shl" in text else result * 3 if "*" in text or "50" in text else value
        return not (a == -2**31 and -1 in (by, b)) and max(abs(step), abs(value)) < 2**31 - 100
    if "*2" in text or "shl 1" in text or "50" in text:
        return -2**61 < result < 2**61
    return True


def amounts(generator):
    """Calculations with Currency numbers: Pascal text, the exact number, and whether a / makes it a floating-point
    number. N and M are LongInt numbers, C and D Currency numbers."""
    operations = (("+", operator.add), ("-", operator.sub), ("*", operator.mul))
    n, m, c, d = AMOUNT_VALUES
    numbers = [("Currency(N)", True, n), ("Currency(M)", True, m), ("Currency(N+1)", True, n + 1), ("C", True, c),
               ("D", True, d), ("(-C)", True, -c), ("Currency(4)", True, 4), ("1.5", True, Fraction(3, 2)),
               ("N", False, n), ("3", False, 3), ("10000", False, 10000)]
    exact = lambda value: value * SCALE == int(value * SCALE) and abs(value) < 10**9
    two = [("(%s %s %s)" % (a[0], sign, b[0]), True, combine(a[2], b[2])) for a in numbers for b in numbers
           for sign, combine in operations if a[1] or b[1]]
    three = []
    for a in two:
        for b in (numbers[index] for index in (0, 1, 3, 7, 9)):
            for sign, combine in operations:
                three.append(("%s %s %s" % (a[0], sign, b[0]), combine(a[2], b[2])))
                three.append(("%s %s %s" % (b[0], sign, a[0]), combine(b[2], a[2])))
    found = [(text, value, False) for text, _, value in two] + \
        [(text, value, False) for text, value in generator.sample(three, 1200)]
    operands = [numbers[index] for index in (0, 1, 2, 3, 4, 6, 8, 9)] + \
        [("(Currency(N) * C)", True, n * c), ("(Currency(M) * 5)", True, m * 5), ("(C + Currency(N))", True, c + n)]
    for a in operands:
        for b in operands:
            text, value = "%s / %s" % (a[0], b[0]), Fraction(a[2]) / b[2]
            # Pascal does not say how it rounds a number between two amounts
            if not exact(value):
                continue
            found.append((text, value, True))
            for other in (numbers[index] for index in (0, 3, 8, 9)):
                found += [("%s + %s" % (text, other[0]), value + other[2], True),
                          ("%s - %s" % (other[0], text), other[2] - value, True),
                          ("%s * %s" % (text, other[0]), value * other[2], True)]
    return [use for use in found if exact(use[1])]


class Program:
    def __init__(self, seed):
        self.random = random.Random(seed)
        self.types, self.functions, self.checks = [], [], []

    def add(self, name, checks, chosen, divisors, tries, small):
        """Adds the functions of one type. A small program has one function for both kinds of numbers."""
        pascal, low, high = TYPES[name]
        money = name == "currency"
        if ".." in pascal:
            self.types.append("  T%s = %s;" % (name.capitalize(), pascal))
            pascal = "T" + name.capitalize()
        scale = SCALE if money else 1
        numbers = AMOUNTS if money else sorted({n for n in NUMBERS + (low, low + 1, high, high - 1)
                                                if low <= n <= high})
        for operation in ("div", "mod"):
            for divisor in divisors:
                for text, gives_money, value in uses(name):
                    if chosen and text not in chosen:
                        continue
                    kind = MONEY if money and (divisor or self.random.random() < 0.7) else \
                        "LongInt" if money else self.random.choice(("Int64", "LongInt", pascal))
                    known = [b for b in (MONEY_DIVISORS if money else DIVISORS)
                             if (kind != "LongInt" or b % scale == 0) and (kind != pascal or low <= b <= high)]
                    if not known:
                        kind, known = "Int64", list(DIVISORS)
                    by = "B" if not divisor else literal(divisor, True) if money else str(divisor)
                    if money and divisor:
                        by = "Currency(%s)" % by if divisor % SCALE else str(divisor // SCALE)
                    formula = text.replace("X", "A %s %s" % (operation, by))
                    self.function(name, checks, pascal, kind, text, formula, operation, divisor, gives_money, value,
                                  numbers, known, tries, small)

    def function(self, name, checks, pascal, kind, text, formula, operation, divisor, gives_money, value, numbers,
                 known, tries, small):
        number = len(self.functions) + 1
        head = "(A: %s; B: %s): %s; %%s; begin Result := %s end;" % (pascal, kind, MONEY if gives_money else "Int64",
                                                                      formula)
        lines = ["function F%d" % number + head % "inline"]
        if not small:
            lines.append("function G%d" % number + head % "noinline")
        self.functions.append("\n".join(lines))
        done = 0
        for attempt in range(80):
            if done == tries:
                break
            a, b = self.random.choice(numbers), self.random.choice(known)
            by = divisor or b
            result = quotient(a, by) * (SCALE if name == "currency" else 1) if operation == "div" else remainder(a, by)
            exact = value(result, b)
            if not fits(name, checks, text, a, by, b, result, exact):
                continue
            # the first number of a comparison makes it true, the second one false, if one in the first 40 does
            if "Ord(" in text and done < 2 and attempt < 40 and exact == done:
                continue
            done += 1
            first = literal(a, name == "currency")
            second = literal(b, True) if kind == MONEY else str(b // SCALE if name == "currency" else b)
            self.checks.append("Check%s('%s, %s, %s',\n    F%d(%s, %s), %s%d(%s(%s), %s(%s)), %s);" % (
                MONEY if gives_money else "", formula, first, second, number, first, second, "F" if small else "G",
                number, "Money" if name == "currency" else "Number", first, "Money" if kind == MONEY else "Number",
                second, literal(wrap(exact))))
            # a constant that does not fit is an error, also without checks
            if (name == "currency" or not small) and LOW <= exact <= HIGH and max(abs(result), abs(a)) < 2**60:
                constant = re.sub(r"\bA\b", "%s(%s)" % (pascal, first), formula)
                constant = re.sub(r"\bB\b", "%s(%s)" % (kind, second), constant)
                self.checks.append("CheckConst%s('%s',\n    %s, %s);" % (
                    MONEY if gives_money else "", constant, constant, literal(exact)))

    def add_amounts(self, found, small):
        names = ("Currency(%s)" % literal(int(value * SCALE), True) if index > 1 else str(value)
                 for index, value in enumerate(AMOUNT_VALUES))
        constants = dict(zip("NMCD", names))
        known = ", ".join(constants[name] for name in "NMCD")
        unknown = "Number(%s), Number(%s), Money(%s), Money(%s)" % tuple(constants[name] for name in "NMCD")
        for text, value, floating in found:
            expected = int(value * SCALE)
            # a floating-point number is close to the amount, not equal to it
            compared = "Ord(%s>%s)*4+Ord(%s>%s)*2" % (text, literal(expected - 5000, True), text,
                                                      literal(expected + 5000, True))
            if not floating:
                compared += "+Ord(%s=%s)" % (text, literal(expected, True))
            constant = re.sub(r"\b[NMCD]\b", lambda match: constants[match[0]], text)
            for formula, result, wanted in ((text, MONEY, expected), (compared, "Int64", 4 if floating else 5)):
                number = len(self.functions) + 1
                head = "(N, M: LongInt; C, D: Currency): %s; %%s; begin Result := %s end;" % (result, formula)
                self.functions.append("function F%d%s" % (number, head % "inline") + (
                    "" if small else "\nfunction G%d%s" % (number, head % "noinline")))
                self.checks.append("Check%s('%s',\n    F%d(%s), %s%d(%s), %d);" % (
                    MONEY if result == MONEY else "", formula, number, known, "F" if small else "G", number, unknown,
                    wanted))
            self.checks.append("CheckConst%s('%s',\n    %s, %d);" % (MONEY, constant, constant, expected))

    def source(self, title, name, checks, money, guarded=True):
        state = "+" if checks else "-"
        guard = ["{$ifdef FPC_CURRENCY_IS_INT64}", "{ Currency has div and mod where it is a 64-bit integer }"] \
            if guarded else []
        out = [title, "program %s;" % name, "", "{$mode objfpc}{$inline on}{$Q%s}{$R%s}" % (state, state), ""]
        if self.types:
            out += ["type"] + self.types + [""]
        out += ["var", "  Zero: Int64;", "  Count, Wrong: LongInt;", "",
                "{ a number that the compiler cannot know }",
                "function Number(A: Int64): Int64; noinline;", "begin", "  Result := A + Zero;", "end;", "",
                "procedure Check(const What: string; Known, Unknown, Expected: Int64); noinline;", "begin",
                "  Inc(Count);", "  if (Known = Expected) and (Unknown = Expected) then", "    Exit;", "  Inc(Wrong);",
                "  if Wrong <= 20 then",
                "    WriteLn(What, ': known ', Known, ', unknown ', Unknown, ', expected ', Expected);", "end;", "",
                "procedure CheckConst(const What: string; Value, Expected: Int64);", "begin",
                "  Check(What, Value, Value, Expected);", "end;", ""]
        if money:
            out += guard + [
                    "function Money(A: Currency): Currency; noinline;", "begin",
                    "  PInt64(@A)^ := PInt64(@A)^ + Zero;", "  Result := A;", "end;", "",
                    "procedure CheckCurrency(const What: string; Known, Unknown: Currency; Expected: Int64); noinline;",
                    "begin", "  Check(What, PInt64(@Known)^, PInt64(@Unknown)^, Expected);", "end;", "",
                    "procedure CheckConstCurrency(const What: string; Value: Currency; Expected: Int64);", "begin",
                    "  CheckCurrency(What, Value, Value, Expected);", "end;", ""]
        body, calls = [], []

        def part(functions, lines, label):
            body.extend(functions + [""])
            for start in range(0, len(lines), 50):
                body.extend(["procedure %s%d;" % (label, start // 50 + 1), "begin"] +
                            ["  " + line for line in lines[start:start + 50]] + ["end;", ""])
                calls.append("  %s%d;" % (label, start // 50 + 1))

        split = money if isinstance(money, tuple) else (len(self.functions), len(self.checks)) if money else (0, 0)
        if money:
            part(self.functions[:split[0]], self.checks[:split[1]], "Amounts")
            if guarded:
                body.append("{$endif}")
                calls = guard[:1] + calls + ["{$endif}"]
        if len(self.functions) > split[0]:
            part(self.functions[split[0]:], self.checks[split[1]:], "Numbers")
        out += body + ["begin", "  Zero := ParamCount;"] + calls + [
            "  if Wrong > 0 then", "  begin", "    WriteLn(Wrong, ' of ', Count, ' uses are wrong');", "    Halt(1);",
            "  end;", "  WriteLn('quotuse ok, ', Count, ' uses');", "end."]
        return "\n".join(out) + "\n"


def full_program(name, checks, seed):
    program = Program(seed)
    title = "{ written by scripts/quotient-uses.py write %s%s --seed %d }" % (name, " --checks" if checks else "", seed)
    if name == "amounts":
        program.add_amounts(amounts(program.random), False)
        return program.source(title, "quotientuses", checks, True, False)
    money = name == "currency"
    program.add(name, checks, None, (None,) + (MONEY_FIXED if money else FIXED), 5, False)
    return program.source(title, "quotientuses", checks, money)


def smoke_program():
    program = Program(1)
    chosen = ("Int64(SmallInt(X))", "Int64(SmallInt(Trunc(X)))", "Int64(LongWord(X))+1", "Int64(LongWord(Trunc(X)))+1",
              "(X)+B", "(X)*(-3)", "(X) div 3", "Ord((X)>0)",
              "Ord((X)*2>%s)", "Ord((X)*2<%s)")
    split = None
    for name in ("currency", "below", "positive"):
        money = name == "currency"
        texts = {text for text, _, _ in uses(name)
                 for want in chosen if re.fullmatch(re.escape(want).replace("%s", ".*"), text)}
        fixed = (SCALE, -SCALE, 3 * SCALE) if money else (1, -1, 3)
        program.add(name, True, texts, (None,) + fixed, 1, True)
        split = split or (len(program.functions), len(program.checks))
    title = ("{ %OPT=-O2 }"
             "\n{ Uses quotients and remainders of Currency numbers and of ranges that need 64 bits: converted, in a"
             "\n  sum, a product, a comparison and a second division, with constants, with known numbers and with ones"
             "\n  the compiler cannot know (patches 0412 and 0414, issues #272 and #273). Prints quotuse ok, or what is"
             "\n  wrong. Written by scripts/quotient-uses.py smoke, whose run command tries far more: do not edit it"
             "\n  here. }")
    return program.source(title, "smokequotuse", True, split)


def build_and_run(directory, name, checks, level, seed, arguments):
    source = full_program(name, checks, seed)
    label = "%s %s %s" % (name, "with checks" if checks else "without checks", level)
    where = os.path.join(directory, "%s%d%s" % (name, checks, level))
    os.mkdir(where)
    with open(os.path.join(where, "quotientuses.pas"), "w") as file:
        file.write(source)
    program = os.path.join(where, "quotientuses" + arguments.suffix)
    built = subprocess.run(arguments.compiler + [level, "-FE" + where, "-o" + program,
                                                 os.path.join(where, "quotientuses.pas")],
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
    if built.returncode or not os.path.exists(program):
        errors = [line for line in built.stdout.splitlines() if "Error" in line or "Fatal" in line]
        return False, 0, "%s: does not compile\n  %s" % (label, "\n  ".join(errors[:5] or ["no message"]))
    ran = subprocess.run(arguments.runner.split() + [program], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                         text=True, errors="replace")
    os.remove(program)
    lines = ran.stdout.split("\n")
    done = re.search(r"^quotuse ok, (\d+) uses", ran.stdout, re.MULTILINE)
    if ran.returncode or not done:
        return False, 0, "%s: exit %d\n  %s" % (label, ran.returncode, "\n  ".join(lines[:22]))
    return True, int(done[1]), label


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    write = commands.add_parser("write")
    write.add_argument("name", choices=PROGRAMS)
    write.add_argument("--checks", action="store_true")
    write.add_argument("--seed", type=int, default=1)
    commands.add_parser("smoke")
    run = commands.add_parser("run")
    run.add_argument("--runner", default="", help="starts each program, for example qemu-aarch64-static")
    run.add_argument("--suffix", default="", help="of a program's name, for example .exe or .wasm")
    run.add_argument("--jobs", type=int, default=os.cpu_count())
    run.add_argument("--seed", type=int, default=1)
    run.add_argument("--type", action="append", choices=PROGRAMS)
    run.add_argument("compiler", nargs="+")
    arguments = parser.parse_args()
    if arguments.command == "write":
        sys.stdout.write(full_program(arguments.name, arguments.checks, arguments.seed))
        return 0
    if arguments.command == "smoke":
        sys.stdout.write(smoke_program())
        return 0
    good, programs, total = True, 0, 0
    with tempfile.TemporaryDirectory() as directory, \
            concurrent.futures.ThreadPoolExecutor(arguments.jobs) as pool:
        waiting = [pool.submit(build_and_run, directory, name, checks, level, arguments.seed, arguments)
                   for name in arguments.type or PROGRAMS for checks in (False, True) for level in ("-O-", "-O4")]
        for task in waiting:
            right, count, text = task.result()
            programs += 1
            total += count
            if not right:
                good = False
                print(text)
    print("%s: %d programs, %d uses" % ("ok" if good else "failed", programs, total))
    return 0 if good else 1


if __name__ == "__main__":
    sys.exit(main())
