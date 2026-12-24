{ %OPT=-O1 }
{ smoke-testsize.pas: the smoke row <target>:testsize (SMOKE_TESTSIZE in toolchain.conf), compiled with the
  options of its first line. A counter in memory tested in its low byte or word right after its increment. Until
  patch 0145 of 3.3.1 the x86 peephole optimizer removed that test after the add (OpTest/Or2Op), so the branch read
  the add's flags and held only when the whole counter wrapped to 0 (fpc-toolchain issue 23). The last check is a
  LongWord that is stored and loaded again: until patch 0190 of 3.3.1 it kept the sign of the 64-bit value it came from
  on x86_64 (fpc-toolchain issue 103). Prints "testsize ok". }
{$mode objfpc}
program testsize;

type
  TRec = record
    Pad, Count: LongInt;
  end;

var
  Hits, Failures: LongInt;
  GI: LongInt;
  Total: Int64;

procedure Check(const What: string; Expected: LongInt);
begin
  if Hits <> Expected then
  begin
    WriteLn('testsize FAIL: ', What, ': ', Hits, ', expected ', Expected);
    Inc(Failures);
  end;
  Hits := 0;
end;

procedure LocalByte(N: LongInt);
var
  I: LongInt;
begin
  I := 0;
  while I < N do
  begin
    Inc(I);
    if (I and 255) = 0 then
      Inc(Hits);
  end;
end;

procedure LocalWord(N: LongInt);
var
  I: LongInt;
begin
  I := 0;
  while I < N do
  begin
    Inc(I);
    if (I and $FFFF) <> 0 then
      Inc(Hits);
  end;
end;

procedure LocalDec(N: LongInt);
var
  I: Int64;
begin
  I := N;
  while I > 0 do
  begin
    Dec(I);
    if (I and 255) = 0 then
      Inc(Hits);
  end;
end;

procedure RecordField(N: LongInt);
var
  R: TRec;
begin
  R.Pad := 0;
  R.Count := 0;
  while R.Count < N do
  begin
    R.Count := R.Count + 1;
    if (R.Count and 255) = 0 then
      Inc(Hits);
  end;
end;

procedure Global(N: LongInt);
begin
  GI := 0;
  while GI < N do
  begin
    Inc(GI, 2);
    if (GI and 255) = 0 then
      Inc(Hits);
  end;
end;

procedure StoreLow(B: Int64);
var
  A: LongWord;
begin
  A := B - 15;
  Total := A;
end;

begin
  Hits := 0;
  Failures := 0;
  LocalByte(1024);
  Check('Inc(I); (I and 255) = 0', 4);
  LocalWord(3 * 65536);
  Check('Inc(I); (I and $FFFF) <> 0', 3 * 65536 - 3);
  LocalDec(1024);
  Check('Dec(I) of an Int64', 4);
  RecordField(1024);
  Check('a record field', 4);
  Global(1024);
  Check('Inc(I, 2) of a global', 4);
  StoreLow(0);
  Hits := Ord(Total = 4294967281);
  Check('a LongWord stored and loaded again', 1);
  if Failures <> 0 then
    Halt(1);
  WriteLn('testsize ok');
end.
