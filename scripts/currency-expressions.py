#!/usr/bin/env python3
"""Random expressions with Currency, compared with exact arithmetic.

currency-constants.py and currency-rates.py try a list of forms. This script puts calculations together at random, up
to three levels deep: + - * / and minus, Abs, Sqr, Sqrt, Frac and Int, with Currency variables, typed and named
constants and inline functions, with numbers in the source, and with Double and LongInt variables. It stores a result
in a Currency and compares two results, and Python calculates both with fractions. So it finds a form nobody thought of.

  currency-expressions.py [--runner CMD] [--suffix .exe] [--seed N] [--count N] [--programs N] [--level -O2]...
                          [--examples N] -- FPC OPTION ...
      builds and runs N programs with N calculations each, with -O-, -O2 and -O4, and exits with 1 if one is wrong.

It is only for systems where a Currency is an Int64. What is right there:
- a calculation with Currency, whole numbers and numbers with at most four decimals is a Currency. It is the nearest
  amount, and steps keep their digits
- any other result is a Double. It is rounded to an amount before a comparison with a Currency or such a number
- a quotient is rounded only before a comparison with a Currency, because One / 3 > 0 has to be true
Results stay below 1E9. One is not checked if the last digits of a Double decide it, or a LongInt divided by a number,
which the compiler can calculate as a Single.
"""
import argparse
import concurrent.futures
import decimal
import fractions
import operator
import os
import random
import re
import shlex
import subprocess
import sys
import tempfile

Q = fractions.Fraction
decimal.getcontext().prec = 50
AMOUNTS = ("0.0001 0.01 0.07 0.15 1.1 1.19 1.055 2.5 3 5.25 7 9.99 10.0001 19.99 99.95 115 250.75 1234.5678 "
           "9876.5432").split()
NUMBERS = "0.00001 1.123456 0.333333 1.0553321 18.18812 2.00005 0.00006 1.50125".split()
DOUBLES = "1.19 0.07 1.055 0.5 1.123456 3.5 0.0825".split()
WHOLE = "0 1 2 3 7 12 100 1000".split()
# how a Currency gets into an expression
CURRENCY = {"V": "var %s: Currency = %s;", "T": "{$J-}const %s: Currency = %s;{$J+}", "N": "const %s = Currency(%s);",
            "F": "function %s: Currency; inline; begin Result := %s; end;"}
COMPARE = {"=": operator.eq, "<>": operator.ne, "<": operator.lt, "<=": operator.le, ">": operator.gt,
           ">=": operator.ge}
LIMIT = 120  # seconds for a compiler or a program


class Node:
    """A part of an expression. The kind is currency, result, quotient, double, whole or number (in the source)."""
    def __init__(self, text, kind, value, *parts):
        self.text, self.kind, self.value = text, kind, value
        self.largest = max([abs(value)] + [part.largest for part in parts])

    def is_amount(self):
        return self.kind in ("currency", "whole") or self.kind == "number" and (self.value * 10000).denominator == 1

    def amounts(self):
        """The amounts, times 10000, that this can become: two if the digits of a Double don't tell which one."""
        exact = self.value * 10000
        error = max(self.largest, Q(1, 1000)) * Q(30, 10**12)
        low, high = ((exact + step + Q(1, 2)).__floor__() for step in (-error, error))
        return set(range(high - 1 if (exact - Q(1, 2)).denominator == 1 else low, high + 1))


