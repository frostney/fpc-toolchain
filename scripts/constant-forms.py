#!/usr/bin/env python3
"""Expressions with constants that have to give what the same expressions give with variables.

The compiler calculates constants itself and replaces operators that have one. This script writes expressions with
Currency, Int64 and LongInt operands: each a variable, a typed constant, an untyped constant such as Currency(1), the
result of an inline function or, for a LongInt, a plain number. The values are 0, 1, -1, 2, 10000, a fraction, and the
lowest and highest of the type. The operators are the unary minus, +, -, *, /, div and mod.

After a negation, each operand is also added, subtracted and multiplied by a 0 or 1 of each form. The compiler may leave
such an operation out, and then must not check it for an overflow.

Abs of each Currency is calculated and compared with each operand. That has to give what a Currency with the absolute
value gives. Abs(A) / B can have more correct digits than that.

  constant-forms.py [--runner CMD] [--suffix .exe] [--jobs N] [--seed N] [--level-two N] [--old NAME=COMMAND ...]
      -- FPC OPTION ...
      builds and runs all expressions with one operator and N random ones with two, at -O- and -O4 and with each
      combination of $Q and $R. An expression is wrong if it stops the compiler, if its result or its exception is not
      that of the expression with variables only, or if it is refused although that one gives a number.
      --old names an older compiler. It then builds the wrong expressions too, and all those with variables. Before
      patch 0412, a compiler for a target where Currency is an Int64 also needs the option -dWITHOUT_LOW. The
      script exits with 1 if an expression is wrong that an older compiler has right, and without --old if any is.
      Under QEMU, a MIPS program repeats a floating-point exception until its stack is full. With a small stack, as
      in --runner "qemu-mipsel-static -s 262144", that takes a moment instead of a minute.
"""
import argparse
import collections
import concurrent.futures
import fractions
import os
import random
import re
import subprocess
import sys
import tempfile

VALUES = {
    "Currency": ("0", "1", "-1", "2", "10000", "2.5", "LowCurrency", "HighCurrency"),
    "Int64": ("0", "1", "-1", "2", "10000", "Low(Int64)", "High(Int64)"),
    "LongInt": ("0", "1", "-1", "2", "10000", "Low(LongInt)", "High(LongInt)"),
}
KINDS = {"v": "a variable", "t": "a typed constant", "u": "an untyped constant", "i": "an inline function",
         "n": "a plain number"}
OPERATORS = ("+", "-", "*", "/", "div", "mod")
SWITCHES = ("$Q-,R-", "$Q-,R+", "$Q+,R-", "$Q+,R+")
LEVELS = ("-O-", "-O4")
NUMBER = re.compile(r"-?[0-9.]+(E[-+]?\d+)?")
LIMIT = 60  # seconds for a program
SIZE = 1500  # expressions in one part
SMALL = 60  # expressions in a program when the compiler may refuse some, since each of these costs a build

OPERANDS = [(kind, index) for kind, values in VALUES.items() for index in range(len(values))]


def name(operand, form):
    kind, index = operand
    if form == "n":
        return "(%s)" % VALUES[kind][index]
    return "%s%d%s" % (kind[0], index, form)


def forms(operand):
    return "vtuin" if operand[0] == "LongInt" else "vtui"


def declarations():
    # Low(Currency) does not compile where Currency is no Int64. As the value of a constant, compilers before patch 0412
    # refuse it. They get -dWITHOUT_LOW, and the lowest number that 3.2.4 accepts.
    lines = ["{$if not defined(FPC_CURRENCY_IS_INT64)}{$define LowCurrency := -922337203685477.5808}",
             "{$define HighCurrency := 922337203685477.5807}{$elseif defined(WITHOUT_LOW)}",
             "{$define LowCurrency := -922337203685477.4784}{$define HighCurrency := 922337203685477.4784}{$else}",
             "{$define LowCurrency := Low(Currency)}{$define HighCurrency := High(Currency)}{$endif}"]
    for kind, values in VALUES.items():
        for index, value in enumerate(values):
            own = kind[0] + str(index)
            typed = value if "(" in value else "%s(%s)" % (kind, value)
            lines += ["var %sv: %s = %s;" % (own, kind, value),
                      "{$J-}const %st: %s = %s;{$J+}" % (own, kind, value),
                      "const %su = %s;" % (own, typed),
                      "function %si: %s; inline; begin Result := %s; end;" % (own, kind, value)]
    lines += ["function AbsoluteOf(V: Currency): Currency; begin if V < 0 then Result := -V else Result := V; end;"]
    return lines


