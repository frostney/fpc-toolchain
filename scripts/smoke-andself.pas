{ %OPT=-O3 -CpCOREAVX2 }
{ smoke-andself.pas: the smoke row <target>:andself (SMOKE_ANDSELF in toolchain.conf). One instruction reads a number
  twice, as "andn" of BMI does for N and not N. The peephole optimizer put the number's place in memory into the
  instruction and removed the load of its register, which the instruction still read (patch 0352, issue #246). It
  needs a routine with so many variables that the result goes to another register than the number. Prints "andself ok",
  or the wrong numbers and exits with 1. A processor without AVX2 and BMI runs no check. }
{$mode objfpc}
{$Q-}
{$R-}
program andself;

uses
  cpu;

type
  EStop = class
  end;

  TValues = record
    A: LongInt;
    B: Double;
    C: Byte;
    D: Int64;
    E: Word;
    F: LongWord;
    G: SmallInt;
    H: QWord;
  end;

var
  Values: array[0..3] of TValues;
  Failed: Boolean = False;

procedure Check(const Name: string; Found, Expected: Int64);
begin
  if Found = Expected then
    Exit;
  WriteLn('wrong: ', Name, ' is ', Found, ', not ', Expected);
  Failed := True;
end;

procedure AndNotSelf(A: Single; B: Double; N: LongInt); noinline;
var
  D3: Double;
  L0: LongInt;
  L1: LongInt;
  Q0: Int64;
  Q1: Int64;
  W2: Word;
  W3: Word;
  W4: Word;
  B0: ShortInt;
  U3: QWord;
  U4: QWord;
  Copied: TValues;
begin
  Copied := Values[3];
  D3 := B - Double(3.0);
  L0 := LongInt(Int64(N) * 31654 + 486);
  Q0 := Int64(Int64(N) * 41689 + 327);
  Q1 := Int64(Int64(N) * 11284 + 672);
  W3 := Word(Int64(N) * 45389 + 529);
  W4 := Word(Int64(N) * 38443 + 188);
  U4 := QWord(Int64(N) * 52998 + 951);
  L1 := Trunc(D3);
  try
    L1 := LongInt(L1 and LongInt(not L1));
    if Odd(L0) then
      raise EStop.Create;
  except
    W3 := Word(Copied.E or W4);
  end;
  Check('L1 and not L1', L1, 0);
  Check('Q0', Q0, Int64(N) * 41689 + 327);
  Check('Q1', Q1, Int64(N) * 11284 + 672);
end;

begin
  if not AVX2Support or not BMI1Support then
  begin
    WriteLn('andself ok (no AVX2 or BMI)');
    Exit;
  end;
  AndNotSelf(4.125, -1.25, -77489);
  AndNotSelf(4.125, 1.0E6, 77488);
  AndNotSelf(4.125, -1.0E9, 5);
  if Failed then
    Halt(1);
  WriteLn('andself ok');
end.
