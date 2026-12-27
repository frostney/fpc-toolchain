{ the types and routines of smoke-variantrec.pas, in a unit of their own: the compiler decides how to pass a record
  here from what it parsed, and in the program from what it stored }
{$mode objfpc}
unit variantrecunit;

interface

type
  { the variants overlap, or one of them is empty }
  TEmptyOne = record
    case LongInt of
      0: ();
      1: (Number: Double);
  end;

  TEmptySingle = record
    case LongInt of
      0: ();
      1: (Number: Single);
  end;

  TSameTwice = record
    case LongInt of
      0: (Number: Double);
      1: (Other: Double);
  end;

  TSingles = record
    case LongInt of
      0: (A, B: Single);
      1: (C, D: Single);
  end;

  TMixed = record
    case LongInt of
      0: (Number: Double);
      1: (Whole: Int64);
  end;

  TKind = record
    case Kind: LongInt of
      0: ();
      1: (Number: Double);
  end;

  TKindSingle = record
    case Kind: LongInt of
      0: ();
      1: (Number: Single);
  end;

  TOuter = record
    Inner: TEmptyOne;
  end;

  TWords = record
    case LongInt of
      0: (Whole: Int64);
      1: (Low, High: LongWord);
  end;

function PassEmptyOne(A: LongInt; B: TEmptyOne; C: Double): TEmptyOne;
function PassEmptySingle(A: LongInt; B: TEmptySingle; C: Double): TEmptySingle;
function PassSameTwice(A: LongInt; B: TSameTwice; C: Double): TSameTwice;
function PassSingles(A: LongInt; B: TSingles; C: Double): TSingles;
function PassMixed(A: LongInt; B: TMixed; C: Double): TMixed;
function PassKind(A: LongInt; B: TKind; C: Double): TKind;
function PassKindSingle(A: LongInt; B: TKindSingle; C: Double): TKindSingle;
function PassOuter(A: LongInt; B: TOuter; C: Double): TOuter;
function CdeclEmptyOne(A: LongInt; B: TEmptyOne; C: Double): TEmptyOne; cdecl;
function CdeclEmptySingle(A: LongInt; B: TEmptySingle; C: Double): TEmptySingle; cdecl;
function CdeclSingles(A: LongInt; B: TSingles; C: Double): TSingles; cdecl;
function CdeclKind(A: LongInt; B: TKind; C: Double): TKind; cdecl;

{ the first argument, the number in the record and the last argument of the last call }
var
  First: LongInt;
  Second, Third: Double;

implementation

procedure Store(A: LongInt; B, C: Double);
begin
  First := A;
  Second := B;
  Third := C;
end;

function PassEmptyOne(A: LongInt; B: TEmptyOne; C: Double): TEmptyOne;
begin
  Store(A, B.Number, C);
  Result.Number := B.Number + 1;
end;

function PassEmptySingle(A: LongInt; B: TEmptySingle; C: Double): TEmptySingle;
begin
  Store(A, B.Number, C);
  Result.Number := B.Number + 1;
end;

function PassSameTwice(A: LongInt; B: TSameTwice; C: Double): TSameTwice;
begin
  Store(A, B.Number, C);
  Result.Number := B.Number + 1;
end;

function PassSingles(A: LongInt; B: TSingles; C: Double): TSingles;
begin
  Store(A, B.A + 10 * B.B, C);
  Result.A := B.A + 1;
  Result.B := B.B + 1;
end;

function PassMixed(A: LongInt; B: TMixed; C: Double): TMixed;
begin
  Store(A, B.Number, C);
  Result.Number := B.Number + 1;
end;

function PassKind(A: LongInt; B: TKind; C: Double): TKind;
begin
  Store(A, B.Number + 10 * B.Kind, C);
  Result.Kind := B.Kind + 1;
  Result.Number := B.Number + 1;
end;

function PassKindSingle(A: LongInt; B: TKindSingle; C: Double): TKindSingle;
begin
  Store(A, B.Number + 10 * B.Kind, C);
  Result.Kind := B.Kind + 1;
  Result.Number := B.Number + 1;
end;

function PassOuter(A: LongInt; B: TOuter; C: Double): TOuter;
begin
  Store(A, B.Inner.Number, C);
  Result.Inner.Number := B.Inner.Number + 1;
end;

function CdeclEmptyOne(A: LongInt; B: TEmptyOne; C: Double): TEmptyOne; cdecl;
begin
  Store(A, B.Number, C);
  Result.Number := B.Number + 1;
end;

function CdeclEmptySingle(A: LongInt; B: TEmptySingle; C: Double): TEmptySingle; cdecl;
begin
  Store(A, B.Number, C);
  Result.Number := B.Number + 1;
end;

function CdeclSingles(A: LongInt; B: TSingles; C: Double): TSingles; cdecl;
begin
  Store(A, B.A + 10 * B.B, C);
  Result.A := B.A + 1;
  Result.B := B.B + 1;
end;

function CdeclKind(A: LongInt; B: TKind; C: Double): TKind; cdecl;
begin
  Store(A, B.Number + 10 * B.Kind, C);
  Result.Kind := B.Kind + 1;
  Result.Number := B.Number + 1;
end;

end.
