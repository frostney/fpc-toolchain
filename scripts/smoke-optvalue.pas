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
  WriteLn('optvalue ok');
end.
