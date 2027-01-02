#!/usr/bin/env python3
"""Decimal numbers in the source and in strings, compared with exact arithmetic.

A number in the source, and one that Val reads, has to become the nearest Single, Double or Extended, and of two at the
same distance the one with an even last bit. This script writes numbers of 13 kinds, most of them close to the middle
between two floating-point numbers, where an error of the conversion decides. It gives each to a parameter and an array
constant of each type, and with both signs to Val and ReadStr, and compares the bits with the nearest number, which
Python calculates with fractions. Every second number of an array constant is negative. A number that is too large for
the largest type of the target, an Extended or a Double, has to become Infinity. One that is too large for a smaller
type only is left out there: Val rounds the larger type to it, which raises an exception on some targets. A line of the
program that the script does not know counts as wrong.

  number-literals.py [--runner CMD] [--suffix .exe] [--count N] [--seed N] -- FPC OPTION ...
      builds and runs a program with N numbers of each kind but the powers of ten, which are always all there, and
      prints the numbers that are wrong. The script exits with 1 if there is any. An Extended has to come from a
      compiler that runs on a system with 80-bit numbers: one that runs elsewhere has only the nearest Double for it.
      Then these literals are left out, and the script says so.
"""
import argparse
import collections
import fractions
import os
import random
import re
import shlex
import subprocess
import sys
import tempfile

Q = fractions.Fraction
# bits of the fraction, exponent of the last bit of the smallest number, exponent above the largest number
TYPES = {"Single": (24, -149, 128), "Double": (53, -1074, 1024), "Extended": (64, -16445, 16384)}
KINDS = {
    "short": "up to 17 digits",
    "long": "17 to 25 digits",
    "large and small": "17 to 20 digits, 10^-290 to 10^290",
    "middle": "halfway between two numbers of a type, or a little beside it",
    "middle, many digits": "the same with up to 250 digits, of which the last ones decide",
    "small": "near and below the smallest normal Double",
    "small middle of a Single": "halfway between two Singles below the normal ones, or a little beside it",
    "small middle of a Double": "the first digits of the middle between two Doubles below the normal ones",
    "largest": "near the largest number of a type, and near the first number that is too large",
    "large and small of an Extended": "17 to 25 digits, in the whole range of an Extended",
    "middle of an Extended": "the first digits of the middle between two Extendeds, a quarter below the normal ones",
    "powers of ten": "every one from 1E-5000 to 1E5000, and exponents far outside of the range",
    "digits after zeros": "a middle with leading and trailing zeros and no exponent",
}
LIMIT = 300  # seconds for a compiler or a program
PART = 400  # numbers in one procedure
FAR = (32767, 32768, 40000, 65535, 65536, 65540, 70000, 99999, 100000, 131072, 2147483648, 4294967300)
NOT_CHECKED = "Extended literals not checked"
POWERS = ["1E%d" % power for power in (*range(-5000, 5001), *FAR, *(-far for far in FAR))]

LIMITED = ("{$ifdef FPC_HAS_TYPE_EXTENDED}{$if 1.0000000000000000002 = 1.0}  WriteLn('%s');{$endif}{$endif}" %
           NOT_CHECKED)
