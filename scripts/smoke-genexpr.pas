{ smoke-genexpr.pas: the smoke row <target>:genexpr (SMOKE_GENEXPR in toolchain.conf). In mode Delphi, a generic with
  its type arguments was only read right as the first and only operand of an expression: "N + TMath.Same<LongInt>(1)"
  gave no code at all, "TMath.Same<LongInt>(1) + N" a syntax error. Uses generics at every place of an expression, and
  compares names that a generic also has. Prints "genexpr ok". }
{$mode delphi}
{$if FPC_FULLVERSION >= 30300}
{$define ANONYMOUS}
{$modeswitch anonymousfunctions}{$modeswitch functionreferences}
{$endif}
program genexpr;

uses
  genexprplain, genexprgeneric;

type
  TPair = record
    X: LongInt;
    class operator Add(const A, B: TPair): TPair;
  end;

  TBox<T> = class
    F: T;
    class var Shared: LongInt;
    class function Size: LongInt; static;
  end;

  { a class and a generic with one name }
  TPlain = class
  end;

  TPlain<T> = class
    F: T;
    class function Size: LongInt; static;
  end;

  TMath = class
    class function Same<T>(A: T): T; static;
    class function Second<A, B>(X: A; Y: B): B; static;
    class function Over<T>(A: T): T; overload; static;
    class function Over: LongInt; overload; static;
    class function Make<T>: TMath; static;
    class function Pack<T>(A: T): TPlain<T>; static;
    function Inst<T>(A: T): T;
    function Own: LongInt;
  end;

  TSum = class
    Start: LongInt;
    function Plus<T>(A: T): LongInt; overload;
    function Plus: LongInt; overload;
  end;

  { its methods use another object, not their own }
  TUser = class(TSum)
    Other: TSum;
    procedure Use;
  end;

  { the overloads that are not generic need parameters }
  TWide = class
    function Wide(A: LongInt): LongInt; overload;
    function Wide<T>(A: T): LongInt; overload;
    procedure Use;
  end;

  TWideRec = record
    function Wide(A: LongInt): LongInt; overload;
    function Wide<T>(A: T): LongInt; overload;
    procedure Use;
  end;

  { a field and a generic with one name }
  TBag = class
    Item: LongInt;
  type
    Item<T> = class
      class function Size: LongInt; static;
    end;
  end;

  { another type with the name of a generic of a unit }
  Kind = TUser;

  { a nested type with the name of a generic }
  TOuter = class
  type
    TBox = class
    end;
    procedure Use(O: TObject);
  end;

{$ifdef ANONYMOUS}
  TProc = reference to procedure;
{$endif}

const
  { the type that is not generic is found first }
  ConstSize = SizeOf(Kind<LongInt>) + 1;
  Meta: TClass = Kind<LongInt>;

var
  Checks, Failures: LongInt;

class operator TPair.Add(const A, B: TPair): TPair;
begin
  Result.X := A.X + B.X;
end;

class function TBox<T>.Size: LongInt;
begin
  Result := SizeOf(T);
end;

class function TPlain<T>.Size: LongInt;
begin
  Result := SizeOf(T);
end;

class function TMath.Same<T>(A: T): T;
begin
  Result := A;
end;

class function TMath.Second<A, B>(X: A; Y: B): B;
begin
  Result := Y;
end;

class function TMath.Over<T>(A: T): T;
begin
  Result := A;
end;

class function TMath.Over: LongInt;
begin
  Result := 40;
end;

class function TMath.Make<T>: TMath;
begin
  Result := TMath.Create;
end;

class function TMath.Pack<T>(A: T): TPlain<T>;
begin
  Result := TPlain<T>.Create;
  Result.F := A;
end;

function TMath.Inst<T>(A: T): T;
begin
  Result := A;
end;

function TMath.Own: LongInt;
begin
  Result := 1 + Inst<LongInt>(2) * Same<LongInt>(3);
end;

function First<T>(A: T): T; overload;
begin
  Result := A;
end;

function First: LongInt; overload;
begin
  Result := 30;
end;

procedure Equal(Got, Want: LongInt);
begin
  Inc(Checks);
  if Got = Want then
    Exit;
  Inc(Failures);
  WriteLn('wrong: check ', Checks, ' got ', Got, ' instead of ', Want);
end;

procedure Holds(Right: Boolean);
begin
  Equal(Ord(Right), 1);
end;

