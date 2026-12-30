{ the library of the smoke row arm-linux:tlslib: thread variables that it does not export, in two units, an ordinary
  variable, and a case with a jump table }
library tlslib;

uses
  tlspicunit;

threadvar
  A: LongInt;
  B: Double;
  C: array[0..9] of Byte;

var
  Plain: array[0..9] of LongInt;

function Same(N: LongInt): LongInt;
begin
  case N of
    0: Same := 0;
    1: Same := 1;
    2: Same := 2;
    3: Same := 3;
    4: Same := 4;
    5: Same := 5;
    6: Same := 6;
    7: Same := 7;
    8: Same := 8;
    9: Same := 9;
  else
    Same := -1;
  end;
end;

function Next: LongInt; cdecl;
begin
  Inc(A);
  B := B + 1;
  Inc(C[3], 2);
  Plain[7] := A;
  Next := Same(Plain[7]) + Trunc(B) + C[3] + NextOfUnit;
end;

exports
  Next;

end.
