#!/usr/bin/env python3
"""Currency calculations with rates such as 1.19, compared with whole-number arithmetic.

A rate has no exact Double, so Net * 1.1 and the amount that it should be can be two neighbouring Doubles. This script
writes a program that calculates with random amounts and ten rates, each as a number in the source, as a named
constant and as a Double variable: products, sums, quotients and two steps. It stores each result in a Currency,
compares it with the right amount and with its neighbours in all six ways, and compares it with a Double that has the
same calculation. Python calculates the same with whole numbers. Only the nearest amount is right. In the middle
between two it is the even one for a single product with a number in the source, and either of them for the other
calculations.

  currency-rates.py [--runner CMD] [--suffix .exe] [--count N] [--seed N] [--save FILE] [--compare FILE] [--examples N]
                    -- FPC OPTION ...
      runs each calculation with N amounts of each size, and prints how many results are wrong: first those where
      every step stays below 100 billion, then the others. A Double has about 16 digits. So where a Currency is an
      Int64, steps with larger amounts lose some. Below that, a result can still be so close to the middle of two
      amounts that a Double cannot tell which one is nearer. These are counted apart.
      --save writes down which results are wrong, and --compare prints those that were right in the run of that file,
      for example one with an older compiler, and those that only that run had wrong. It needs the same --count and
      --seed. --examples shows N of each kind.
      The script exits with 1 if a result below 100 billion is wrong, or, with --compare, if it is only wrong now.
      Where a Currency is an Int64, a product or sum with a number in the source is exact with larger amounts too, so a
      wrong one of these counts as well.

For Linux and macOS on x86, where a Currency is a floating-point number, a comparison uses all digits of a calculation.
So there are wrong ones, and the script is for comparing two compilers.
On m68k, the processor calculates with 80 bits, so the comparison with a Double is left out.
"""
import argparse
import collections
import fractions
import os
import random
import shlex
import struct
import subprocess
import sys
import tempfile

Q = fractions.Fraction
RATES = ["1.19", "1.1", "1.07", "0.07", "1.17", "0.0825", "0.15", "1.055", "0.5", "2"]
LIMIT = 2 ** 63 - 1
# the largest amounts, and how many decimals they have
SIZES = [(top, decimals) for top in (10 ** 2, 10 ** 5, 10 ** 9, 10 ** 14) for decimals in (2, 4)]
# expression, exact result with amounts a and b, a whole number q and the rate r, and if it is one product that is
# rounded as a whole number, where a tie becomes the even one
FORMS = [
    ("A * {r}", lambda a, b, q, r: a * r, True),
    ("{r} * A", lambda a, b, q, r: a * r, True),
    ("-(A * {r})", lambda a, b, q, r: -a * r, True),
    ("A + {r}", lambda a, b, q, r: a + r, True),
    ("A - {r}", lambda a, b, q, r: a - r, True),
    ("A / {r}", lambda a, b, q, r: a / r, False),
    ("A * {r} + B", lambda a, b, q, r: a * r + b, False),
    ("B - A * {r}", lambda a, b, q, r: b - a * r, False),
    ("(A + B) * {r}", lambda a, b, q, r: (a + b) * r, True),
    ("Q * A * {r}", lambda a, b, q, r: q * a * r, True),
    ("A * {r} * {r}", lambda a, b, q, r: a * r * r, False),
    ("A * {r} * Q", lambda a, b, q, r: a * r * q, False),
    ("QC * (A * {r})", lambda a, b, q, r: a * r * q, False),
    ("(A * {r} + B) * Q", lambda a, b, q, r: (a * r + b) * q, False),
    ("-(B - A * {r}) * QC", lambda a, b, q, r: (a * r - b) * q, False),
    ("A * {r} + B * {r}", lambda a, b, q, r: (a + b) * r, False),
    ("A * {r} - B * {r} + B", lambda a, b, q, r: (a - b) * r + b, False),
    ("Abs(A * {r}) * Q", lambda a, b, q, r: abs(a) * r * q, False),
    ("A * {r} / Q", lambda a, b, q, r: a * r / q, False),
    ("A / 100 * {r}", lambda a, b, q, r: a * r / 100, False),
    ("A * {r} * RV", lambda a, b, q, r: a * r * Q("1.1"), False),
    ("A * {r} + B * RV", lambda a, b, q, r: a * r + b * Q("1.1"), False),
]
KINDS = [("number", "{}"), ("named constant", "N{}"), ("Double variable", "V{}")]
# = <> < > <= >= from the lowest bit, for a smaller, an equal and a larger result
MASKS = {-1: 0b010110, 0: 0b110001, 1: 0b101010}


