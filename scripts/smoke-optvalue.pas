{ %OPT=-O3 }
{ smoke-optvalue.pas: the smoke row <target>:optvalue (SMOKE_OPTVALUE in toolchain.conf), compiled with the options
  of its first line. A value parameter of an inlined routine changed with the variable that was passed (checks 1 to 5),
  or that variable with the parameter (check 6; patch 0181, issue 87). On x86 the load of a variable was dropped when
  two address computations were merged (checks 7 and 8; patch 0182, issue 88). A folded "not" had the wrong size, an
  internal error on x86_64 (checks 9 and 10; patch 0183, issue 89). On x86 a value that is loaded and written back was
  lost, or the write was (checks 11 and 12; patch 0184, issue 90). On x86_64 an Inc of a field that the loop had just
  set did not reach memory (check 13; patch 0185, issue 92). A function wrote its result over an argument that is the
  assigned variable under another name (check 14; patch 0186, issue 94). A variable with an Initialize operator in an
  inlined routine kept its value from one call to the next (check 15; patch 0187, issue 95). On x86_64 a while loop that
  counts a field down tested the register for that field before it was loaded (checks 16 to 18; patch 0202, issue 115).
  On x86_64 Linux and macOS a loop in a branch that ends in raise lost what its next pass needs (check 19), took the
  register of a variable that is used further down (check 20, without DFA), or gave a branch inside it that raises as well
  other values (checks 21 and 22; patch 0219, issue 127).
  Upstream's fixes (issue 150): a lower value was stored through a pointer when it was not lower (check 23, patch
  0252), a while loop that counts down ran on below 0 (check 24, patch 0239), a copy through a pointer read what the
  copy before it had changed (check 25, patch 0250), "in" read half of a set in a record (check 26, patch 0248), Copy
  called the function in its argument twice (check 27, patch 0261), a comparison of the low byte of a word compared the
  word (check 28, patch 0254), and a call in a condition lost arguments to the calls that compute the later ones (check
  29, patch 0247).
  On ARM, Currency times 2 did not compile, and an integer added to a Currency was scaled twice (check 30, patches 0294
  and 0295).
  A copy of a parameter changed with the parameter (check 31, seen on i386), and a variable with another one (check 32,
  seen on x86_64), because the two shared a place in memory (patch 0331, issue 206). On x86_64 a variable lost its
  first value and had that of a parameter on the stack (check 33, patch 0333, issue 209).
  On ARM macOS a change to a small parameter on the stack changed the next one (checks 34 and 35, patch 0334, issue 213).
  On 32-bit processors other than i386 a Currency from an inlined function was scaled twice in a product, or did not
  compile (checks 36 and 37, the second with overflow checks; patch 0388, issue 261).
  Prints "optvalue ok". }
{$mode objfpc}{$modeswitch advancedrecords}{$inline on}{$R-}{$Q-}
program optvalue;

type
  TDyn = array of LongInt;
  PNode = ^TNode;
  TNode = record
    Next: PNode;
  end;
  TLarge = record
    A, B, C, D: Int64;
  end;
  TCounter = record
    Count: LongInt;
    class operator Initialize(var ACounter: TCounter);
  end;
  TFailure = class
    Value: LongInt;
    constructor Create(AValue: LongInt);
  end;
  TStack = class
    Scopes: TDyn;
    Count: LongInt;
    procedure Drop(AScope: LongInt);
  end;

var
  G, R, S: LongInt;
  Pair: record
    Count, Sum: LongInt;
  end;
  Target: PLongInt;

procedure Check(AActual, AExpected: LongInt; ACode: Integer);
begin
  if AActual <> AExpected then
    begin
      WriteLn('optvalue FAIL: ', ACode, ', got ', AActual, ', expected ', AExpected);
      Halt(ACode);
    end;
end;

procedure Change; noinline;
begin
  Inc(Target^, 100);
end;

procedure Show(AValue: LongInt; ACode: Integer); inline;
begin
  Change;
  Check(AValue, 1, ACode);
  Target^ := 1;
end;

{$J-}
const
  FixedZero: LongWord = 0;
{$J+}

type
  TSmallSet = set of 0..15;
  TWithSet = record
    Tag: Word;
    Items: TSmallSet;
  end;
  TInt64Pair = array[0..1] of Int64;
  PInt64Pair = ^TInt64Pair;

