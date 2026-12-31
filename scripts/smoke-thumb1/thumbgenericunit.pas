{ thumbgenericunit.pas: the unit that thumbgeneric.pas uses. The smoke row arm-linux:thumb1 builds it for ARMv4T, a
  processor without Thumb-2, before it builds the program for another processor (patch 0394, issue #263). }
{$mode delphi}
unit thumbgenericunit;

interface

type
  TFolder = class
    class function Fold<T>(const Values: array of T; Seed: LongInt): LongInt;
  end;

{ the last two parameters are passed on the stack, so the routine that calls it needs a frame pointer }
function Six(A, B, C, D, E, F: LongInt): LongInt;

implementation

function Six(A, B, C, D, E, F: LongInt): LongInt;
begin
  Result := A + 2 * B + 3 * C + 5 * D + 7 * E + 11 * F;
end;

{ more variables are in use at the same time than there are registers, so the compiler takes each register it may }
class function TFolder.Fold<T>(const Values: array of T; Seed: LongInt): LongInt;
var
  I, A, B, C, D, E, F, G, H: LongInt;
begin
  A := Seed;
  B := Seed + 1;
  C := Seed + 2;
  D := Seed + 3;
  E := Seed + 4;
  F := Seed + 5;
  G := Seed + 6;
  H := 0;
  for I := 0 to High(Values) do
  begin
    H := H + Six(A, B, C, D, E, F) + G + SizeOf(Values[I]);
    A := A + B;
    B := B xor C;
    C := C + I;
    D := D - E;
    E := E + F;
    F := F xor G;
    G := G + 1;
  end;
  Result := A + B + C + D + E + F + G + H;
end;

end.
