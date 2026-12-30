{ %OPT=-O2 }
{ smoke-ssemove.pas: the smoke row <target>:ssemove (SMOKE_SSEMOVE in toolchain.conf). To copy a larger record, the
  compiler adds a call of Move. On i386 with SSE2 the compiler did not know that a call it adds overwrites the SSE
  registers, so a value in one of them was lost (patch 0348, issue #242). Prints "ssemove ok", or the wrong sum and
  exits with 1. }
{$mode objfpc}
{$ifdef CPUI386}
{$fputype SSE2}
{$endif}
program ssemove;

type
  TLarge = record
    Values: array[0..13] of LongInt;
  end;

var
  Source, Dest: TLarge;
  Sum: Double;
  I: LongInt;

{ the compiler adds a call only to a routine that makes calls }
procedure Add(Value: Double); noinline;
begin
  Sum := Sum + Value;
end;

procedure CopyRecord(A, B: Double); noinline;
var
  Product, Difference: Double;
begin
  Product := A * B;
  Difference := A - B;
  Dest := Source;
  Add(A);
  Add(B * 10 + Product * 100 + Difference * 1000);
end;

begin
  for I := 0 to High(Source.Values) do
    Source.Values[I] := I + 1;
  CopyRecord(3, 2);
  if (Sum <> 1623) or (Dest.Values[High(Dest.Values)] <> 14) then
  begin
    WriteLn('wrong: the sum is ', Sum:0:2, ', not 1623.00');
    Halt(1);
  end;
  WriteLn('ssemove ok');
end.
