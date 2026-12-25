library smokelib;

{ The library that host.c loads for the smoke row <host>:library. }
{$mode objfpc}{$H+}

uses
  {$ifdef unix}cthreads,{$endif}
  smokelibunit;

exports
  SmokeWork,
  SmokeWatchFinalization;

end.
