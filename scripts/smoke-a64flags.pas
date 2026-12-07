{ %OPT=-O3 }
{ smoke-a64flags.pas: the smoke row <target>:a64flags (SMOKE_A64FLAGS in toolchain.conf), compiled with the options
  of its first line. On AArch64 from -O3, OptPass2Bitwise turned "and reg; ...; cmp reg, #0; b.cond" into "tst" or
  "ands" with the cmp removed even when an instruction in between, the cmp of another comparison, set the flags
  again, because RegModifiedByInstruction never reported a write of NZCV: the branch tested the other comparison
  (patch 0157). Prints "a64flags ok". }
{$mode objfpc}
program a64flags;

function F1(a, b, c: LongInt): LongInt; noinline;
var
  t: LongInt;
  r: Boolean;
begin
  t := a and 3;
  r := b < c;
  if t <> 0 then
    begin
      if r then Result := 1 else Result := 2;
    end
  else
    begin
      if r then Result := 3 else Result := 4;
    end;
end;

function F2(a, b, c: LongInt): LongInt; noinline;
var
  t, u: LongInt;
begin
  t := a and $F0;
  u := Ord(b > c);
  if t = 0 then Result := u + 10 else Result := u + 20;
end;

function F3(a: QWord; b, c: Int64): LongInt; noinline;
var
  t: QWord;
  u: LongInt;
begin
  t := a and not QWord(7);
  if b < c then u := 5 else u := 6;
  if t <> 0 then Result := u else Result := -u;
end;

procedure Check(Got, Want, Code: LongInt);
begin
  if Got <> Want then
    begin
      WriteLn('a64flags FAIL: got ', Got, ', expected ', Want, ' (case ', Code, ')');
      Halt(Code);
    end;
end;

begin
  Check(F1(1, 0, 1), 1, 1);
  Check(F1(1, 1, 0), 2, 2);
  Check(F1(4, 0, 1), 3, 3);
  Check(F1(4, 1, 0), 4, 4);
  Check(F2(16, 1, 0), 21, 5);
  Check(F2(16, 0, 1), 20, 6);
  Check(F2(1, 1, 0), 11, 7);
  Check(F2(1, 0, 1), 10, 8);
  Check(F3(8, 0, 1), 5, 9);
  Check(F3(8, 1, 0), 6, 10);
  Check(F3(1, 0, 1), -5, 11);
  Check(F3(1, 1, 0), -6, 12);
  WriteLn('a64flags ok');
end.
