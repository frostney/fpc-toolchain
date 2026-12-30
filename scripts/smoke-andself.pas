{ %OPT=-O2 -CpCOREAVX2 }
{ smoke-andself.pas: the smoke row <target>:andself (SMOKE_ANDSELF in toolchain.conf). One instruction reads a number
  twice, as "andn" of BMI does for N and not N. The peephole optimizer put the number's place in memory into the
  instruction and removed the load of its register, which the instruction still read (patch 0352, issue #246). The
  number is in memory because its address is taken, and the result goes to another register because it is an argument.
  Prints "andself ok", or the wrong numbers and exits with 1. A processor without AVX2 and BMI runs no check. }
{$mode objfpc}
{$Q-}
{$R-}
program andself;

uses
  cpu;

var
  Failed: Boolean = False;

procedure Store(out Place: LongInt; Number: LongInt); noinline;
begin
  Place := Number;
end;

procedure Store64(out Place: Int64; Number: Int64); noinline;
begin
  Place := Number;
end;

procedure Expect(Found, Expected: Int64); noinline;
begin
  if Found = Expected then
    Exit;
  WriteLn('wrong: ', Found, ', not ', Expected);
  Failed := True;
end;

procedure Expect32(Found, Expected: LongInt); noinline;
begin
  if Found = Expected then
    Exit;
  WriteLn('wrong: ', Found, ', not ', Expected);
  Failed := True;
end;

procedure Clear(Number: LongInt); noinline;
var
  Value: LongInt;
begin
  Store(Value, Number);
  Expect32(Value and not Value, 0);
  Expect32(Value, Number);
end;

procedure Clear64(Number: Int64); noinline;
var
  Value: Int64;
begin
  Store64(Value, Number);
  Expect(Value and not Value, 0);
  Expect(Value, Number);
end;

begin
  if not AVX2Support or not BMI1Support then
  begin
    WriteLn('andself ok (no AVX2 or BMI)');
    Exit;
  end;
  Clear(77489);
  Clear(-5);
  Clear64(12345678901);
  Clear64(-5);
  if Failed then
    Halt(1);
  WriteLn('andself ok');
end.
