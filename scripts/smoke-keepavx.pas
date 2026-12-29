{ %OPT=-O2 -CfAVX }
{ smoke-keepavx.pas: the smoke row <target>:keepavx (SMOKE_KEEPAVX in toolchain.conf). The fault that
  smoke-keepvalue.pas checks, in the form that it has with AVX: the optimizer also removed the conversion of a single to
  a double when the double became a single in another register (patch 0346, issue #238). Prints "keepavx ok", or each
  wrong value and exits with 1. A processor without AVX runs no check. }
{$mode objfpc}
program keepavx;

uses
  cpu;

var
  Failures: LongInt;

procedure Check(const What: string; Got, Wanted: Double); noinline;
begin
  if Got = Wanted then
    Exit;
  Inc(Failures);
  WriteLn('wrong: ', What, ' is ', Got, ', not ', Wanted);
end;

procedure CheckAll(Product, Back: Single; Exact: Double); noinline;
begin
  Check('the product', Product, 6.0);
  Check('the single', Back, 3.0);
  Check('the double', Exact, 3.0);
end;

procedure UsedByACall(A, B: Single); noinline;
var
  Exact: Double;
begin
  Exact := A;
  B := Exact;
  CheckAll(B * 2, B, Exact);
end;

function UsedInABranch(A: Single; Same: Boolean): Double; noinline;
var
  Exact: Double;
  Back: Single;
begin
  Exact := A;
  Back := Exact;
  if Same then
    Result := Exact
  else
    Result := Back * Single(2.0);
end;

begin
  if not AVXSupport then
  begin
    WriteLn('keepavx ok (no AVX)');
    Exit;
  end;
  UsedByACall(3.0, 1.0);
  Check('the double of a branch', UsedInABranch(3.0, True), 3.0);
  Check('the single of a branch', UsedInABranch(3.0, False), 6.0);
  if Failures > 0 then
    Halt(1);
  WriteLn('keepavx ok');
end.
