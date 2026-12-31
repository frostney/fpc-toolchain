library smokelib;

{ The library that host.c loads for the smoke row <host>:library. }
{$mode objfpc}{$H+}

uses
  {$ifdef unix}cthreads,{$endif}
  smokelibunit;

{$if defined(linux) and defined(cpux86_64)}
{ smokectls.c: thread variables of C code in a Pascal library }
{$L smokectls.o}
function smoke_c_variables: LongInt; cdecl; external;

function SmokeCVariables: LongInt; cdecl;
begin
  Result := smoke_c_variables;
end;

exports
  SmokeCVariables;
{$endif}

exports
  SmokeWork,
  SmokeWatchFinalization,
  SmokeRaise,
  SmokeConvert,
  SmokeRecord,
  SmokeWriteError,
  SmokeShare,
  SmokeSharedCount,
  SmokeAllocate,
  SmokeLeak,
  SmokeFill,
  SmokeGrow,
  SmokeAttach,
  SmokeDetach,
  SmokeCount,
  SmokeUseThreadVars,
  SmokeLoop,
  SmokeOverflow,
  SmokeThreadOverflow,
  SmokeDescend,
  SmokeStackChecking,
  SmokeWalk;

end.
