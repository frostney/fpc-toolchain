{ %OPT=-O2 }
{ smoke-consttemp.pas: the smoke row <target>:consttemp (SMOKE_CONSTTEMP in toolchain.conf), compiled with the options
  of its first line. From -O2 (the CONSTS switch), do_consttovar keeps the address of a threadvar, and on AArch64 of
  any global that is not a register variable, in a temp, and nothing kept that temp live after its last use: in a loop
  that synchronises no register temps (a routine with a label, or one compiled with NOREGVAR) the register allocator
  gave its register to another value, and the next iteration loaded through it (patches 0163-0164, issue 57).
  Prints "consttemp ok". }
{$mode objfpc}{$H+}{$goto on}
program consttemp;

threadvar
  Flag: Boolean;
  Depth: Integer;

type
  TKind = (kA, kB, kC, kD, kE, kF);

const
  Names: array[TKind] of AnsiString = ('a', 'b', 'c', 'd', 'e', 'f');

var
  Sum: Int64;
  Seen: Integer;
  Idx: array[TKind] of Integer;

procedure Use(A: Integer); noinline;
begin
  Sum := Sum + A;
end;

function Twice(A: Integer): Integer; inline;
begin
  Use(100);
  Result := A * 2;
end;

{ a routine with a label: its while loop synchronises no register variables }
function Loop(N: Integer): Integer;
label
  LOut;
var
  I: Integer;
begin
  I := 0;
  while True do
  begin
    Inc(I);
    if I > N then
      goto LOut;
    if Odd(I) then
    begin
      Flag := True;
      Use(I);
    end
    else
    begin
      if Flag then
        Use(1);
      Flag := False;
      Use(Twice(Depth - 1));
    end;
  end;
LOut:
  Result := I;
end;

function Len(const S: AnsiString): Integer; noinline;
begin
  if S = '' then
  begin
    WriteLn('consttemp FAIL: empty name');
    Halt(1);
  end;
  Result := Length(S);
end;

procedure Add(const S: AnsiString; I: Integer); noinline;
begin
  Inc(Seen, Length(S) + I);
end;

{$push}{$OPTIMIZATION NOREGVAR}{$R+}
{ without register variables, a for loop synchronises none either }
procedure Names2;
var
  K: TKind;
begin
  for K := Low(TKind) to High(TKind) do
  begin
    case K of
      kA..kC: Idx[K] := Len(Names[K]);
    else
      Idx[K] := Len(Names[K]) * 2;
    end;
    case K of
      kE, kF: Add('$c.' + Names[K], Idx[K]);
    else
      Add('$js.' + Names[K], Idx[K]);
    end;
  end;
end;
{$pop}

begin
  Depth := 5;
  Flag := False;
  Sum := 0;
  if (Loop(10) <> 11) or Flag or (Sum <> 25 + 5 * (1 + 100 + 8)) then
  begin
    WriteLn('consttemp FAIL: label loop, Flag=', Flag, ' Sum=', Sum);
    Halt(1);
  end;
  Sum := 0;
  Seen := 0;
  Names2;
  if (Seen <> 4 * 5 + 2 * 4 + 3 + 6) then
  begin
    WriteLn('consttemp FAIL: for loop, Sum=', Sum, ' Seen=', Seen);
    Halt(1);
  end;
  WriteLn('consttemp ok');
end.
