library smokelib;

{ The library that host.c loads for the smoke row <host>:library. }
{$mode objfpc}{$H+}

uses
  {$ifdef unix}cthreads,{$endif}
  smokelibunit;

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
  SmokeDescend;

end.
