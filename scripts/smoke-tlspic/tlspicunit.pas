{ thread variables of a second unit for smoke-tlspic.pas and smoke-tlslib/ }
unit tlspicunit;

interface

threadvar
  U: LongInt;
  V: array[0..3] of LongInt;

function NextOfUnit: LongInt;

implementation

threadvar
  W: LongInt;

function NextOfUnit: LongInt;
begin
  Inc(U, 10);
  Inc(V[2], 100);
  Inc(W, 1000);
  NextOfUnit := U + V[2] + W;
end;

end.
