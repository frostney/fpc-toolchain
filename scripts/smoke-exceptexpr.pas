{ smoke-exceptexpr.pas: the smoke row <target>:exceptexpr (SMOKE_EXCEPTEXPR in toolchain.conf). In the except part of a
  try statement the compiler refused a routine specialized through its type, any specialized routine in 3.2.4, and an
  anonymous function (issue #164). Uses each of them there, with and without "on", and a specialized routine in Delphi
  mode. Prints "exceptexpr ok". }
{$mode objfpc}{$h+}
{$if FPC_FULLVERSION >= 30301} { 3.2.4 has no anonymous functions }
  {$define Anonymous}
  {$modeswitch anonymousfunctions}{$modeswitch functionreferences}
{$endif}
program exceptexpr;

uses
  SysUtils, exceptdelphi;

type
  TMath = class
    generic class function Twice<T>(A: T): T; static;
  end;

  generic TBox<T> = class
    Value: T;
  end;

{$ifdef Anonymous}
  TProc = reference to procedure;
{$endif}

var
  Failures: LongInt;

generic class function TMath.Twice<T>(A: T): T;
begin
  Result := A + A;
end;

generic function Thrice<T>(A: T): T;
begin
  Result := A + A + A;
end;

{$ifdef Anonymous}
procedure Run(Proc: TProc);
begin
  Proc();
end;
{$endif}

procedure Check(Right: Boolean; const What: string);
begin
  if Right then
    Exit;
  Inc(Failures);
  WriteLn('wrong: ', What);
end;

procedure Test;
var
  Number: LongInt;
  Text: string;
  Box: specialize TBox<LongInt>;
begin
  Number := 0;
  try
    raise Exception.Create('one');
  except
    Number := TMath.specialize Twice<LongInt>(4) + specialize Thrice<LongInt>(5);
    Box := specialize TBox<LongInt>.Create;
    Box.Value := 6;
    Check(Number = 23, 'routines');
{$ifdef Anonymous}
    { its own try statement, in the except part of another }
    Run(procedure
      begin
        try
          raise Exception.Create('inner');
        except
          Number := Number + TMath.specialize Twice<LongInt>(Box.Value);
        end;
      end);
    Check(Number = 35, 'anonymous function');
{$endif}
    Box.Free;
  end;
  Text := '';
  try
    raise Exception.Create('two');
  except
    on E: EConvertError do
      Check(False, 'exception');
    on E: Exception do
    begin
      Text := TMath.specialize Twice<string>(E.Message);
{$ifdef Anonymous}
      Run(procedure
        begin
          Text := Text + specialize Thrice<string>('.');
        end);
{$else}
      Text := Text + specialize Thrice<string>('.');
{$endif}
    end;
  end;
  Check(Text = 'twotwo...', 'on');
{$ifdef Anonymous}
  try
    try
      raise Exception.Create('three');
    except
      Run(procedure
        begin
          Number := 0;
        end);
      raise;
    end;
  except
    on E: Exception do
      Text := E.Message;
  end;
  Check((Number = 0) and (Text = 'three'), 'raise after an anonymous function');
{$endif}
end;

begin
  Test;
  Check(InDelphiMode = 14, 'Delphi mode');
  if Failures = 0 then
    WriteLn('exceptexpr ok')
  else
    Halt(1);
end.
