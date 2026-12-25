{ Named by the -Fa option of smoke-autounit.pas. }
{$mode objfpc}
unit autotwo;

interface

function TwoValue: LongInt;

implementation

uses
  autoone;

function TwoValue: LongInt;
begin
  Result := OneValue + 2;
end;

initialization
  InitOrder := InitOrder + 'two ';
end.
