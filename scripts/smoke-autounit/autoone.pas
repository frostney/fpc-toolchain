{ Named by the -Fa option of smoke-autounit.pas. }
{$mode objfpc}
unit autoone;

interface

var
  InitOrder: string[16];

function OneValue: LongInt;

implementation

uses
  SysUtils, autotwo;

function OneValue: LongInt;
begin
  Result := StrToInt('40');
end;

initialization
  if TwoValue <> 42 then
    Halt(3);
  InitOrder := InitOrder + 'one ';
end.