var
  Calls: LongInt;
  Quads: array[0..3] of Int64;

procedure KeepLower(AItem: PLongWord; AValue: LongWord); noinline;
begin
  if AItem^ > AValue then
    AItem^ := AValue;
end;

function CountedPasses(ACount, ASkipAt: LongInt): LongInt; noinline;
begin
  Result := 0;
  while ACount > 0 do
    begin
      Inc(Result);
      if Result > 9 then
        Break;
      if ACount = ASkipAt then
        Dec(ACount);
      Dec(ACount);
    end;
end;

procedure CopyQuads(ASource: PInt64Pair); noinline;
begin
  Quads[1] := ASource^[0];
  Quads[2] := ASource^[1];
end;

function HasItem(ARecord: TWithSet; AItem: Byte): Boolean; noinline;
begin
  Result := AItem in ARecord.Items;
end;

function NextArray: TDyn; noinline;
begin
  Inc(Calls);
  Result := nil;
  SetLength(Result, 3);
end;

function WordOf(AValue: LongInt): Word; noinline;
begin
  Result := Word(AValue);
end;

function LowByteIs2(AValue: LongInt; AOther: PLongInt): LongInt; noinline;
var
  Raw: LongInt;
begin
  if not Assigned(AOther) then
    AOther := @G;
  if AValue >= $110000 then
    Exit(0);
  Raw := WordOf(AOther^ xor AOther^ xor AValue);
  if Byte(Raw) = 2 then
    Exit(AOther^ - AOther^ + 7);
  Result := Raw;
end;

function Eleventh(A, B, C, D, E, F, H, I, J, K, L: Int64): Int64; noinline;
begin
  Result := A + J + K + L - 297;
end;

function LastDigits(A, B, C, D, E, F, H, I, J, K, L: Int64): LongInt; noinline;
begin
  Result := J * 100 + K * 10 + L;
end;

function CallInCondition(AValue: Int64; AOther: LongInt): LongInt; noinline;
begin
  Result := 0;
  if (LastDigits(0, 0, 0, 0, 0, 0, 0, 0, Eleventh(AValue, 0, 0, 0, 0, 0, 0, 0, 99, 99, 99),
    Eleventh(AValue + 1, 0, 0, 0, 0, 0, 0, 0, 99, 99, 99),
    Eleventh(AValue + 2, 0, 0, 0, 0, 0, 0, 0, 99, 99, 99)) = 123) and (AOther = 0) then
    Result := 7;
end;

function TwicePlus(AValue: Currency; AOther: LongInt): Currency; noinline;
begin
  Result := AValue * 2 + AOther;
end;

function FixedPrice: Currency; inline;
begin
  Result := 12.3456;
end;

{$push}{$Q+}
function CheckedProduct(ACount: Int64): Currency; noinline;
begin
  Result := FixedPrice * ACount + 16 * FixedPrice;
end;
{$pop}

procedure InlinedCurrency;
var
  Count: Int64;
begin
  Check(Ord(FixedPrice * 16 = 197.5296), 1, 36);
  Check(Ord(3 * FixedPrice = 37.0368), 1, 36);
  Check(Trunc(FixedPrice * FixedPrice), 152, 36);
  Count := 7;
  Check(Ord(FixedPrice * Count = 86.4192), 1, 36);
  Check(Ord(CheckedProduct(7) = 283.9488), 1, 37);
end;

procedure UpstreamFixes;
var
  WithSet: TWithSet;
begin
  KeepLower(@FixedZero, 5);
  Check(FixedZero, 0, 23);
  Check(CountedPasses(3, 1), 3, 24);
  Quads[0] := 1;
  Quads[1] := 2;
  Quads[2] := 3;
  CopyQuads(@Quads[0]);
  Check(Quads[2], 1, 25);
  WithSet.Tag := 0;
  WithSet.Items := [9];
  Check(Ord(HasItem(WithSet, 9)), 1, 26);
  Check(Ord(HasItem(WithSet, 8)), 0, 26);
  Calls := 0;
  Check(Length(Copy(NextArray, 0, 2)), 2, 27);
  Check(Calls, 1, 27);
  Check(LowByteIs2(258, nil), 7, 28);
  Check(LowByteIs2(515, nil), 515, 28);
  Check(CallInCondition(1, 0), 7, 29);
  Check(Ord(TwicePlus(1.5, 2) = 5), 1, 30);
