#!/usr/bin/env python3
"""Calculations with Currency constants, compared with exact arithmetic.

The compiler calculates constants in the source itself. This script writes calculations with one or two operators on
amounts such as 2.5, -0.0001 and the lowest and highest Currency, and on whole and floating-point numbers. It compares
the result with the exact one, which Python calculates with fractions. Variables cannot tell this: a result that does
not fit wraps with them, and a constant calculation has to be refused then, with and without overflow checks.

  currency-constants.py [--runner CMD] [--suffix .exe] [--compile-only] -- FPC OPTION ...
      builds the calculations with $Q- and $Q+ and runs them. A calculation is wrong if it compiles although its result
      does not fit into a Currency, if it is refused although the result fits, or if the result is not the exact one to
      four decimals. The last of these can be rounded or cut off. Each calculation is also the value of a named constant
      and of a default parameter. Some constants go through a typed constant, a field or an element of one, a parameter
      and a result too. On a 64-bit processor, the script also looks up the amounts of some named constants in the debug
      information. It exits with 1 if anything is wrong.

Where a Currency is an Int64, every step of a calculation is one, so each has to fit. A quotient is a Double there,
and can be wrong by the precision of that type. So is a source number with a fraction: 922337203685477.5809 becomes
the same Double as the highest Currency, and compiles there. This is a known limit, and not in the list of
calculations.
"""
import argparse
import fractions
import os
import re
import shlex
import subprocess
import sys
import tempfile

Q = fractions.Fraction
LOWEST, HIGHEST = Q(-2**63, 10000), Q(2**63 - 1, 10000)
AMOUNTS = {"L": LOWEST, "H": HIGHEST, "T": Q(9 * 10**14), "S": Q(-3 * 10**7), "K": Q(3 * 10**7), "N": Q(5, 2),
           "Z": Q(-1, 10000), "O": Q(1),
           "D": Q(9007199254740993, 10000)}  # no Double holds the last one exactly
NUMBERS = {"3": Q(3), "(-2)": Q(-2), "1000": Q(1000), "Low(Int64)": Q(-2**63), "High(Int64)": Q(2**63 - 1),
           "High(QWord)": Q(2**64 - 1)}
FLOATS = {"0.1": Q(1, 10), "3.5": Q(7, 2), "1E10": Q(10**10)}
# a constant as the value of something else than a variable: %s is its text
PLACES = {
    "a named constant": ("const P%d = %s; procedure Q%d; begin C := P%d; Show(%d, C); end;", "Q%d;"),
    "a default parameter": ("procedure P%d(C: Currency = %s); begin Show(%d, C); end;", "P%d;"),
    "a typed constant": ("const P%d: Currency = %s; procedure Q%d; begin Show(%d, P%d); end;", "Q%d;"),
    "a field": ("const P%d: TPair = (A: 1; B: %s); procedure Q%d; begin Show(%d, P%d.B); end;", "Q%d;"),
    "an element": ("const P%d: array[0..1] of Currency = (1, %s); procedure Q%d; begin Show(%d, P%d[1]); end;", "Q%d;"),
    "a parameter": ("procedure P%d(C: Currency); begin Show(%d, C); end; procedure Q%d; begin P%d(%s); end;", "Q%d;"),
    "a result": ("function P%d: Currency; begin P%d := %s; end; procedure Q%d; begin Show(%d, P%d); end;", "Q%d;"),
    "an open array": ("procedure P%d(const C: array of Currency); begin Show(%d, C[0]); end; "
                      "procedure Q%d; begin P%d([%s]); end;", "Q%d;"),
}
PLACED = (("1000000000000000", Q(10**15)), ("T + T", Q(18 * 10**14)), ("T * 3", Q(27 * 10**14)),
          ("-T - T", Q(-18 * 10**14)), ("-1E300", Q(-10**300)), ("High(Int64)", Q(2**63 - 1)),
          ("922337203685477", Q(922337203685477)), ("922337203685477.5807", HIGHEST),
          ("-922337203685477.5808", LOWEST), ("T + 22337203685477", Q(922337203685477)),
          ("T * O", Q(9 * 10**14)))
EVERYWHERE = ("a named constant", "a default parameter")  # the places for every calculation
# named constants and their amounts times 10000. A quotient is no Currency where that is an Int64
IN_DEBUG_INFORMATION = {
    "DebugHighest": ("Currency(922337203685477.5807)", 2**63 - 1),
    "DebugLowest": ("Currency(-922337203685477.5808)", -2**63),
    "DebugExact": ("Currency(900719925474.0993)", 9007199254740993), "DebugProduct": ("Currency(7.5) * 3", 225000),
    "DebugQuotient": ("Currency(922337203685477.5807) / Currency(1)", 2**63 - 1)}
LIMIT = 120  # seconds for a compiler or a program


