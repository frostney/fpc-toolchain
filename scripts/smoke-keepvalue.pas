{ %OPT=-O2 }
{ smoke-keepvalue.pas: the smoke row <target>:keepvalue (SMOKE_KEEPVALUE in toolchain.conf). The optimizer removed the
  conversion of a single to a double when the double became the same single again, although the double was still used
  (patch 0346, issue #238). Whether it does depends on the registers, so the routine is one that was found with random
  programs. Prints "keepvalue ok", or each wrong value and exits with 1. }
{$mode objfpc}
program keepvalue;

var
  Failures: LongInt;

procedure CheckNumber(const What: string; Got, Wanted: Double);
begin
  if Got = Wanted then
    Exit;
  Inc(Failures);
  WriteLn('wrong: ', What, ' is ', Got, ', not ', Wanted);
end;

procedure SingleDoubleSingle(A: Single; B: Double);
var
  First, Second, Start: Single;
  Exact, Other: Double;
begin
  First := B * Single(0.125);
  Second := B + Single(9.0);
  Start := B + Single(3.0);
  Exact := A + Double(9.125);
  Other := A - Double(8.75);
  Exact := Start;
  Second := Exact;
  First := Exact;
  if Other > Other then
  begin
  end;
  CheckNumber('a single from a double', First, 1.0);
end;

begin
  SingleDoubleSingle(1.75, -2.0);
  if Failures > 0 then
    Halt(1);
  WriteLn('keepvalue ok');
end.
