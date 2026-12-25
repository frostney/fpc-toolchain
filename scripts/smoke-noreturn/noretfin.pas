{ noretfin.pas: a unit of smoke-noreturn.pas whose finalization raises an exception. A program's main routine is
  noreturn too, and the exception leaves it on its way to the handler of unhandled exceptions. }
{$mode objfpc}
unit noretfin;

interface

implementation

uses
  SysUtils;

finalization
  raise Exception.Create('from the finalization');
end.