class Expression:
    """A template such as (%s / %s) with its operands and the form of each. Any result next to the quotient is right."""

    def __init__(self, template, operands, shapes, quotient=None):
        self.operands = operands
        self.shapes = shapes
        self.quotient = quotient
        self.text = template % tuple(name(*pair) for pair in zip(operands, shapes))
        money = any(kind == "Currency" for kind, _ in operands)
        self.result = "C" if money else "D" if "/" in template else "N"


def amount(operand):
    """Ten thousand times the number of an operand."""
    limits = {"Low(Int64)": -2**63 * 10000, "High(Int64)": (2**63 - 1) * 10000, "Low(LongInt)": -2**31 * 10000,
              "High(LongInt)": (2**31 - 1) * 10000, "LowCurrency": -2**63, "HighCurrency": 2**63 - 1}
    value = VALUES[operand[0]][operand[1]]
    return limits.get(value) or fractions.Fraction(value) * 10000


def absolutes(left, right, operator):
    """Abs of a Currency before and after an operator. AbsoluteOf gives the same number as a Currency."""
    template = "%s " + operator + " %s" if operator in "+-*/" else "Ord(%s " + operator + " %s)"
    for operands, sides in ((left, right), ("%s", None)), ((right, left), (None, "%s")):
        quotient = None
        if operator == "/" and amount(operands[1]):
            first, second = (abs(amount(operand)) if operand is left and side else amount(operand)
                             for operand, side in zip(operands, sides))
            quotient = fractions.Fraction(first) / second * 10000
        texts = [template % tuple(routine + "(%s)" if side else "%s" for side in sides)
                 for routine in ("AbsoluteOf", "Abs")]
        yield ([Expression(texts[0], operands, "vv")] +
               [Expression(texts[1], operands, first + second, quotient)
                for first in forms(operands[0]) for second in forms(operands[1])])


def groups(level_two, seed):
    """Lists of expressions: the one with variables only, and then the others."""
    result = []
    for operand in OPERANDS:
        result.append([Expression("-%s", (operand,), shape) for shape in forms(operand)])
    for operator in OPERATORS:
        for left in OPERANDS:
            for right in OPERANDS:
                result.append([Expression("%s " + operator + " %s", (left, right), first + second)
                               for first in forms(left) for second in forms(right)])
    small = [(kind, index) for kind, index in OPERANDS if VALUES[kind][index] in ("0", "1")]
    for operator in ("+", "-", "*"):
        for operand in OPERANDS:
            for other in small:
                result.append([Expression("(-%s) " + operator + " %s", (operand, other), "v" + form)
                               for form in forms(other)])
                result.append([Expression("%s " + operator + " (-%s)", (other, operand), form + "v")
                               for form in forms(other)])
    for left in (operand for operand in OPERANDS if operand[0] == "Currency"):
        for right in OPERANDS:
            for operator in ("+", "-", "*", "/", "=", "<", ">"):
                result += absolutes(left, right, operator)
    chance = random.Random(seed)
    for _ in range(level_two):
        first, second = chance.choice(OPERATORS), chance.choice(OPERATORS)
        template = chance.choice(("(%%s %s %%s) %s %%s", "(%%s %s %%s) %s %%s", "%%s %s (%%s %s %%s)", "-(%%s %s %%s)",
                                  "(-%%s) %s %%s", "%%s %s (-%%s)", "-(-%%s)"))
        template %= (first, second)[:template.replace("%%", "").count("%s")]
        operands = tuple(chance.choice(OPERANDS) for _ in range(template.count("%s")))
        shapes = ["v" * len(operands)]
        for _ in range(4):
            shape = "".join(chance.choice(forms(operand)) for operand in operands)
            if shape not in shapes:
                shapes.append(shape)
        result.append([Expression(template, operands, shape) for shape in shapes])
    return result