class Generator:
    def __init__(self, seed):
        self.random, self.declarations = random.Random(seed), []

    def declare(self, letter, text, value):
        name = "%s%d" % (letter, len(self.declarations))
        self.declarations.append(text % (name, value))
        return name

    def leaf(self):
        choice = self.random.random()
        if choice < 0.55:
            value = self.random.choice(AMOUNTS)
            if self.random.random() < 0.4:
                value = "%.4f" % (self.random.random() * 10 ** self.random.randint(0, 4))
            form = self.random.choice("VVVTNF")
            return Node(self.declare(form, CURRENCY[form], value), "currency", Q(value))
        if choice < 0.76:
            value = self.random.choice(NUMBERS if choice > 0.68 else [v for v in AMOUNTS if "." in v])
            return Node(value, "number", Q(value))
        if choice < 0.88:
            value = self.random.choice(DOUBLES)
            return Node(self.declare("D", "var %s: Double = %s;", value), "double", Q(float(value)))
        value = self.random.choice(WHOLE)
        text = value if choice < 0.94 else self.declare("I", "var %s: LongInt = %s;", value)
        return Node(text, "whole", Q(value))

    def expression(self, depth):
        if not depth or self.random.random() < 0.15:
            return self.leaf()
        while True:
            node = self.function(depth) if self.random.random() < 0.16 else self.calculation(depth)
            if node and abs(node.value) < 10**9:
                return node

    def function(self, depth):
        part = self.expression(depth - 1)
        name = self.random.choice(["-", "-", "Abs", "Abs", "Abs", "Sqr", "Sqrt", "Frac", "Int"])
        text = "(-%s)" % part.text if name == "-" else "%s(%s)" % (name, part.text)
        if part.kind in ("whole", "number"):
            return None
        if name in ("-", "Abs"):
            return Node(text, part.kind, -part.value if name == "-" else abs(part.value), part)
        if part.kind == "currency" and (part.value * 10000).denominator != 1:
            return None  # the function gets the rounded amount
        value = part.value
        if name == "Sqr":
            value *= value
        elif name == "Sqrt":
            if value < 0:
                return None
            value = Q((decimal.Decimal(value.numerator) / value.denominator).sqrt())
        else:
            if value.denominator != 1 and abs(value - round(value)) < Q(1, 10**9):
                return None
            value = Q(int(value)) if name == "Int" else value - int(value)
        return Node(text, "double" if part.kind == "double" else "result", value, part)

    def calculation(self, depth):
        a, b = self.expression(depth - 1), self.expression(depth - 1)
        sign = self.random.choice("++--***//")
        kinds = {a.kind, b.kind}
        if kinds == {"number"} or sign == "/" and (abs(b.value) < Q(1, 1000) or kinds <= {"whole", "number"}):
            return None
        value = {"+": operator.add, "-": operator.sub, "*": operator.mul, "/": operator.truediv}[sign](a.value, b.value)
        if value and abs(value) < Q(1, 10**7):
            return None
        if sign == "/":
            kind = "quotient" if kinds & {"currency", "result", "quotient"} else "double"
        elif kinds == {"whole"}:
            kind = "whole"
        elif "currency" in kinds and a.is_amount() and b.is_amount():
            kind = "currency"
        else:
            kind = "result" if kinds & {"currency", "result"} else "quotient" if "quotient" in kinds else "double"
        return Node("(%s %s %s)" % (a.text, sign, b.text), kind, value, a, b)

    def near(self, node):
        """A Currency or a number that is the amount of a node, or the next one."""
        amount = next(iter(node.amounts())) + self.random.choice([0, 0, 0, 1, -1])
        text = "%s%d.%04d" % ("-" * (amount < 0), abs(amount) // 10000, abs(amount) % 10000)
        if amount < 0 or self.random.random() < 0.5:
            return Node(self.declare("V", CURRENCY["V"], text), "currency", Q(amount, 10000))
        return Node(text, "number", Q(amount, 10000))


def compare(a, b, sign):
    """The result of a comparison, or None if the last digits of a Double decide it."""
    def value(node):
        return Q(next(iter(node.amounts())), 10000) if node.kind == "currency" else node.value

    rounds = {a.kind, b.kind} == {"currency", "quotient"} or any(
        node.kind == "result" and (other.kind != "number" or other.is_amount()) for node, other in ((a, b), (b, a)))
    if any(len(node.amounts()) > 1 for node in (a, b) if rounds or node.kind == "currency"):
        return None
    if rounds:
        return COMPARE[sign](*(next(iter(node.amounts())) for node in (a, b)))
    x, y = value(a), value(b)
    if not {a.kind, b.kind} <= {"currency", "whole"} and abs(x - y) <= max(a.largest, b.largest, 1) * Q(1, 10**14):
        return None
    return COMPARE[sign](x, y)


def make_program(count, seed):
    """The source of a program, and the text and the right results of each of its calculations."""
    generator, tests, bodies = Generator(seed), [], []
    while len(tests) < count:
        node = generator.expression(generator.random.choice([1, 2, 2, 3]))
        if node.kind in ("whole", "number"):
            continue
        sign, choice = generator.random.choice(list(COMPARE)), generator.random.random()
        if choice < 0.4:
            text, right = "C := %s" % node.text, node.amounts()
            body = "%s; Show(%d, PInt64(@C)^);" % (text, len(tests))
        elif choice < 0.65 and node.kind != "double":
            text, right = "%s %s C after C := it" % (node.text, sign), {int(COMPARE[sign](0, 0))}
            body = "C := %s; Show(%d, Ord(%s %s C));" % (node.text, len(tests), node.text, sign)
        else:
            other = generator.near(node) if generator.random.random() < 0.4 else generator.expression(
                generator.random.choice([0, 0, 1, 2]))
            a, b = generator.random.sample([node, other], 2)
            result = compare(a, b, sign)
            if result is None:
                continue
            text, right = "%s %s %s" % (a.text, sign, b.text), {int(result)}
            body = "Show(%d, Ord(%s));" % (len(tests), text)
        bodies.append("procedure P%d; begin %s end;" % (len(tests), body))
        tests.append((text, right))
    lines = ["{$ifndef FPC_CURRENCY_IS_INT64}{$fatal a Currency is a floating-point number here}{$endif}",
             "{$mode objfpc}{$inline on}", "program Expressions;", *generator.declarations, "var C: Currency;",
             "procedure Show(Number: LongInt; Value: Int64); begin WriteLn(Number, ' ', Value); end;", *bodies, "begin"]
    return "\n".join(lines + ["P%d;" % number for number in range(count)] + ["end."]) + "\n", tests


def check(seed, level, arguments):
    """How many calculations of a program there are, and the wrong ones."""
    text, tests = make_program(arguments.count, seed)
    with tempfile.TemporaryDirectory(prefix="currency-expressions-") as directory:
        source, program = (os.path.join(directory, "expressions" + s) for s in (".pas", arguments.suffix))
        with open(source, "w", encoding="ascii") as file:
            file.write(text)
        run = subprocess.run(arguments.compiler + [level, "-FE" + directory, "-o" + program, source],
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=LIMIT, check=False)
        if run.returncode:
            raise RuntimeError("seed %d, %s: the compiler stopped:\n%s" % (
                seed, level, run.stdout.decode(errors="replace")[-1500:]))
        run = subprocess.run(shlex.split(arguments.runner) + [program], stdin=subprocess.DEVNULL,
                             stdout=subprocess.PIPE, timeout=LIMIT, check=False, text=True)
    results = dict(map(int, line.split()) for line in run.stdout.splitlines())
    wrong = []
    for number, (calculation, right) in enumerate(tests):
        if results.get(number) not in right:
            names = set(re.findall(r"\b[VTNFDI]\d+\b", calculation))
            used = [line for line in text.splitlines()
                    if not line.startswith("procedure") and names & set(re.findall(r"\w+", line)[1:3])]
            wrong.append("%s: %s is %s instead of %s, with %s" % (
                level, calculation, results.get(number), " or ".join(map(str, sorted(right))), " ".join(used)))
    return len(tests), wrong


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--runner", default="", help="starts each program, for example qemu-aarch64-static")
    parser.add_argument("--suffix", default="", help="of a program's name, for example .exe")
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("--count", type=int, default=1000)
    parser.add_argument("--programs", type=int, default=5)
    parser.add_argument("--level", action="append", help="-O-, -O2 and -O4 if there is none, as --level=-O2")
    parser.add_argument("--examples", type=int, default=20)
    parser.add_argument("compiler", nargs="+")
    arguments = parser.parse_args()
    levels = arguments.level or ["-O-", "-O2", "-O4"]
    jobs = [(arguments.seed * 1000 + number, level) for number in range(arguments.programs) for level in levels]
    with concurrent.futures.ThreadPoolExecutor(2) as pool:
        try:
            results = list(pool.map(lambda job: check(*job, arguments), jobs))
        except RuntimeError as error:
            sys.exit(str(error))
    wrong = [line for _, lines in results for line in lines]
    print("%d results, seed %d: %d wrong" % (sum(count for count, _ in results), arguments.seed, len(wrong)))
    for line in wrong[:arguments.examples]:
        print("  " + line)
    return bool(wrong)


if __name__ == "__main__":
    sys.exit(main())
