{ thumblib.pas: the library of the smoke row arm-linux:thumb1 (SMOKE_THUMB1 in toolchain.conf), which thumbhost.pas
  loads. A routine that is exported under two names, and the methods of an interface, are reached with jumps that have
  no absolute address in the code when the library is built with -Cg (patch 0377, issue #259). }
{$mode objfpc}
{$interfaces corba}
library thumblib;

type
  ICounter = interface
    ['{7E1B0C36-9A52-4C0B-8D7F-5A0E6C2D4B11}']
    function Sum(A, B, C, D, E: LongInt): LongInt;
    function Minus(A: LongInt): LongInt;
  end;

  TCounter = class(TObject, ICounter)
    Space: array[0..99] of LongInt;
    X: LongInt;
    function Sum(A, B, C, D, E: LongInt): LongInt;
    function Minus(A: LongInt): LongInt; virtual;
  end;

function TCounter.Sum(A, B, C, D, E: LongInt): LongInt;
begin
  Result := X + A + 10 * B + 100 * C + 1000 * D + 10000 * E;
end;

function TCounter.Minus(A: LongInt): LongInt;
begin
  Result := X - A;
end;

function Work(A, B, C, D, E: LongInt): LongInt; cdecl;
var
  Counter: TCounter;
  Intf: ICounter;
begin
  Counter := TCounter.Create;
  Counter.X := 7;
  Intf := Counter;
  Result := Intf.Sum(A, B, C, D, E) * 100 + Intf.Minus(3);
  Counter.Free;
end;

exports
  Work,
  Work name 'WorkAgain';

begin
end.