def source(expressions, switches):
    lines = ["{$mode objfpc}{$H+}{$inline on}{$macro on}{%s}" % switches, "program forms;", "uses SysUtils;"]
    lines += declarations()
    lines += ["var C: Currency; N: Int64; D: Double; I: LongInt;"]
    first = len(lines) + 1
    lines += ["procedure E%d; begin %s := %s; end;" % (index, expression.result, expression.text)
              for index, expression in enumerate(expressions)]
    lines += ["const Routines: array[0..%d] of procedure = (" % (len(expressions) - 1)]
    lines += ["@E%d%s" % (index, "," if index < len(expressions) - 1 else ");") for index in range(len(expressions))]
    lines += ["Results: array[0..%d] of Char = (" % (len(expressions) - 1)]
    lines += ["'%s'%s" % (expression.result, "," if index < len(expressions) - 1 else ");")
              for index, expression in enumerate(expressions)]
    # an x86 processor reports an x87 error at the next x87 instruction, and keeps the marks of earlier inexact results
    lines += ["{$Q-,R-}", "begin", "  for I := StrToInt(ParamStr(1)) to High(Routines) do", "  begin",
              "    SysResetFPU;", "    try", "      Routines[I];",
              "{$if defined(CPUI386) or defined(CPUX86_64)}", "      asm fwait end;", "{$endif}",
              "      case Results[I] of", "        'C': WriteLn(I, ' ', PInt64(@C)^);",
              "        'N': WriteLn(I, ' ', N);", "        'D': WriteLn(I, ' ', D);", "      end;", "    except",
              "      on E: Exception do WriteLn(I, ' ', E.ClassName);", "    end;", "    Flush(Output);", "  end;",
              "end."]
    return "\n".join(lines) + "\n", first