def fits(value):
    return LOWEST <= value <= HIGHEST


class Calculation:
    def __init__(self, text, value, steps=(), places=None, quotient=False):
        self.text, self.value, self.place = text, value, places
        self.steps = list(steps)  # the values of the earlier steps
        self.quotient = quotient  # there is a / in it

    def has_to_fit(self, whole):
        return fits(self.value) and (not whole or all(map(fits, self.steps)))

    def tolerance(self, whole):
        if not self.quotient:
            return Q(1)
        return 1 + (max(map(abs, [self.value] + self.steps)) * 10000 / 2**51 if whole else 1)


def calculate(operator, a, b):
    if operator == "+":
        return a + b
    if operator == "-":
        return a - b
    if operator == "*":
        return a * b
    if operator == "/":
        return a / b
    quotient = Q(int(a / b))
    return quotient if operator == "div" else a - b * quotient


def as_step(value, operator):
    """What the next step begins with where a Currency is an Int64: a Double, or the product cut off to 4 decimals."""
    return Q(float(value)) if operator == "/" else Q(int(value * 10000), 10000)


def calculations(whole):
    result = []
    for a, x in AMOUNTS.items():
        result += [Calculation("-" + a, -x), Calculation("Abs(%s)" % a, abs(x)), Calculation("-(-%s)" % a, x, [-x])]
        for b, y in {**AMOUNTS, **NUMBERS, **FLOATS}.items():
            for operator in ("+", "-", "*", "/") + (("div", "mod") if whole and b not in FLOATS and fits(y) else ()):
                text, value, quotient = "%s %s %s" % (a, operator, b), calculate(operator, x, y), operator == "/"
                result.append(Calculation(text, value, quotient=quotient))
                if b not in AMOUNTS:
                    result.append(
                        Calculation("%s %s %s" % (b, operator, a), calculate(operator, y, x), quotient=quotient))
                if b in "TNO":
                    step = as_step(value, operator) if whole else value
                    for next_operator, c in (("+", "T"), ("-", "T"), ("*", "N")):
                        next_value = calculate(next_operator, step, AMOUNTS[c])
                        if quotient and next_operator == "*" and abs(abs(next_value) - HIGHEST) < 1:
                            continue  # too close to the limit to say which
                        result.append(Calculation("(%s) %s %s" % (text, next_operator, c), next_value, [value],
                                                  quotient=quotient))
    result += [Calculation(calculation.text, calculation.value, calculation.steps, place, calculation.quotient)
               for place in EVERYWHERE for calculation in result]
    for place in PLACES:
        result += [Calculation(text, value, places=place) for text, value in PLACED]
    return result


def source(alive, switch):
    lines = ["{$mode objfpc}{$Q%s}" % switch, "program Constants;", "const",
             "{$ifdef FPC_CURRENCY_IS_INT64} L = Low(Currency); H = High(Currency);",
             "{$else} L = Currency(-922337203685477.5808); H = Currency(922337203685477.5807);{$endif}",
             "T = Currency(900000000000000); S = Currency(-30000000); K = Currency(30000000); N = Currency(2.5);",
             "Z = Currency(-0.0001); O = Currency(1); D = Currency(900719925474.0993);",
             "type TPair = record A: LongInt; B: Currency; end;",
             "var C: Currency;",
             "procedure Show(Number: LongInt; const V: Currency); begin WriteLn(Number, ' ', PInt64(@V)^); end;"]
    line_of, calls, open_routine = {}, [], 0
    for number, calculation in alive:
        if calculation.place:
            declaration, call = PLACES[calculation.place]
            values = iter(re.findall("%[ds]", declaration))
            lines.append(declaration % tuple(calculation.text if value == "%s" else number for value in values))
            line_of[len(lines)] = number
            calls.append((call % number, number))
    routine = [(number, calculation) for number, calculation in alive if not calculation.place]
    for start in range(0, len(routine), 100):
        open_routine += 1
        lines.append("procedure R%d; begin" % open_routine)
        for number, calculation in routine[start:start + 100]:
            lines.append("C := %s; Show(%d, C);" % (calculation.text, number))
            line_of[len(lines)] = number
        lines.append("end;")
        calls.append(("R%d;" % open_routine, None))
    lines.append("begin")
    for call, number in calls:
        lines.append(call)
        line_of[len(lines)] = number  # the compiler refuses a default parameter where it is used
    return "\n".join(lines + ["end."]) + "\n", line_of


def compile_source(text, arguments, directory, options=()):
    with open(os.path.join(directory, "constants.pas"), "w", encoding="ascii") as file:
        file.write(text)
    program = os.path.join(directory, "constants" + arguments.suffix)
    run = subprocess.run(arguments.compiler + ["-FE" + directory, "-o" + program, *options,
                                               os.path.join(directory, "constants.pas")],
                         stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=LIMIT, text=True, errors="replace",
                         check=False)
    return run.returncode, run.stdout, program


