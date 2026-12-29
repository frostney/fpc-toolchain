{ the library of the smoke row arm-linux:tlslib: thread variables that it does not export, in two units }
library tlslib;

uses
  tlspicunit;

threadvar
  A: LongInt;
  B: Double;
  C: array[0..9] of Byte;

function Next: LongInt; cdecl;
begin
  Inc(A);
  B := B + 1;
  Inc(C[3], 2);
  Next := A + Trunc(B) + C[3] + NextOfUnit;
end;

exports
  Next;

end.
