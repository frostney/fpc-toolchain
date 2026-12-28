library smokeexport;

{ For the smoke row <host>:library on x86_64 Linux: a library that exports a thread variable whose declaration does not
  say so. The C library then has to allocate the thread variables of the library, as export.c, which is linked with it,
  reads that one through the dynamic linker. }
{$mode objfpc}

threadvar
  Other, Shown: LongInt;

function SmokeShown: Pointer; cdecl;
begin
  Result := @Shown;
end;

function SmokeChange: LongInt; cdecl;
begin
  Inc(Other);
  Inc(Shown, 5);
  Result := Shown + Other;
end;

exports
  SmokeShown,
  SmokeChange,
  Shown name 'U_$P$SMOKEEXPORT_$$_SHOWN';

end.