def check(switch, whole, arguments, directory):
    alive = list(enumerate(calculations(whole)))
    wrong, refused = [], []
    while True:
        text, line_of = source(alive, switch)
        code, output, program = compile_source(text, arguments, directory, ["-Se2000"])
        lines = {int(line) for line in re.findall(r"constants\.pas\((\d+),\d+\) (?:Error|Fatal)", output)}
        numbers = {line_of.get(line) for line in lines} - {None}
        if code == 0:
            break
        if not numbers:
            sys.exit("the compiler stopped:\n" + output[-1500:])
        refused += [calculation for number, calculation in alive if number in numbers]
        alive = [(number, calculation) for number, calculation in alive if number not in numbers]
    for calculation in refused:
        if calculation.has_to_fit(whole):
            wrong.append((calculation, "is refused, but is %s" % float(calculation.value)))
    results = {}
    if not arguments.compile_only:
        run = subprocess.run(shlex.split(arguments.runner) + [program], stdin=subprocess.DEVNULL,
                             stdout=subprocess.PIPE, timeout=LIMIT, text=True, check=False)
        lines = [line.split() for line in run.stdout.split("\n")]
        results = {int(line[0]): int(line[1]) for line in lines if len(line) == 2}
    for number, calculation in alive:
        if not calculation.has_to_fit(whole):
            wrong.append((calculation, "compiles, but does not fit"))
        elif not arguments.compile_only and number not in results:
            wrong.append((calculation, "has no result"))
        elif not arguments.compile_only:
            exact = calculation.value * 10000
            difference = abs(results[number] - exact)
            if difference and difference >= calculation.tolerance(whole):
                wrong.append((calculation, "is %d / 10000 instead of %s" % (results[number], float(exact))))
    print("$Q%s: %d calculations, %d refused, %d wrong" % (switch, len(alive) + len(refused), len(refused), len(wrong)))
    for calculation, reason in wrong:
        print("  %s%s %s" % (calculation.text, " as " + calculation.place if calculation.place else "", reason))
    return len(wrong)


def debug_numbers(text, name):
    """The numbers of the assembler directives after a name of the debug information, LEB128 bytes put together."""
    result = set()
    lines = re.split(r'\.ascii\s+"%s\\0+"' % name, text, maxsplit=1)[-1].split("\n")[1:6]
    for line in lines:
        match = re.fullmatch(r"\s*\.\w+\s+(-?\d+(?:,-?\d+)*)\s*", line)
        if match:
            numbers = [int(number) for number in match[1].split(",")]
            result |= {number % 2**64 for number in numbers}
            result.add(sum((number & 127) << 7 * place for place, number in enumerate(numbers)) % 2**64)
    return result


def check_debug_information(whole, arguments, directory):
    """Named constants in the debug information of a 64-bit processor."""
    constants = {name: constant for name, constant in IN_DEBUG_INFORMATION.items()
                 if not (whole and name == "DebugQuotient")}
    code, output, _ = compile_source("\n".join(
        ["{$ifndef CPU64}{$fatal 32 bits}{$endif}", "program Constants;", "const"] +
        ["%s = %s;" % (name, text) for name, (text, _) in constants.items()] +
        ["var C: Currency;", "begin"] + ["C := %s;" % name for name in constants] + ["end."]),
                                     arguments, directory, ["-gw3", "-al", "-s"])
    if "32 bits" in output:
        return 0
    if code:
        sys.exit("the compiler stopped:\n" + output[-1500:])
    with open(os.path.join(directory, "constants.s"), encoding="latin1") as file:
        text = file.read()
    wrong = [name for name, (_, amount) in constants.items() if amount % 2**64 not in debug_numbers(text, name)]
    print("debug information: %d constants, %d wrong" % (len(constants), len(wrong)))
    for name in wrong:
        print("  " + constants[name][0])
    return len(wrong)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--runner", default="", help="starts each program, for example qemu-aarch64-static")
    parser.add_argument("--suffix", default="", help="of a program's name, for example .exe or .wasm")
    parser.add_argument("--compile-only", action="store_true", help="only check what is refused")
    parser.add_argument("compiler", nargs="+")
    arguments = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="currency-constants-") as directory:
        code, output, _ = compile_source("{$ifdef FPC_CURRENCY_IS_INT64}{$fatal whole numbers}{$endif} begin end.\n",
                                         arguments, directory)
        whole = "whole numbers" in output
        if code and not whole:
            sys.exit("the compiler stopped:\n" + output[-1500:])
        print("a Currency is %s" % ("an Int64" if whole else "a floating-point number"))
        wrong = sum(check(switch, whole, arguments, directory) for switch in "-+")
        sys.exit(1 if wrong + check_debug_information(whole, arguments, directory) else 0)


if __name__ == "__main__":
    main()