end;

procedure PointerElement(AItems: PLongInt); noinline;
begin
  Show(AItems[2], 1);
end;

procedure DynElement(const AItems: TDyn); noinline;
begin
  Show(AItems[2], 2);
end;

procedure VarParameter(var AValue: LongInt); noinline;
begin
  Show(AValue, 3);
end;

procedure NestedChanges; noinline;
var
  L: LongInt;

  procedure ChangeLocal;
  begin
    Inc(L, 100);
  end;

  procedure ShowNested(AValue: LongInt); inline;
  begin
    ChangeLocal;
    Check(AValue, 1, 4);
  end;

begin
  L := 1;
  ShowNested(L);
end;

procedure Outer(AValue: LongInt); inline;
begin
  Target := @AValue;
  Show(AValue, 5);
end;

procedure ChangeParameter(AValue: LongInt); inline;
begin
  Inc(AValue, 100);
  Target^ := AValue;
end;

procedure OuterLocal(AValue: LongInt); inline;
var
  L: LongInt;
begin
  L := AValue;
  ChangeParameter(L);
  Check(L, 1, 6);
end;

procedure InlinedTwice(AValue: LongInt); noinline;
begin
  Outer(AValue);
  Target := @G;
  OuterLocal(AValue);
end;

procedure SumAfterLoop(N, W: LongInt); noinline;
var
  L, I: LongInt;
begin
  L := 0;
  for I := 4 downto N do
    L := I * 100 + W;
  R := (G + 5) + (L and G);
end;

procedure SumInLoop(N, P, Q: LongInt); noinline;
var
  I, J: LongInt;
  Items: array[0..7] of LongInt;
begin
  FillChar(Items, SizeOf(Items), 0);
  for I := 0 to N do
    begin
      for J := 2 to N do
        S := (P - -3) + (P + Q);
      for J := 1 downto 0 do
        P := (-3 + J) or (J - I);
      Items[I and 7] := (S + 5) + (P and S);
    end;
  R := Items[0] + Items[1] * 3 + Items[2] * 5 + Items[3] * 7;
end;

function NotConstant(I: LongInt): LongInt; noinline;
var
  L: LongInt;
begin
  L := 5;
  Result := (not L) - (I or G);
end;

function MinusOneMinusConstant(I: LongInt): LongInt; noinline;
var
  L: LongInt;
begin
  L := 5;
  Result := (-1 - L) - (I or G);
end;

function WrittenBack(P: PLongInt): LongInt; noinline;
var
  L: LongInt;
begin
  L := P^;
  P^ := L;
  Change;
  Result := L;
end;

procedure LinkToItself(ANode: PNode; N: LongInt); noinline;
var
  P: PNode;
  I: LongInt;
begin
  P := ANode;
  for I := 1 to N do
    begin
      P := P^.Next;
      P^.Next := P;
    end;
end;

procedure FillPair(Last, Step: LongInt); noinline;
var
  I: LongInt;
begin
  for I := 1 to Last do
    begin
      Pair.Sum := I * Step;
      Inc(Pair.Sum, Step);
    end;
end;

function NextLarge(const ALarge: TLarge): TLarge; noinline;
begin
  Result.A := 1;
  Result.B := ALarge.A;
  Result.C := 0;
  Result.D := 0;
end;

procedure ResultOverArgument; noinline;
var
  L: TLarge;

  procedure Update(var ALarge: TLarge);
  begin
    L := NextLarge(ALarge);
  end;

begin
  L.A := 10;
  Update(L);
  Check(L.B, 10, 14);
end;

class operator TCounter.Initialize(var ACounter: TCounter);
begin
  ACounter.Count := 0;
end;

function CountOne: LongInt; inline;
var
  Counter: TCounter;
begin
  Inc(Counter.Count);
  Result := Counter.Count;
end;

procedure InitializedAtEveryCall; noinline;
var
  I: LongInt;
begin
  for I := 1 to 2 do
    Check(CountOne, 1, 15);
end;

procedure TStack.Drop(AScope: LongInt);
begin
  while (Count > 0) and (Scopes[Count - 1] = AScope) do
    Count := Count - 1;
end;

procedure CountDown; noinline;
var
  Stack: TStack;
  I: LongInt;
