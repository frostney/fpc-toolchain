{ %OPT=-O3 }
{ smoke-calcconst.pas: the smoke row <target>:calcconst (SMOKE_CALCCONST in toolchain.conf). The compiler replaces
  "A and 0", "A * 0", "A - A" and similar by a constant while it parses. What is then calculated with that constant
  keeps the size of its type (patch 0356, issue #251). It was calculated like a constant expression of the source, so
  a later "div", "mod" or comparison was wrong, or the compiler stopped with "Overflow in arithmetic operation".
  Prints "calcconst ok", or the wrong numbers and exits with 1. }
{$mode objfpc}
{$Q-}
{$R-}
program calcconst;

type
  TBytes = set of Byte;

var
  Failed: Boolean = False;

procedure Check(const AName: string; AGot, AExpected: QWord);
begin
  if AGot = AExpected then
    Exit;
  WriteLn(AName, ' = ', AGot, ', expected ', AExpected);
  Failed := True;
end;

function AndZero(A: QWord): QWord; noinline;
begin
  Result := ((A and 0) - QWord(3)) div 5;
end;

function TimesZero(A: QWord): QWord; noinline;
begin
  Result := ((A * 0) - QWord(3)) div 5;
end;

function ModOne(A: QWord): QWord; noinline;
begin
  Result := ((A mod 1) - QWord(3)) mod 10;
end;

function ZeroShifted(A: LongWord): QWord; noinline;
begin
  Result := ((QWord(0) shl A) - QWord(3)) div 5;
end;

function OutOfRange(A: Byte): QWord; noinline;
begin
  Result := (QWord(A > 255) - QWord(3)) div 5;
end;

function InSet(A: Byte): QWord; noinline;
begin
  Result := (QWord(A in [A]) - QWord(4)) div 5;
end;

function InEmptySet(A: Byte): QWord; noinline;
begin
  Result := (QWord(A in []) - QWord(3)) div 5;
end;

function InNoSet(const ASet: TBytes): QWord; noinline;
begin
  Result := (QWord(300 in ASet) - QWord(3)) div 5;
end;

function InFoundSet(A: Byte): QWord; noinline;
begin
  Result := (QWord(Byte(1) in [Byte(A and 0), Byte(3)]) - QWord(3)) div 5;
end;

function ByOne(A: QWord): QWord; noinline;
begin
  Result := ((QWord(5) div ((A and 0) + QWord(1))) - QWord(8)) div 5;
end;

function RemainderOfOne(A: QWord): QWord; noinline;
begin
  Result := ((QWord(5) mod ((A and 0) + QWord(1))) - QWord(3)) div 5;
end;

function ZeroRotated(A: Byte): QWord; noinline;
begin
  Result := (RolQWord(0, A) - QWord(3)) div 5;
end;

function ThroughPointer(A: PtrUInt): QWord; noinline;
begin
  Result := (QWord(PtrUInt(Pointer(A and 0))) - QWord(3)) div 5;
end;

function ThroughDouble(A: QWord): QWord; noinline;
begin
  Result := (QWord(Trunc(Double(A and 0))) - QWord(3)) div 5;
end;

function ThroughSingle(A: QWord): QWord; noinline;
begin
  Result := (QWord(Trunc(Single(Double(A and 0)))) - QWord(3)) div 5;
end;

function ThroughString(A: QWord): QWord; noinline;
begin
  Result := (QWord(AnsiString(Char(A and 0)) = #0) - QWord(4)) div 5;
end;

function StringLength(A: QWord): QWord; noinline;
begin
  Result := (QWord(Length(UTF8String(WideChar((A and 0) + $80)))) - QWord(5)) div 5;
end;

function MinusItself(A: QWord): QWord; noinline;
begin
  Result := ((A - A) - QWord(3)) div 5;
end;

function XorItself(A: QWord): QWord; noinline;
begin
  Result := ((A xor A) - QWord(3)) div 5;
end;

function Greater(A: QWord): Boolean; noinline;
begin
  Result := (A - A) - QWord(1) > 5;
end;

{ this one did not compile; the PowerPC code generators do not take an operation
  with two constants, which is a fault of their own }
{$ifndef CPUPOWERPC}
function Wraps(A: QWord): QWord; noinline;
begin
  Result := (A - A) - QWord(18446744071562067968);
end;
{$endif}

const
  FIFTH = QWord(3689348814741910322);

begin
  Check('((A and 0) - 3) div 5', AndZero(7), FIFTH);
  Check('((A * 0) - 3) div 5', TimesZero(7), FIFTH);
  Check('((A mod 1) - 3) mod 10', ModOne(7), 3);
  Check('((0 shl A) - 3) div 5', ZeroShifted(7), FIFTH);
  Check('(QWord(A > 255) - 3) div 5', OutOfRange(7), FIFTH);
  Check('(QWord(A in [A]) - 4) div 5', InSet(7), FIFTH);
  Check('(QWord(A in []) - 3) div 5', InEmptySet(7), FIFTH);
  Check('(QWord(300 in ASet) - 3) div 5', InNoSet([7]), FIFTH);
  Check('(QWord(1 in [A and 0, 3]) - 3) div 5', InFoundSet(7), FIFTH);
  Check('(5 div ((A and 0) + 1) - 8) div 5', ByOne(7), FIFTH);
  Check('(5 mod ((A and 0) + 1) - 3) div 5', RemainderOfOne(7), FIFTH);
  Check('(RolQWord(0, A) - 3) div 5', ZeroRotated(7), FIFTH);
  Check('(QWord(PtrUInt(Pointer(A and 0))) - 3) div 5', ThroughPointer(7), FIFTH);
  Check('(QWord(Trunc(Double(A and 0))) - 3) div 5', ThroughDouble(7), FIFTH);
  Check('(QWord(Trunc(Single(Double(A and 0)))) - 3) div 5', ThroughSingle(7), FIFTH);
  Check('(QWord(AnsiString(Char(A and 0)) = #0) - 4) div 5', ThroughString(7), FIFTH);
  Check('(QWord(Length(UTF8String(WideChar((A and 0) + $80)))) - 5) div 5', StringLength(7), FIFTH);
  Check('((A - A) - 3) div 5', MinusItself(7), FIFTH);
  Check('((A xor A) - 3) div 5', XorItself(7), FIFTH);
  Check('(A - A) - 1 > 5', Ord(Greater(7)), 1);
{$ifndef CPUPOWERPC}
  Check('(A - A) - 18446744071562067968', Wraps(7), 2147483648);
{$endif}
  if Failed then
    Halt(1);
  WriteLn('calcconst ok');
end.
