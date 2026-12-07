{ %OPT=-O3 }
{ smoke-recpromo.pas: the smoke row <target>:recpromo (SMOKE_RECPROMO in toolchain.conf), compiled with the options of
  its first line. Record field promotion (the FORLOOP switch, on from -O3) walked each if, loop or try..except node's
  children twice, so a while loop around a long "if .. else if" chain took time exponential in its length: 3.3.1+14,
  before patch 0159, never finished compiling this program, and the row's 300 s limit fails such a hang. A field
  written only in a for loop's body keeps its value when the body does not run. Prints "recpromo ok". }
program recpromo;
{$mode objfpc}
const MAXX = 64;
type
  TPair = record X, Y: Byte; end;
  TExpr = record
    Count: Integer;
    Sum: Integer;
    Kinds: array[0..MAXX - 1] of Byte;
  end;

procedure GetPair(out P: TPair); noinline;
begin
  P.X := 1; P.Y := 2;
end;

procedure Push(var E: TExpr; K: Byte); inline;
begin
  if E.Count >= MAXX then
    Exit;
  E.Kinds[E.Count] := K;
  Inc(E.Sum, K);
  Inc(E.Count);
end;

{ a while loop around a 32-branch if .. else if chain of inlined record
  field updates: record field promotion walked such a chain twice per level.
  E is a var parameter, which promotion leaves alone; the local Base, passed
  only as the out parameter of a routine that is not inlined, is what makes
  it walk the loop }
function Parse(const S: string; var E: TExpr): Integer; noinline;
var
  Base: TPair;
  I: Integer;
  C: Char;
begin
  GetPair(Base);
  E.Count := Base.X - 1; E.Sum := Base.Y - 2;
  I := 1;
  while I <= Length(S) do
  begin
    C := S[I];
    if C = 'a' then Push(E, 1)
    else if C = 'b' then Push(E, 2)
    else if C = 'c' then Push(E, 3)
    else if C = 'd' then Push(E, 4)
    else if C = 'e' then Push(E, 5)
    else if C = 'f' then Push(E, 6)
    else if C = 'g' then Push(E, 7)
    else if C = 'h' then Push(E, 8)
    else if C = 'i' then Push(E, 9)
    else if C = 'j' then Push(E, 10)
    else if C = 'k' then Push(E, 11)
    else if C = 'l' then Push(E, 12)
    else if C = 'm' then Push(E, 13)
    else if C = 'n' then Push(E, 14)
    else if C = 'o' then Push(E, 15)
    else if C = 'p' then Push(E, 16)
    else if C = 'q' then Push(E, 17)
    else if C = 'r' then Push(E, 18)
    else if C = 's' then Push(E, 19)
    else if C = 't' then Push(E, 20)
    else if C = 'u' then Push(E, 21)
    else if C = 'v' then Push(E, 22)
    else if C = 'w' then Push(E, 23)
    else if C = 'x' then Push(E, 24)
    else if C = 'y' then Push(E, 25)
    else if C = 'z' then Push(E, 26)
    else if C = 'A' then Push(E, 27)
    else if C = 'B' then Push(E, 28)
    else if C = 'C' then Push(E, 29)
    else if C = 'D' then Push(E, 30)
    else if C = 'E' then Push(E, 31)
    else if C = 'F' then Push(E, 32);
    Inc(I);
  end;
  Result := E.Count * 1000 + E.Sum;
end;

{ a field written only in a for loop's body inside a while loop keeps its
  value when the body never runs (the for loop is a nested while loop by the
  time record promotion runs: ConvertForLoops comes first) }
function ForBody(N, M: Integer): Integer; noinline;
var
  E: TExpr;
  I, J: Integer;
begin
  E.Count := 7; E.Sum := 5;
  I := 0;
  while I < N do
  begin
    for J := 1 to M do
      E.Count := J;
    Inc(E.Sum);
    Inc(I);
  end;
  Result := E.Count * 1000 + E.Sum;
end;

var
  Ok: Boolean = True;
  Ex: TExpr;
  R: Integer;
begin
  R := Parse('abzF?Ex', Ex);
  if R <> 6 * 1000 + 1 + 2 + 26 + 32 + 31 + 24 then
  begin
    WriteLn('recpromo FAIL: Parse returned ', R); Ok := False;
  end;
  if ForBody(3, 0) <> 7008 then
  begin
    WriteLn('recpromo FAIL: ForBody(3, 0) returned ', ForBody(3, 0)); Ok := False;
  end;
  if ForBody(2, 4) <> 4007 then
  begin
    WriteLn('recpromo FAIL: ForBody(2, 4) returned ', ForBody(2, 4)); Ok := False;
  end;
  if ForBody(0, 4) <> 7005 then
  begin
    WriteLn('recpromo FAIL: ForBody(0, 4) returned ', ForBody(0, 4)); Ok := False;
  end;
  if not Ok then
    Halt(1);
  WriteLn('recpromo ok');
end.