def program(calculations):
    out = ["{$mode objfpc}{$q-}{$r-}", "program rates;", "const"]
    out += ["  N%d = %s;" % (i, r) for i, r in enumerate(RATES)]
    out += ["var", "  A, B, G, QC, R: Currency; Q: Int64; X: Double; M: Byte; Count, I: LongInt; F, O: file;",
            "  RV: Double = 1.1;"]
    out += ["  V%d: Double = %s;" % (i, r) for i, r in enumerate(RATES)]
    out += ["  Inp: array[0..3] of Int64; Res: packed record V: Int64; M: Byte; end;",
            "procedure Get; begin BlockRead(F, Inp, 32); PInt64(@A)^ := LEtoN(Inp[0]); PInt64(@B)^ := LEtoN(Inp[1]);",
            "  Q := LEtoN(Inp[2]); QC := Q; PInt64(@G)^ := LEtoN(Inp[3]); end;",
            "procedure Put; begin Res.V := NtoLE(PInt64(@R)^); Res.M := M; BlockWrite(O, Res, 9); end;"]
    for i, text in enumerate(calculations):
        out += ["procedure P%d; begin R := %s; M := Ord(%s = G) or Ord(%s <> G) shl 1 or Ord(%s < G) shl 2 or" % (
            i, text, text, text, text),
                "  Ord(%s > G) shl 3 or Ord(G >= %s) shl 4 or Ord(G <= %s) shl 5;" % (text, text, text),
                "  X := %s; M := M or Ord({$ifdef CPUM68K} True or {$endif} (X = %s)) shl 6 or Ord(R = %s) shl 7;" % (
                    text, text, text), "end;"]
    out += ["begin", "  Count := %d;" % COUNT, "  FileMode := 0; Assign(F, ParamStr(1)); Reset(F, 1);",
            "  FileMode := 2; Assign(O, ParamStr(2)); Rewrite(O, 1);"]
    out += ["  for I := 1 to Count do begin Get; P%d; Put; end;" % i for i in range(len(calculations))]
    return "\n".join(out + ["  Close(O);", "end.", ""])


def values(exact, even):
    """The whole number nearest to an exact result. At a tie, it is the even one, or both are right."""
    low = exact.numerator // exact.denominator
    rest = exact - low
    if rest == Q(1, 2):
        return {low + low % 2} if even else {low, low + 1}
    return {low + (rest > Q(1, 2))}


def around(exact, error):
    """The two whole numbers around an exact result if its middle is no further away than an error, or nothing."""
    low = exact.numerator // exact.denominator
    return {low, low + 1} if abs(exact - low - Q(1, 2)) <= error else set()


