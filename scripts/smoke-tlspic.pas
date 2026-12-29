{ %OPT=-Cg }
program tlspictest;

{ smoke-tlspic.pas: the smoke row <target>:tlspic (SMOKE_TLSPIC in toolchain.conf). The thread variables of a program
  that is compiled with -Cg keep their values. On ARM the constant with the place of such a variable was taken for the
  place of a GOT entry, and the program ended with runtime error 216. Prints "tlspic ok". }
uses
  tlspicunit;

threadvar
  A: LongInt;
  B: Double;
  C: array[0..9] of Byte;

function Next: LongInt;
begin
  Inc(A);
  B := B + 1;
  Inc(C[3], 2);
  Next := A + Trunc(B) + C[3] + NextOfUnit;
end;

var
  I, Got: LongInt;

begin
  for I := 1 to 3 do
  begin
    Got := Next;
    if Got <> 1114 * I then
    begin
      WriteLn('call ', I, ': ', Got, ' instead of ', 1114 * I);
      Halt(1);
    end;
  end;
  WriteLn('tlspic ok');
end.