HEAD = """{$mode objfpc}{$R-}{$Q-}
program numbers;

type
  TParts = packed record
    Fraction: QWord;
    Exponent: Word;
  end;

procedure Report(Number: LongInt; const Way: ShortString);
begin
  WriteLn(Number, ' ', Way);
end;

procedure S(Number: LongInt; Value, Stored: Single; Bits: LongWord);
begin
  if PLongWord(@Value)^ <> Bits then
    Report(Number, 'Single literal');
  if PLongWord(@Stored)^ <> Bits then
    Report(Number, 'Single constant');
end;

procedure TextS(Number: LongInt; const Text: ShortString; Bits: LongWord);
var
  Code: LongInt;
  Value: Single;
begin
  Val(Text, Value, Code);
  if (Code <> 0) or (PLongWord(@Value)^ <> Bits) then
    Report(Number, 'Single Val');
  Val('-' + Text, Value, Code);
  if (Code <> 0) or (PLongWord(@Value)^ <> Bits or $80000000) then
    Report(Number, 'Single Val of the negative number');
  ReadStr(Text, Value);
  if PLongWord(@Value)^ <> Bits then
    Report(Number, 'Single ReadStr');
  ReadStr('-' + Text, Value);
  if PLongWord(@Value)^ <> Bits or $80000000 then
    Report(Number, 'Single ReadStr of the negative number');
end;

procedure D(Number: LongInt; Value, Stored: Double; Bits: QWord);
begin
  if PQWord(@Value)^ <> Bits then
    Report(Number, 'Double literal');
  if PQWord(@Stored)^ <> Bits then
    Report(Number, 'Double constant');
end;

procedure TextD(Number: LongInt; const Text: ShortString; Bits: QWord);
var
  Code: LongInt;
  Value: Double;
begin
  Val(Text, Value, Code);
  if (Code <> 0) or (PQWord(@Value)^ <> Bits) then
    Report(Number, 'Double Val');
  Val('-' + Text, Value, Code);
  if (Code <> 0) or (PQWord(@Value)^ <> Bits or QWord($8000000000000000)) then
    Report(Number, 'Double Val of the negative number');
  ReadStr(Text, Value);
  if PQWord(@Value)^ <> Bits then
    Report(Number, 'Double ReadStr');
  ReadStr('-' + Text, Value);
  if PQWord(@Value)^ <> Bits or QWord($8000000000000000) then
    Report(Number, 'Double ReadStr of the negative number');
end;

{$ifdef FPC_HAS_TYPE_EXTENDED}
function Same(const Value: Extended; Fraction: QWord; Exponent: Word): Boolean;
begin
  Result := (TParts(Value).Fraction = Fraction) and (TParts(Value).Exponent = Exponent);
end;

procedure E(Number: LongInt; Value, Stored: Extended; Fraction: QWord; Exponent: Word);
begin
  {$if 1.0000000000000000002 <> 1.0}
  if not Same(Value, Fraction, Exponent) then
    Report(Number, 'Extended literal');
  if not Same(Stored, Fraction, Exponent) then
    Report(Number, 'Extended constant');
  {$endif}
end;

procedure TextE(Number: LongInt; const Text: ShortString; Fraction: QWord; Exponent: Word);
var
  Code: LongInt;
  Value: Extended;
begin
  Val(Text, Value, Code);
  if (Code <> 0) or not Same(Value, Fraction, Exponent) then
    Report(Number, 'Extended Val');
  Val('-' + Text, Value, Code);
  if (Code <> 0) or not Same(Value, Fraction, Exponent or $8000) then
    Report(Number, 'Extended Val of the negative number');
  ReadStr(Text, Value);
  if not Same(Value, Fraction, Exponent) then
    Report(Number, 'Extended ReadStr');
  ReadStr('-' + Text, Value);
  if not Same(Value, Fraction, Exponent or $8000) then
    Report(Number, 'Extended ReadStr of the negative number');
end;
{$endif}

"""


def nearest(value, kind):
    """The nearest number as (fraction, exponent of its last bit), or None if it is too large."""
    bits, lowest, above = TYPES[kind]
    exponent = value.numerator.bit_length() - value.denominator.bit_length()
    if Q(2) ** exponent > value:
        exponent -= 1
    last = max(exponent - bits + 1, lowest)
    scaled = value / Q(2) ** last
    fraction, rest = divmod(scaled.numerator, scaled.denominator)
    if 2 * rest > scaled.denominator or (2 * rest == scaled.denominator and fraction & 1):
        fraction += 1
    if fraction.bit_length() > bits:
        fraction, last = fraction >> 1, last + 1
    return None if fraction.bit_length() + last > above else (fraction, last)


def encoded(number, kind):
    """The parameters for what nearest gives: the bits of the number, for an Extended the fraction and the exponent."""
    bits, _, above = TYPES[kind]
    # a number that is too large becomes Infinity, which the next exponent after the largest one stands for
    fraction, last = number or (1 << bits - 1, above - bits + 1)
    normal = fraction.bit_length() == bits
    exponent = last + bits - 1 + above - 1 if normal else 0
    if kind == "Extended":
        return "QWord(%d), %d" % (fraction, exponent)
    stored = exponent << (bits - 1) | fraction & ((1 << (bits - 1)) - 1)
    return "QWord(%d)" % stored if kind == "Double" else "%d" % stored