def main():
    global COUNT
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--runner", default="")
    parser.add_argument("--suffix", default="")
    parser.add_argument("--count", type=int, default=100)
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("--save")
    parser.add_argument("--compare")
    parser.add_argument("--examples", type=int, default=0)
    parser.add_argument("fpc", nargs="+")
    args = parser.parse_args()
    rnd = random.Random(args.seed)
    COUNT = args.count * len(SIZES)
    calculations = []
    for form, exact, even in FORMS:
        for i, rate in enumerate(RATES):
            for kind, name in KINDS:
                text = rate if kind == "number" else name.format(i)
                calculations.append((form.format(r=text), form, exact, Q(rate), kind,
                                     even and kind != "Double variable"))
    data = bytearray()
    cases = []
    for text, form, exact, rate, kind, even in calculations:
        for top, decimals in SIZES:
            for _ in range(args.count):
                unit = 10 ** (4 - decimals)
                while True:
                    a = rnd.randint(1, top * 10 ** decimals) * unit
                    if rnd.random() < 0.2:
                        a = -a
                    b = rnd.randint(1, top * 10 ** decimals) * unit
                    q = rnd.choice([1, 2, 3, 7, 12, 100, 365, 1000])
                    e = Q(exact(a, b, q, rate if "*" in form or "/" in form else rate * 10000))
                    times = q if "Q" in form and "/ Q" not in form else 1
                    largest = max(abs(e), abs(a) + b, abs(a / rate), abs(a * rate) + b * max(rate, 1), abs(a) * times)
                    if largest < LIMIT // 2:
                        break
                # the largest part of the calculation, multiplied out
                parts = max(largest, (abs(a) * max(rate, 1) + b) * times)
                g = rnd.choice(sorted(values(e, even))) + rnd.choice([0, 0, 0, -1, 1])
                data += struct.pack("<4q", a, b, q, g)
                cases.append((a, b, q, e, g, parts))
    with tempfile.TemporaryDirectory() as d:
        source = os.path.join(d, "whole.pas")
        with open(source, "w") as f:
            f.write("{$ifndef FPC_CURRENCY_IS_INT64}{$fatal a floating-point number}{$endif} begin end.")
        whole = not subprocess.run(args.fpc + ["-FE" + d, source], capture_output=True).returncode
        with open(os.path.join(d, "rates.pas"), "w") as f:
            f.write(program([c[0] for c in calculations]))
        with open(os.path.join(d, "in"), "wb") as f:
            f.write(data)
        build = subprocess.run(args.fpc + ["-FE" + d, os.path.join(d, "rates.pas")], capture_output=True)
        if build.returncode:
            sys.exit(build.stdout.decode(errors="replace")[-2000:])
        run = subprocess.run(shlex.split(args.runner) + [os.path.join(d, "rates" + args.suffix), "in", "out"], cwd=d)
        if run.returncode:
            sys.exit("the program ended with %d" % run.returncode)
        with open(os.path.join(d, "out"), "rb") as f:
            out = f.read()
    if len(out) != 9 * len(cases):
        sys.exit("%d results are missing" % (len(cases) - len(out) // 9))
    header = b"currency-rates seed %d count %d\n" % (args.seed, args.count)
    before = None
    if args.compare:
        with open(args.compare, "rb") as f:
            before = f.read()
        if not before.startswith(header) or len(before) != len(header) + len(cases):
            sys.exit("%s is from a run with another --seed or --count" % args.compare)
        before = before[len(header):]
    marks = bytearray(header)
    failed = False
    bad = collections.Counter()
    worse = collections.Counter()
    sums = collections.Counter()
    examples = collections.defaultdict(list)
    close = 0
    for k, (a, b, q, e, g, parts) in enumerate(cases):
        text, form, _, _, kind, even = calculations[k // COUNT]
        large = parts >= 10 ** 15
        r, m = struct.unpack_from("<qB", out, 9 * k)
        allowed = values(e, even)
        if whole and not even and not large:
            nearest = allowed
            allowed = allowed | around(e, Q(3 * parts) / 2 ** 53)  # three steps with half of a Double's last bit each
            close += r in allowed - nearest
        masks = {MASKS[(v > g) - (v < g)] for v in allowed}
        if not whole or "/" in form or kind == "Double variable":
            masks.add(MASKS[(e > g) - (e < g)])
        mark = (r not in allowed) | (m & 63 not in masks) << 1
        if whole:
            mark |= (not m & 64) << 2 | (not m & 128) << 3
        marks.append(mark)
        old = before[k] if before else 0
        # the comparison with a Double has only its digits
        has_to_be_right = [not large or whole and even and bit != 2 for bit in range(4)]
        for bit, what in enumerate(("stored", "compared", "same as a Double", "same as it was stored")):
            key = (what, kind, form.format(r="r"), "from 100 billion" if large else "below")
            new, had = mark >> bit & 1, old >> bit & 1
            sums[large, kind == "Double variable", "wrong" if new else ""] += 1
            change = "worse" if new and not had else "better" if had and not new else ""
            sums[large, kind == "Double variable", change] += 1
            if new:
                bad[key] += 1
                worse[key] += not had
                if not had:
                    failed |= has_to_be_right[bit]
                    if len(examples[key]) < args.examples:
                        examples[key].append("%s: A=%d B=%d Q=%d result %d, right %s, compared with %d: %s" % (
                            text, a, b, q, r, float(e), g, bin(m)))
    if args.save:
        with open(args.save, "wb") as f:
            f.write(marks)
    print("%d results of %d calculations, seed %d: %d wrong" % (len(cases), len(calculations), args.seed,
                                                               sum(bad.values())))
    print("%d results below 100 billion are next to the nearest amount, which a Double cannot tell" % close)
    table = +worse if before else bad
    for large, variable in ((False, False), (False, True), (True, False), (True, True)):
        count = [sums[large, variable, what] for what in ("wrong", "better", "worse")]
        print("%s 100 billion, rates as %s: %d wrong%s" % (
            "from" if large else "below", "Double variables" if variable else "numbers", count[0],
            ", %d only before, %d only now" % tuple(count[1:]) if before else ""))
    for key in sorted(table):
        print("  %-22s %-15s %-22s %-16s %d" % (key + (table[key],)))
        for x in examples[key]:
            print("     ", x)
    return failed


if __name__ == "__main__":
    sys.exit(main())