begin
  Stack := TStack.Create;
  Stack.Drop(1);
  Check(Stack.Count, 0, 16);
  SetLength(Stack.Scopes, 6);
  for I := 3 to 5 do
    Stack.Scopes[I] := 1;
  Stack.Count := 6;
  Stack.Drop(1);
  Check(Stack.Count, 3, 17);
  Stack.Drop(1);
  Check(Stack.Count, 3, 18);
  Stack.Free;
end;

constructor TFailure.Create(AValue: LongInt);
begin
  Value := AValue;
end;

function Weighted(A, B, C, D: LongInt): LongInt; noinline;
begin
  Weighted := A + 2 * B + 3 * C + 4 * D;
end;

procedure LoopThenRaise(X, Y, Z, N: LongInt; P: PLongInt); noinline;
var
  I, T, U, V, W: LongInt;
begin
  if N > 3 then
    begin
      T := 0;
      for I := 1 to N do
        begin
          T := T + Weighted(X, Y, Z, I);
          U := P[I] * 3;
          V := P[I + 1] * 5;
          W := P[I + 2] * 7;
          T := T xor Weighted(U, V, W, T);
          T := T + U * V - W * Weighted(V, W, U, T);
        end;
      raise TFailure.Create(T);
    end;
end;

function Triple(A, B: LongInt): LongInt; noinline;
begin
  Triple := A * 3 + B;
end;

{$push}{$optimization nodfa}
function LoopAfterRaise(N: LongInt; P: PLongInt): LongInt; noinline;
var
  I, S, U, A, B: LongInt;
begin
  S := 0;
  if N > 100 then
    begin
      for I := 1 to N do
        begin
          U := P[I];
          S := S + U;
        end;
      raise TFailure.Create(S);
    end;
  for I := 1 to N do
    begin
      U := P[I] * 3;
      A := Triple(U, I);
      B := Triple(A, U);
      S := S + A * B + U;
    end;
  LoopAfterRaise := S;
end;
{$pop}

procedure RaiseInLoopThenRaise(N: LongInt; P: PLongInt); noinline;
var
  I, S, X: LongInt;
begin
  if N > 5 then
    begin
      S := 0;
      for I := 1 to N do
        begin
          X := P[I] * 3 + S;
          if X > 1000 then
            raise TFailure.Create((I * 7 + S * 5) xor (X * 3 + I));
          S := S + X;
        end;
      raise TFailure.Create(S);
    end;
end;

procedure RaisedAfterLoop;
var
  Squares: array[0..20] of LongInt;
  I: LongInt;
begin
  for I := 0 to 20 do
    Squares[I] := I * I + 1;
  try
    LoopThenRaise(11, 13, 17, 10, @Squares);
  except
    on Failure: TFailure do
      Check(Failure.Value, -541502831, 19);
  end;
  Check(LoopAfterRaise(10, @Squares), 7228410, 20);
  try
    RaiseInLoopThenRaise(6, @Squares);
  except
    on Failure: TFailure do
      Check(Failure.Value, 1143, 21);
  end;
  try
    RaiseInLoopThenRaise(20, @Squares);
  except
    on Failure: TFailure do
      Check(Failure.Value, 5764 xor 3886, 22);
  end;
end;

var
  Shown: Int64;
  Mask: LongWord = 7;

procedure Show(AValue: Int64); noinline;
begin
  Shown := Shown * 100 + AValue;
end;

function KeepCopy(A: LongInt; P: Int64; W: Word): Int64; noinline;
var
  L: Int64;
begin
  L := P;
  if A <> A then
  begin
  end
  else
  begin
    P := P;
    W := W;
  end;
  if A < 0 then
  begin
    Show(P);
    W := W and Word(A);
  end;
  P := P + P;
  W := W;
  Show(P);
  Result := L;
end;

function SmallNumber(A: LongInt; out AValue: LongWord): Boolean; noinline;
begin
  AValue := LongWord(A * 3 + 1);
  Result := (A and 1) = 0;
end;

function ManyValues(P0, P1: LongWord; P2: QWord; P3: LongInt; P4: Int64; P5, P6: LongInt; P7: PtrUInt; P8, P9: Int64;
  P10, P11: LongWord): Int64; noinline;
var
  L3, L9: LongWord;
  L7, L8: Int64;
  L12: LongInt;