def evaluate(expressions, compiler, switches, level, arguments):
    """The result of each expression: a number, an exception, 'refused: ...' or 'stops the compiler: ...'."""
    results = [None] * len(expressions)
    together, good, waiting = None, [], [list(range(len(expressions)))]
    while True:
        while waiting:
            alive = waiting.pop()
            bad = build(alive, expressions, results, compiler, switches, level, arguments, not waiting and not good)
            if bad is None:
                good += alive
            elif not bad and len(alive) == 1:
                results[alive[0]] = "stops the compiler"
            elif not bad:
                waiting += [alive[len(alive) // 2:], alive[:len(alive) // 2]]
            else:
                # The compiler finishes each routine before it reads the next, and stops at the first it cannot finish.
                for place, message in bad.items():
                    results[alive[place]] = message
                good += alive[:min(bad)]
                rest = [index for place, index in enumerate(alive) if place > min(bad) and place not in bad]
                waiting += [rest] if rest else []
        good.sort()
        if all(results[index] is not None for index in good):
            return results
        if build(good, expressions, results, compiler, switches, level, arguments, True) is None:
            return results
        # The compiler got past each of them, but the assembler did not: one of them makes wrong assembler code.
        if len(good) == together:
            sys.exit("does not compile together: " + ", ".join(expressions[index].text for index in good))
        together, good, waiting = len(good), [], [good]


def build(alive, expressions, results, compiler, switches, level, arguments, start):
    """Builds and, with start, runs these expressions. The compiler's message for each bad one, or None."""
    with tempfile.TemporaryDirectory(prefix="constant-forms-") as where:
        text, first = source([expressions[index] for index in alive], switches)
        path = os.path.join(where, "forms.pas")
        with open(path, "w") as file:
            file.write(text)
        program = os.path.join(where, "forms" + arguments.suffix)
        built = subprocess.run(compiler + [level, "-Se100000", "-vew-n-h-", "-FE" + where, "-o" + program, path],
                               stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
        if built.returncode == 0 and os.path.exists(program):
            if start:
                run(program, alive, results, arguments)
            return None
        bad = {}
        if "Error while assembling" in built.stdout:
            return bad  # names no line
        for line in built.stdout.splitlines():
            match = re.search(r"forms\.pas\((\d+),\d+\) (Error|Fatal): (.*)", line)
            if match and int(match[1]) < first:
                sys.exit("the declarations do not compile:\n" + built.stdout)
            if match and int(match[1]) - first < len(alive):
                kind = "stops the compiler" if "Internal error" in line else "refused"
                bad.setdefault(int(match[1]) - first, "%s: %s" % (kind, match[3]))
        return bad


def run(program, alive, results, arguments):
    start = 0
    while start < len(alive):
        # a program that does not end keeps what it wrote before
        ending = "ends the program"
        try:
            output = subprocess.run(arguments.runner.split() + [program, str(start)], stdout=subprocess.PIPE,
                                    stderr=subprocess.DEVNULL, timeout=LIMIT).stdout
        except subprocess.TimeoutExpired as error:
            output, ending = error.stdout or b"", "does not end"
        for line in output.decode(errors="replace").splitlines():
            match = re.fullmatch(r"(\d+)\s+(\S+)", line.strip())
            if match and int(match[1]) == start:
                results[alive[start]] = match[2]
                start += 1
        if start < len(alive):
            results[alive[start]] = ending
            start += 1


class Constant:
    """A number that the source gives, or None: whole, an amount (a Currency) or a quotient.

    Notes in the list past each step that no Int64, or no Currency, holds, with its kind."""

    def __init__(self, value, kind, past):
        self.value, self.kind, self.past = value, kind, past
        limit = 2**63 * {"whole": 1, "quotient": 2**1000}.get(kind, fractions.Fraction(1, 10000))
        if value is not None and not -limit <= value < limit:
            past.append((kind, value))

    def as_amount(self):
        result = Constant(self.value, "amount", self.past)
        if self.kind == "whole" and ("amount", self.value) in self.past:
            self.past.append(("converted", self.value))
        return result

    def as_factor(self):
        """A whole number that multiplies an amount has to be an Int64, or to fit when a Currency is no Int64."""
        if self.value is not None and not -2**63 <= self.value < 2**63:
            self.past.append(("amount", self.value))
        if self.value is not None and not -2**63 <= self.value * 10000 < 2**63:
            self.past.append(("converted", self.value))
        return self

    def step(self, other, calculate, whole_factors=False):
        kinds = {self.kind, other.kind}
        kind = "amount" if "amount" in kinds else "quotient" if "quotient" in kinds else "whole"
        if kind == "amount":
            self, other = (operand.as_factor() if whole_factors and operand.kind == "whole" else operand.as_amount()
                           for operand in (self, other))
        known = None not in (self.value, other.value)
        return Constant(calculate(self.value, other.value) if known else None, kind, self.past)

    def __neg__(self):
        result = Constant(None if self.value is None else -self.value, self.kind, [])
        self.past += [("minus" if kind == "whole" else kind, value) for kind, value in result.past]
        result.past = self.past
        return result

    def __abs__(self):
        return Constant(None if self.value is None else abs(self.value), "quotient", self.past)

    def __add__(self, other):
        return self.step(other, lambda a, b: a + b)

    def __sub__(self, other):
        return self.step(other, lambda a, b: a - b)

    def __mul__(self, other):
        result = self.step(other, lambda a, b: a * b, True)
        if self.kind == other.kind == "amount" and result.value is not None:
            Constant(result.value, "product", self.past)
        return result

    def __truediv__(self, other):
        known = None not in (self.value, other.value) and other.value != 0
        return Constant(fractions.Fraction(self.value) / other.value if known else None, "quotient", self.past)

    def __floordiv__(self, other):
        return self.step(other, lambda a, b: None if b == 0 else int(fractions.Fraction(a) / b))

    def __mod__(self, other):
        return self.step(other, lambda a, b: None if b == 0 else a - b * int(fractions.Fraction(a) / b))


def exact(expression, known_forms="tun"):
    """The whole number of an expression, and the steps that pass the numbers of their type, both from the numbers of
    these forms, its constants."""
    past, numbers = [], {}
    for operand, form in zip(expression.operands, expression.shapes):
        known, money = form in known_forms, operand[0] == "Currency"
        value = fractions.Fraction(amount(operand)) / 10000
        numbers[name(operand, form)] = Constant(value if known else None, "amount" if money else "whole", past)
    text = expression.text
    for place, operand in enumerate(numbers):
        text = text.replace(operand, "numbers[%d]" % place)
    comparison = re.fullmatch(r"Ord\((.*) [=<>] (.*)\)", text)
    for part in comparison.groups() if comparison else (text,):
        for pascal, python in ("AbsoluteOf(", "abs("), ("Abs(", "abs("), (" div ", " // "), (" mod ", " % "):
            part = part.replace(pascal, python)
        result = eval(part, {"numbers": list(numbers.values())})
        if expression.result == "C":
            result = Constant(result.as_amount().value, "result", past)
    return int(result.value) if result.kind == "whole" and result.value is not None else None, past


def may_be_refused(expression, message, wanted, switches, whole):
    """Whether the compiler may refuse an expression with this message.

    It may refuse a division by 0, and a step between constants in the source that passes the numbers of its type. With
    no check, one with Int64 numbers wraps, unless it is below the lowest Int64 or needs more than 64 bits. With whole,
    a Currency is an Int64, so each step has to fit into one. Otherwise only the product of two amounts in the source,
    the result of the expression and a whole number that becomes a Currency have to. What only inlining finds is left
    to the program, which may never calculate it, but for a sum, a difference or a product of Int64 numbers with a
    check."""
    if "ivision by zero" in message:
        return not NUMBER.fullmatch(wanted)
    for kind, value in exact(expression)[1]:
        if kind in ("whole", "minus"):
            if "+" in switches or not -2**63 <= value < 2**64:
                return True
        elif whole == (kind == "amount"):
            return True
    return "$Q+" in switches and any(kind == "whole" for kind, _ in exact(expression, "tuni")[1])


def agree(expression, result, wanted, switches, whole):
    """Whether the form of an expression does what the one with variables does.

    A calculation with constants is exact: when a step passes the Int64 or the Currency numbers, it may be refused, see
    may_be_refused. One with Int64 numbers can also give the exact result, if that is an Int64 again."""
    if result == wanted:
        return True
    if expression.quotient is not None and NUMBER.fullmatch(result):
        return abs(int(result) - expression.quotient) <= fractions.Fraction(1, 2)
    if result.startswith("refused"):
        return may_be_refused(expression, result, wanted, switches, whole)
    if wanted == "EIntOverflow":
        value, past = exact(expression)
        if past and str(value) == result:
            return True
    if result.startswith(("stops", "does not end")) or wanted.startswith(("stops", "does not end")):
        return False
    failed = not NUMBER.fullmatch(wanted)
    if wanted == "ends the program" or result == "ends the program":
        return failed and not NUMBER.fullmatch(result)
    if expression.result == "D" and not failed and NUMBER.fullmatch(result):
        return abs(float(result) - float(wanted)) <= 1e-12 * abs(float(wanted))
    return False


def forms_of(needed, risky, compiler, label, arguments):
    """The results of expressions by their text, with the risky ones in small programs."""
    switches, level = label
    results = {}
    for some, size in ((needed, SIZE), (risky, SMALL)):
        some = list(some.values())
        for start in range(0, len(some), size):
            chunk = some[start:start + size]
            results.update(zip((expression.text for expression in chunk),
                               evaluate(chunk, compiler, switches, level, arguments)))
    return results


def check(part, label, old, arguments):
    """The wrong expressions of some groups, those with variables only, and what the older compilers give for both."""
    references = {group[0].text: group[0] for group in part}
    wanted = forms_of(references, {}, arguments.compiler, label, arguments)
    part = [group for group in part if not wanted[group[0].text].startswith("refused")]
    safe, risky = {}, {}
    for group in part:
        for expression in group[1:]:
            constants = "v" not in expression.shapes or not NUMBER.fullmatch(wanted[group[0].text])
            (risky if constants else safe)[expression.text] = expression
    results = forms_of(safe, risky, arguments.compiler, label, arguments)
    wrong, risky = [], {}
    for group in part:
        reference = wanted[group[0].text]
        if reference.startswith("stops"):
            wrong.append((group[0], group[0], reference, "a number"))
        for expression in group[1:]:
            if not agree(expression, results[expression.text], reference, label[0], arguments.whole):
                wrong.append((group[0], expression, results[expression.text], reference))
                risky[expression.text] = expression
    references = {group[0].text: group[0] for group in part}
    past = [forms_of(references, risky, command, label, arguments) for _, command in old]
    return (sum(map(len, part)), wrong, [(group[0], wanted[group[0].text]) for group in part], past)


def currency_is_whole(compiler):
    """Whether a Currency is an Int64 for this compiler, and no floating-point number."""
    with tempfile.TemporaryDirectory(prefix="constant-forms-") as where:
        path = os.path.join(where, "currency.pas")
        with open(path, "w") as file:
            file.write("{$ifdef FPC_CURRENCY_IS_INT64}{$error a Currency is an Int64}{$endif} begin end.\n")
        built = subprocess.run(compiler + ["-FE" + where, path], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                               text=True, errors="replace")
    return "a Currency is an Int64" in built.stdout


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--runner", default="", help="starts each program, for example qemu-aarch64-static")
    parser.add_argument("--suffix", default="", help="of a program's name, for example .exe or .wasm")
    parser.add_argument("--jobs", type=int, default=os.cpu_count())
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("--level-two", type=int, default=2000, metavar="N")
    parser.add_argument("--old", action="append", default=[], metavar="NAME=COMMAND")
    parser.add_argument("--all", action="store_true", help="also print what the older compilers have wrong as well")
    parser.add_argument("compiler", nargs="+")
    arguments = parser.parse_args()
    arguments.whole = currency_is_whole(arguments.compiler)
    parts, size = [[]], 0
    for group in groups(arguments.level_two, arguments.seed):
        if size + len(group) > SIZE:
            parts.append([])
            size = 0
        parts[-1].append(group)
        size += len(group)
    old = [(text.split("=", 1)[0], text.split("=", 1)[1].split()) for text in arguments.old]

    checked = failures = 0
    counts, shown = collections.Counter(), collections.defaultdict(list)
    tasks = [(part, label) for part in parts for label in ((switches, level) for switches in SWITCHES
                                                          for level in LEVELS)]
    with concurrent.futures.ThreadPoolExecutor(arguments.jobs) as pool:
        waiting = pool.map(lambda task: check(*task, old, arguments), tasks)
        for (_, (switches, level)), (number, wrong, variables, past) in zip(tasks, waiting):
            label = "{%s} %s" % (switches, level)
            checked += number
            for reference, expression, result, wanted in wrong:
                right = [title for (title, _), results in zip(old, past)
                         if agree(expression, results[expression.text], results[reference.text],
                                  switches, arguments.whole)
                         and not results[reference.text].startswith(("refused", "stops"))]
                kind = ("refused" if result.startswith("refused") else
                        "not finished by the compiler" if result.startswith("stops") else "wrong")
                if right:
                    kind += ", right with " + " and ".join(right)
                counts[kind] += 1
                if right or not old or arguments.all:
                    failures += bool(right or not old)
                    shown[kind].append("%s %s is %s, not %s" % (label, expression.text, result, wanted))
            for expression, result in variables:
                other = [(title, results[expression.text]) for (title, _), results in zip(old, past)
                         if not agree(expression, results[expression.text], result, switches, arguments.whole)
                         and not results[expression.text].startswith("refused")]
                if other:
                    kind = "variables, other than with " + " and ".join(title for title, _ in other)
                    counts[kind] += 1
                    shown[kind].append("%s %s is %s, not %s" % (label, expression.text, result, other[0][1]))
    for kind, lines in shown.items():
        print("%s:\n  %s" % (kind, "\n  ".join(lines)))
    print("%d expressions, seed %d; %s" % (checked, arguments.seed,
                                          ", ".join("%d %s" % (number, kind) for kind, number in counts.items())
                                          or "none wrong"))
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