function TSum.Plus<T>(A: T): LongInt;
begin
  Result := Start + SizeOf(T);
end;

function TSum.Plus: LongInt;
begin
  Result := Start;
end;

procedure TUser.Use;
begin
  { 63: the object of a with statement }
  with Other do
  begin
    Equal(Plus<Word>(1), 12);
    Equal(1 + Plus<Word>(1), 13);
    Equal(Plus<Word>(1) + 1, 13);
    Holds(Plus < 11);
    Holds(not (1 + Plus < 11));
  end;
end;

function TWide.Wide(A: LongInt): LongInt;
begin
  Result := 100 + A;
end;

function TWide.Wide<T>(A: T): LongInt;
begin
  Result := SizeOf(T);
end;

procedure TWide.Use;
begin
  Equal(Wide<Word>(1), 2);
  Equal(1 + Wide<Word>(1) * 2, 5);
  Equal(Wide(1), 101);
end;

function TWideRec.Wide(A: LongInt): LongInt;
begin
  Result := 100 + A;
end;

function TWideRec.Wide<T>(A: T): LongInt;
begin
  Result := SizeOf(T);
end;

procedure TWideRec.Use;
begin
  Equal(Wide<Word>(1), 2);
  Equal(1 + Wide<Word>(1) * 2, 5);
  Equal(Wide(1), 101);
end;

class function TBag.Item<T>.Size: LongInt;
begin
  Result := SizeOf(T);
end;

procedure TOuter.Use(O: TObject);
begin
  Equal(TBox<Word>.Size, 2);
  Equal(1 + TBox<Word>.Size, 3);
  Holds(O is TBox<Word>);
end;

function First(A: LongInt; B: LongInt = SizeOf(Kind<LongInt>)): LongInt; overload;
begin
  Result := A + B;
end;

{$ifdef ANONYMOUS}
function Later: TProc;
var
  M: TSum;
begin
  M := TSum.Create;
  M.Start := 10;
  with M do
    Result := procedure
      begin
        Equal(Plus<Word>(1), 12);
        Equal(1 + Plus<Word>(1), 13);
        Holds(Plus < 11);
      end;
end;
{$endif}