def decimal(digits, exponent):
    text = str(digits)
    return "%s.%se%+d" % (text[0], text[1:] or "0", exponent + len(text) - 1)


def exact_digits(value):
    """The digits of a fraction whose denominator is a power of 2, and the exponent of the last one."""
    places = value.denominator.bit_length() - 1
    return value.numerator * 5 ** places, -places


def with_digits(count, exponent):
    return decimal(random.randrange(10 ** (count - 1), 10 ** count), exponent - count)


def middle(kind, low, high):
    bits = TYPES[kind][0]
    fraction = random.getrandbits(bits - 1) | 1 << (bits - 1)
    return (fraction + Q(1, 2)) * Q(2) ** random.randint(low - bits, high - bits)


def number(kind):
    """A number of the kind, or None if the random choice gives none that a ShortString and Val can have."""
    if kind == "short":
        return with_digits(random.randint(1, 17), random.randint(-30, 30))
    if kind == "long":
        return with_digits(random.randint(17, 25), random.randint(-30, 30))
    if kind == "large and small":
        return with_digits(random.randint(17, 20), random.randint(-290, 290))
    if kind == "small":
        return with_digits(random.randint(5, 20), random.randint(-321, -307))
    if kind in ("middle", "small middle of a Single"):
        value = middle(random.choice(list(TYPES)), -40, 30) if kind == "middle" else \
            (Q(random.getrandbits(random.randint(1, 23))) + Q(1, 2)) * Q(2) ** -149
        digits, exponent = exact_digits(value)
        beside = random.choice((0, 0, 1, -1))
        if beside:
            digits, exponent = digits * 1000 + beside, exponent - 3
        return decimal(digits, exponent) if len(str(digits)) <= 200 else None
    if kind == "middle, many digits":
        digits, exponent = exact_digits(middle(random.choice(("Single", "Double")), -130, 130))
        if len(str(digits)) > 230:
            return None
        more = random.randint(1, 236 - len(str(digits)))
        beside = random.choice((0, 1, -1))
        if beside:
            digits, exponent = digits * 10 ** more + beside, exponent - more
        return decimal(digits, exponent)
    if kind == "small middle of a Double":
        places = random.randint(325, 540)
        value = (Q(random.getrandbits(random.randint(1, 52))) + Q(1, 2)) * Q(2) ** -1074 * 10 ** places
        digits = int(value) + random.choice((0, 1))
        return decimal(digits, -places) if 0 < digits < 10 ** 230 else None
    if kind == "largest":
        bits, _, above = TYPES[random.choice(list(TYPES))]
        half = 1 << above - bits - 1
        between = half * random.randint(1, 1999) // 1000
        value = (1 << above) - 2 * half + random.choice((0, half, -half, -2 * half, between))
        cut = len(str(value)) - random.randint(17, min(230, len(str(value))))
        return decimal(value // 10 ** cut + random.choice((0, 1, -1)), cut)
    if kind == "large and small of an Extended":
        return with_digits(random.randint(17, 25), random.randint(-4951, 4933))
    if kind == "middle of an Extended":
        value = middle("Extended", -16381, 16384) if random.randrange(4) else \
            (Q(random.getrandbits(random.randint(1, 63))) + Q(1, 2)) * Q(2) ** -16445
        digits, exponent = exact_digits(value)
        cut = max(len(str(digits)) - random.randint(30, 230), 0)
        return decimal(digits // 10 ** cut + random.choice((0, 1)), exponent + cut)
    digits, exponent = exact_digits(middle(random.choice(("Single", "Double")), -60, 0))
    text = str(digits).rjust(-exponent + 1, "0")
    text = "0" * random.randint(0, 3) + text[:exponent] + "." + text[exponent:] + random.choice(("", "000", "0001"))
    return text if len(text) <= 250 else None


def value(text):
    digits, _, exponent = text.upper().partition("E")
    return Q(digits) * Q(10) ** max(min(int(exponent or 0), 6000), -6000)  # beyond that it is 0 or Infinity


def source(numbers):
    lines, calls = [HEAD], []
    for start in range(0, len(numbers), PART):
        calls.append("  P%d;" % start)
        statements = []
        lines.append("procedure P%d;" % start)
        stored = collections.defaultdict(list)
        for index, (_, text) in enumerate(numbers[start:start + PART], start):
            number = value(text)
            for name in TYPES:
                number_of_type = nearest(number, name)
                if number_of_type is None and name == "Single":
                    continue
                where = "Infinite" if number_of_type is None and name == "Double" else name
                parameters = encoded(number_of_type, name)
                sign = "-" if len(stored[where]) % 2 else ""
                statements += [(where, "Text%s(%d, '%s', %s);" % (name[0], index, text, parameters)),
                               (where, "%s(%d, %s, %sStored%s[%d], %s);" % (
                                   name[0], index, text, sign, where, len(stored[where]), parameters))]
                stored[where].append(sign + text)
        for where, texts in stored.items():
            lines.append(only_for(where, "const Stored%s: array[0..%d] of %s = (\n%s);" % (
                where, len(texts) - 1, "Double" if where == "Infinite" else where, ",\n".join(texts))))
        lines += ["begin"] + [only_for(*statement) for statement in statements] + ["end;\n"]
    return "\n".join(lines + ["begin", LIMITED] + calls + ["  WriteLn('end');\nend.\n"])


def only_for(where, text):
    """Infinite: numbers that are too large for a Double, which is then the largest type."""
    condition = {"Extended": "ifdef", "Infinite": "ifndef"}.get(where)
    return "{$%s FPC_HAS_TYPE_EXTENDED}%s{$endif}" % (condition, text) if condition else text


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--runner", default="", help="starts the program, for example qemu-aarch64-static")
    parser.add_argument("--suffix", default="", help="of the program's name, for example .exe or .wasm")
    parser.add_argument("--count", type=int, default=400, help="numbers of each kind but the powers of ten, at least 1")
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("compiler", nargs="+")
    arguments = parser.parse_args()
    if arguments.count < 1:
        parser.error("--count has to be at least 1")
    random.seed(arguments.seed)
    if hasattr(sys, "set_int_max_str_digits"):
        sys.set_int_max_str_digits(0)  # the largest Extended has 4933 digits
    wrong, total, limited = collections.Counter(), 0, False
    with tempfile.TemporaryDirectory(prefix="number-literals-") as directory:
        for kind, meaning in KINDS.items():
            numbers = [(kind, text) for text in POWERS] if kind == "powers of ten" else []
            while len(numbers) < arguments.count and kind != "powers of ten":
                text = number(kind)
                if text:
                    numbers.append((kind, text))
            with open(os.path.join(directory, "numbers.pas"), "w", encoding="ascii") as file:
                file.write(source(numbers))
            program = os.path.join(directory, "numbers" + arguments.suffix)
            build = subprocess.run(arguments.compiler + ["-FE" + directory, "-o" + program,
                                                         os.path.join(directory, "numbers.pas")],
                                   stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=LIMIT, text=True,
                                   errors="replace", check=False)
            if build.returncode:
                sys.exit("the compiler stopped:\n" + build.stdout[-1500:])
            run = subprocess.run(shlex.split(arguments.runner) + [program], stdin=subprocess.DEVNULL,
                                 stdout=subprocess.PIPE, timeout=LIMIT, text=True, check=False)
            lines = [line.strip() for line in run.stdout.split("\n") if line.strip()]
            limited |= NOT_CHECKED in lines
            found = [re.fullmatch(r"(\d+) (Single|Double|Extended) (\w+( of the negative number)?)", line)
                     for line in lines if line not in ("end", NOT_CHECKED)]
            counts = collections.Counter("%s %s" % match.group(2, 3) if match else "unknown line" for match in found)
            if run.returncode or "end" not in lines:
                counts["exit code %d:" % run.returncode] = 1
            print("%s (%s): %d numbers, %s" % (kind, meaning, len(numbers), ", ".join(
                "%s %d wrong" % entry for entry in sorted(counts.items())) or "none wrong"))
            for match in list(filter(None, found))[:3]:
                print("  %s %s: %s" % (*match.group(2, 3), numbers[int(match[1])][1]))
            wrong += counts
            total += len(numbers)
    print("%d numbers, %d wrong results%s" % (total, sum(wrong.values()), ", " + NOT_CHECKED if limited else ""))
    sys.exit(1 if wrong else 0)


if __name__ == "__main__":
    main()
