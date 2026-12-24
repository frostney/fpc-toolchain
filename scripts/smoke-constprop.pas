{ %OPT=-O3 }
{ smoke-constprop.pas: the smoke row <target>:constprop (SMOKE_CONSTPROP in toolchain.conf), compiled with the options
  of its first line. Constant propagation (from -O3) went on using a constant after the variable was written under
  another name (checks 1 to 5), or by a routine that a for loop calls (checks 6 to 11, 10 and 11 in an inlined
  routine), also through an address that a virtual method kept (check 13; patches 0175 and 0176, issue 84). The variable
  in check 12 does not change. Prints "constprop ok". }
{$mode objfpc}{$inline on}{$R-}{$Q-}
program constprop;

type
  TKeeper = class
    procedure Keep(var AValue: LongInt); virtual;
  end;

  TTargetKeeper = class(TKeeper)
    procedure Keep(var AValue: LongInt); override;
  end;

var
  G, Zero: LongInt;
  Items: array[0..3] of LongInt;
  Target: PLongInt;

threadvar
  T: LongInt;

procedure Check(AActual, AExpected: LongInt; ACode: Integer);
begin
  if AActual <> AExpected then
    begin
      WriteLn('constprop FAIL: ', ACode, ', got ', AActual, ', expected ', AExpected);
      Halt(ACode);
    end;
end;

procedure Bump; noinline;
begin
  Inc(G);
  Inc(T);
end;

{ a store through another name follows the assignment }
procedure ParameterThenGlobal(var AValue: LongInt); noinline;
var
  V: LongInt;
begin
  AValue := 5;
  G := 9;
  V := AValue + Zero;
  Check(V, 9, 1);
end;

procedure GlobalThenParameter(var AValue: LongInt); noinline;
var
  V: LongInt;
begin
  G := 5;
  AValue := 9;
  V := G + Zero;
  Check(V, 9, 2);
end;

procedure ParameterThenParameter(var AFirst, ASecond: LongInt); noinline;
var
  V: LongInt;
begin
  AFirst := 5;
  ASecond := 9;
  V := AFirst + Zero;
  Check(V, 9, 3);
end;

procedure ParameterThenElement(var AValue: LongInt; AIndex: LongInt); noinline;
var
  V: LongInt;
begin
  AValue := 5;
  Items[AIndex] := 9;
  V := AValue + Zero;
  Check(V, 9, 4);
end;

procedure GlobalThenLoop(var AValue: LongInt; ALast: LongInt); noinline;
var
  I, V: LongInt;
begin
  G := 5;
  for I := 1 to ALast do
    AValue := AValue + 1;
  V := G + Zero;
  Check(V, 7, 5);
end;

{ a call in a loop that reads the variable changes it }
procedure GlobalInLoop(ALast: LongInt); noinline;
var
  I, V: LongInt;
begin
  V := Zero;
  G := 5;
  for I := 1 to ALast do
    begin
      V := V * 10 + G;
      Bump;
    end;
  Check(V, 567, 6);
end;

procedure ParameterInLoop(var AValue: LongInt; ALast: LongInt); noinline;
var
  I, V: LongInt;
begin
  V := Zero;
  AValue := 5;
  for I := 1 to ALast do
    begin
      V := V * 10 + AValue;
      Bump;
    end;
  Check(V, 567, 7);
end;

procedure NestedInLoop(ALast: LongInt); noinline;
var
  I, V, L: LongInt;

  procedure Next;
  begin
    Inc(L);
  end;

begin
  V := Zero;
  L := 5;
  for I := 1 to ALast do
    begin
      V := V * 10 + L;
      Next;
    end;
  Check(V, 567, 8);
end;

procedure ThreadvarInLoop(ALast: LongInt); noinline;
var
  I, V: LongInt;
begin
  V := Zero;
  T := 5;
  for I := 1 to ALast do
    begin
      V := V * 10 + T;
      Bump;
    end;
  Check(V, 567, 9);
end;

{ an inlined routine's local and parameter, changed through their address }
procedure BumpThrough; noinline;
begin
  Inc(Target^);
end;

procedure InlineLocal(ALast: LongInt); inline;
var
  I, V, L: LongInt;
begin
  Target := @L;
  V := Zero;
  L := 5;
  for I := 1 to ALast do
    begin
      V := V * 10 + L;
      BumpThrough;
    end;
  G := V;
end;

procedure InlineParameter(AValue, ALast: LongInt); inline;
var
  I, V: LongInt;
begin
  Target := @AValue;
  V := Zero;
  AValue := 5;
  for I := 1 to ALast do
    begin
      V := V * 10 + AValue;
      BumpThrough;
    end;
  G := V;
end;

procedure InlinedInLoop(ALast: LongInt); noinline;
begin
  InlineLocal(ALast);
  Check(G, 567, 10);
  InlineParameter(7, ALast);
  Check(G, 567, 11);
end;

{ not changed }
procedure LocalInLoop(ALast: LongInt); noinline;
var
  I, V, L: LongInt;
begin
  V := Zero;
  L := 5;
  for I := 1 to ALast do
    begin
      V := V * 10 + L;
      Bump;
    end;
  Check(V, 555, 12);
end;

{ an override that keeps the address of its parameter }
procedure TKeeper.Keep(var AValue: LongInt);
begin
end;

procedure TTargetKeeper.Keep(var AValue: LongInt);
begin
  Target := @AValue;
end;

procedure BumpTarget; noinline;
begin
  Inc(Target^);
end;

procedure VirtualThenLoop(AKeeper: TKeeper; ALast: LongInt); noinline;
var
  I, V, L: LongInt;
begin
  V := Zero;
  L := Zero;
  AKeeper.Keep(L);
  L := 5;
  for I := 1 to ALast do
    begin
      V := V * 10 + L;
      BumpTarget;
    end;
  Check(V, 567, 13);
end;

var
  Keeper: TTargetKeeper;

begin
  ParameterThenGlobal(G);
  GlobalThenParameter(G);
  ParameterThenParameter(G, G);
  ParameterThenElement(Items[2], 2);
  GlobalThenLoop(G, 2);
  GlobalInLoop(3);
  ParameterInLoop(G, 3);
  NestedInLoop(3);
  ThreadvarInLoop(3);
  InlinedInLoop(3);
  LocalInLoop(3);
  Keeper := TTargetKeeper.Create;
  VirtualThenLoop(Keeper, 3);
  Keeper.Free;
  WriteLn('constprop ok');
end.
