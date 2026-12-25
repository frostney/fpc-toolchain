program tlssect;

{ The released units of these targets keep thread variables in ELF TLS sections, so every host's compiler for them must
  do so as well: without it, a program's own thread variables were shared by all its threads (issue #121). }
{$ifndef FPC_SECTION_THREADVARS}
  {$fatal this compiler does not keep thread variables in TLS sections}
{$endif}

threadvar
  Counter: LongInt;

begin
  Counter := 41;
  Inc(Counter);
  if Counter = 42 then
    WriteLn('tlssect ok');
end.
