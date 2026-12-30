{ %OPT=-O2 }
{ smoke-emptyset.pas: the smoke row <target>:emptyset (SMOKE_EMPTYSET in toolchain.conf). Nothing is in the empty set.
  When a routine with a set parameter was inlined and got [], the compiler answered "true" for "in", at every
  optimization level (patch 0355, issue #252). Prints "emptyset ok", or the wrong answers and exits with 1. }
{$mode objfpc}
{$inline on}
program emptyset;

type
  TColor = (Red, Green, Blue);
  TColors = set of TColor;
  TBytes = set of Byte;

var
  Failed: Boolean = False;

procedure Check(const AName: string; AGot, AExpected: Boolean);
begin
  if AGot = AExpected then
    Exit;
  WriteLn(AName, ' is ', AGot);
  Failed := True;
end;

function ByConst(AColor: TColor; const ASet: TColors): Boolean; inline;
begin
  Result := AColor in ASet;
end;

function ByValue(AColor: TColor; ASet: TColors): Boolean; inline;
begin
  Result := AColor in ASet;
end;

function NotIn(AValue: Byte; const ASet: TBytes): Boolean; inline;
begin
  Result := not (AValue in ASet);
end;

function Pick(AColor: TColor; const ASkip: TColors): LongInt; inline;
begin
  if AColor in ASkip then
    Result := -1
  else
    Result := Ord(AColor);
end;

procedure Run(AColor: TColor; AValue: Byte); noinline;
begin
  Check('Green in [] (const)', ByConst(AColor, []), False);
  Check('Green in [] (value)', ByValue(AColor, []), False);
  Check('not (7 in [])', NotIn(AValue, []), True);
  Check('Green is picked', Pick(AColor, []) = 1, True);
  Check('Green in [Green]', ByConst(AColor, [Green]), True);
  Check('Green in [Red, Blue]', ByValue(AColor, [Red, Blue]), False);
end;

begin
  Run(Green, 7);
  if Failed then
    Halt(1);
  WriteLn('emptyset ok');
end.