begin
  L7 := Int64(P7);
  L8 := Int64(P5);
  L9 := LongWord(P7);
  L12 := P6;
  if SmallNumber(LongInt(P1), L3) then
    P4 := L3;
  if P3 <> 5 then
  begin
    P0 := P0 xor Mask;
    P0 := L3;
    Show(L8);
  end;
  if P9 <= L8 then
    L9 := P11;
  Show(L7);
  Show(L12);
  Result := P6;
end;

type
  TCounted = record
    Amount: Int64;
    Mask: LongWord;
  end;
  PCounted = ^TCounted;

procedure Touch(var X: LongWord); noinline;
begin
  X := X xor 5;
end;

procedure OwnFirstValue(A, B: LongInt; P: PCounted; D1, D2, D3: LongInt; L: LongWord; Q: Int64); noinline;
var
  Q0, Q1, Q2, Q3: Int64;
  L0, L1, L2, M: LongWord;
  S0, S1: LongInt;
begin
  M := L xor LongWord(A);
  Touch(M);
  Q0 := -1;
  Q1 := L;
  Q2 := -1;
  Q3 := L;
  L0 := P^.Mask;
  L1 := L;
  L2 := P^.Mask;
  S0 := A;
  S1 := B;
  if (L0 and 1) = 0 then
  begin
    Q3 := Q3 + Q3;
    Q1 := Q;
  end;
  Q2 := P^.Amount;
  if A = B then
    if (L0 and 1) = 0 then
    begin
      Q0 := L;
      if L1 > L2 then
        Q3 := S1;
    end;
  Show(Q1);
  Show(Q3);
  Show(Q2);
  Show(S0);
  Show(Q1);
  Show(Q0);
end;

procedure SmallParameters(P0, P1, P2, P3, P4, P5, P6, P7: Int64; A, B: LongInt); noinline;
var
  L0, L1, L2, L3, L4, L5: Int64;
begin
  L0 := P0 + 1;
  L1 := P1 + 1;
  L2 := P2 + 1;
  L3 := P3 + 1;
  L4 := P4 + 1;
  L5 := P5 + 1;
  A := A - 9;
  Show(0);
  Show(P0 + P1 + P2 + P3 + P4 + P5 + P6 + P7);
  Show(P0 * P1 - P2 * P3 + P4 * P5 - P6 * P7);
  Show(L0 + L1 + L2 + L3 + L4 + L5);
  Show(L0 * L1 - L2 * L3 + L4 * L5);
  Check(A, -7, 34);
  Check(B, 7, 35);
end;

procedure SharedPlaces;
var
  Counted: TCounted;
begin
  Shown := 0;
  Show(KeepCopy(1, 5, 3));
  Check(Shown, 1005, 31);
  Shown := 0;
  ManyValues(1, 2, 3, 4, 5, 21, 22, 23, 24, 11, 26, 27);
  Check(Shown, 212322, 32);
  Shown := 0;
  Counted.Amount := 1;
  Counted.Mask := 3;
  OwnFirstValue(2, 1, @Counted, 0, 0, 0, 4, 7);
  Check(Shown div 100000000, 404, 33);
  Shown := 0;
  SmallParameters(1, 2, 3, 4, 5, 6, 7, 8, 2, 7);
end;

var
  Items: array[0..3] of LongInt;
  Dyn: TDyn;
  A, B, C: TNode;

begin
  Target := @Items[2];
  Target^ := 1;
  PointerElement(@Items[0]);
  VarParameter(Items[2]);
  SetLength(Dyn, 4);
  Target := @Dyn[2];
  Target^ := 1;
  DynElement(Dyn);
  NestedChanges;
  InlinedTwice(1);
  G := 3;
  SumAfterLoop(1, 1);
  Check(R, 9, 7);
  SumInLoop(3, 3, 4);
  Check(R, 232, 8);
  Check(NotConstant(3), -9, 9);
  Check(MinusOneMinusConstant(3), -9, 10);
  Target := @Items[2];
  Items[2] := 7;
  Check(WrittenBack(@Items[2]), 7, 11);
  A.Next := @B;
  B.Next := @C;
  C.Next := nil;
  LinkToItself(@A, 1);
  Check(Ord(B.Next = @B), 1, 12);
  FillPair(5, 7);
  Check(Pair.Sum, 42, 13);
  ResultOverArgument;
  InitializedAtEveryCall;
  CountDown;
  RaisedAfterLoop;
  UpstreamFixes;
  InlinedCurrency;
  SharedPlaces;
  WriteLn('optvalue ok');
end.