procedure Test;
var
  N, I, Sum: LongInt;
  M: TMath;
  O: TObject;
  S: string;
  P: TPair;
  U: TUser;
  W: TWide;
  R: TWideRec;
  B: TBag;
  Q: TOuter;
{$ifdef ANONYMOUS}
  Proc: TProc;
{$endif}
begin
  N := 2;
  M := TMath.Create;
  O := TPlain<LongInt>.Create;
  { 1: methods }
  Equal(TMath.Same<LongInt>(1), 1);
  Equal(N + TMath.Same<LongInt>(1), 3);
  Equal(TMath.Same<LongInt>(1) + N, 3);
  Equal(TMath.Same<LongInt>(4) - TMath.Same<LongInt>(1) * TMath.Same<LongInt>(3), 1);
  Equal(-TMath.Same<LongInt>(4), -4);
  Equal(N + TMath.Same<LongInt>(1) shl 1, 4);
  Equal(TMath.Same<LongInt>(7) div N mod 2, 1);
  Equal(N + TMath.Second<string, LongInt>('x', 5), 7);
  Equal(TMath.Second<string, LongInt>('x', 5) + N, 7);
  Equal(N + M.Inst<LongInt>(1), 3);
  { 11: }
  Equal(M.Inst<LongInt>(1) + N, 3);
  Equal(M.Own, 7);
  Holds(not TMath.Same<Boolean>(False));
  Holds(N = TMath.Same<LongInt>(2));
  Holds(TMath.Same<LongInt>(2) = N);
  Holds(N < TMath.Same<LongInt>(3));
  Holds(TMath.Same<LongInt>(1) < N);
  Holds(TMath.Same<LongInt>(2) < TMath.Same<LongInt>(3));
  Holds((N > 1) and TMath.Same<Boolean>(True));
  Holds(TMath.Same<LongInt>(7) in [6..8]);
  { 21: }
  Holds(TMath.Same<TBox<Word>>(nil) = nil);
  S := 'a';
  S := S + TMath.Same<string>('b') + 'c';
  Holds(S = 'abc');
  P.X := 3;
  P := P + TMath.Same<TPair>(P);
  Equal(P.X, 6);
  { 24: a method with the name of a generic one }
  Equal(TMath.Over<LongInt>(5) + N, 7);
  Equal(N + TMath.Over<LongInt>(5), 7);
  Equal(TMath.Over + N, 42);
  Holds(TMath.Over < 41);
  Holds(N + TMath.Over < 43);
  Holds(not (N + TMath.Over < 42));
  Holds(N + TMath.Over < 40 + TMath.Over);
  Holds((TMath.Over < 41) and (N < 3));
  { 32: classes }
  Equal(TBox<Word>.Size + N, 4);
  Equal(N + TBox<Word>.Size, 4);
  Equal(TBox<Word>.Size * TBox<Int64>.Size + N, 18);
  Equal(N + TPlain<Word>.Size, 4);
  Equal(N + TBox<TBox<Word>>.Size, 2 + SizeOf(Pointer));
  TBox<Word>.Shared := 3;
  Equal(N + TBox<Word>.Shared, 5);
  Holds((O is TPlain<LongInt>) and (N < 3));
  Holds((O is TPlain) < True);
  Equal(N + (O as TPlain<LongInt>).F, 2);
  { 41: what a generic gives has a generic, too }
  Equal(TMath.Make<Word>().Inst<LongInt>(4), 4);
  Equal(N + TMath.Make<Word>().Inst<LongInt>(4) * N, 10);
  Equal(TMath.Make<Word>.Make<Byte>().Inst<LongInt>(4) + N, 6);
  Holds(N + TMath.Make<Word>.Over < 43);
  Equal(N + (M as TMath).Inst<LongInt>(4), 6);
  Equal(N + TMath.Pack<LongInt>(4).F, 6);
  Equal(TMath.Pack<LongInt>(4).F + N, 6);
  { 48: routines of this program }
  Equal(N + First<LongInt>(1), 3);
  Equal(First<LongInt>(1) + N, 3);
  Holds(First < 31);
  Holds(not (N + First < 32));
  Holds(First<LongInt>(3) < First);
  { 53: a variable and a routine of a unit and generics of another unit }
  Equal(Count + 1, 6);
  Holds(Count < 6);
  Holds(not (1 + Count < 6));
  Equal(1 + Count<Word>.Size, 3);
  Equal(Count<Word>.Size + 1, 3);
  Holds(Pick < 41);
  Holds(not (1 + Pick < 41));
  Equal(1 + Pick<LongInt>(3) * 2, 7);
  { 61: statements }
  Sum := 0;
  for I := TMath.Same<LongInt>(1) + 1 to 1 + TMath.Same<LongInt>(3) do
    Sum := Sum + I;
  Equal(Sum, 9);
  case TMath.Same<LongInt>(3) + N of
    5: Inc(Sum);
  end;
  if N < TMath.Same<LongInt>(3) then
    Inc(Sum);
  TMath.Same<LongInt>(7);
  Equal(Sum, 11);
  U := TUser.Create;
  U.Start := 1000;
  U.Other := TSum.Create;
  U.Other.Start := 10;
  U.Use;
  { 68: more than one comparison }
  Holds(First < Pick < True = False);
  Holds(Pick < First < True);
  Holds(First < 31 < False = False);
  Holds((First < Pick) = (Count < 6));
  { 72: methods whose other overloads need parameters }
  W := TWide.Create;
  W.Use;
  R.Use;
  { 78: a field with the name of a generic }
  B := TBag.Create;
  B.Item := 4;
  Holds(B.Item < 5);
  Holds(not (1 + B.Item < 5));
  Equal(1 + TBag.Item<Word>.Size, 3);
  { 81: a type with the name of a generic }
  Equal(1 + Kind<Word>.Size, 3);
  Equal(Kind<Word>.Size + 1, 3);
  Holds(not (O is Kind));
  { 84: constants }
  Equal(ConstSize, SizeOf(Pointer) + 1);
  Holds(Meta = Kind<LongInt>);
  Equal(First(1), 1 + SizeOf(Pointer));
  Q := TOuter.Create;
  Q.Use(TBox<Word>.Create);
{$ifdef ANONYMOUS}
  { 90: the object of a with statement in an anonymous function }
  Proc := Later();
  Proc();
{$else}
  Inc(Checks, 3);
{$endif}
end;

begin
  Test;
  if (Failures = 0) and (Checks = 92) then
    WriteLn('genexpr ok')
  else
  begin
    WriteLn(Failures, ' of ', Checks, ' wrong');
    Halt(1);
  end;
end.
