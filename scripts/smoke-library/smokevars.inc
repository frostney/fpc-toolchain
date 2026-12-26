{ The routines that smokethreadvars.pas (as thread variables) and smokeplainvars.pas (as variables, for the expected
  result) are made of. VarKind is threadvar or var. }

type
  TPart = record
    Small: ShortInt;
    Large: Int64;
    Real: Double;
    Items: array[0..6] of Word;
  end;
  TKind = (KindA, KindB, KindC, KindD, KindE);
  TKinds = set of TKind;

VarKind
  A, B, C, D: LongInt;
  E, F: Int64;
  G: Byte;
  H: Double;
  J: Single;
  Kinds: TKinds;
  Part: TPart;
  Parts: array[0..9] of TPart;
  Text: string;
  Texts: array[0..3] of string;
  List: array of LongInt;
  Numbers: array[0..4999] of LongInt;
  Last: QWord;

procedure Add(var Sum: LongInt; Value: Int64); noinline;
begin
  Sum := LongInt((Int64(Sum) * 31 + Value) and $3FFFFFFF);
end;

function Overlay(N: LongInt): LongInt;
var
  Low: Word absolute Last;
begin
  Last := QWord(N) * $100000001;
  Inc(Low, 3);
  Result := LongInt(Last shr 32) + Low;
end;

{ one use, on a path of its own }
function Once(N: LongInt): LongInt;
begin
  if N > 3 then
    Exit(A + N);
  Result := N;
end;

{ uses only in two branches, one of them raises }
procedure Refuse(N: LongInt);
begin
  if N = 7 then
    raise Exception.Create(Text + IntToStr(A) + IntToStr(B));
  if N > 7 then
    Inc(C, D)
  else
    case N of
      0: Inc(D);
      1, 2: begin Inc(D, A); Dec(A, 2); end;
      3: raise EAbort.Create(Texts[1]);
    else
      Inc(E, N);
    end;
end;

{ loops, inside each other and beside each other }
function Loops(N: LongInt): LongInt;
var
  I, K: LongInt;
begin
  Result := 0;
  for I := 0 to N do
  begin
    Numbers[I * 7] := Numbers[I * 7 + 1] + I + A;
    for K := High(Parts) downto 0 do
      with Parts[K] do
      begin
        Items[K mod 7] := Items[K mod 7] + I;
        Large := Large + Items[I mod 7] * Int64(I);
        Real := Real + Small * 0.5;
        Add(Result, Large);
      end;
  end;
  A := A and 63;
  B := B and 255;
  while A < 100 do
    Inc(A, 7);
  repeat
    Dec(B);
  until B < A;
end;

{ more values at once than there are registers }
function Pressure(N1, N2, N3, N4, N5, N6: LongInt): LongInt;
var
  I, V1, V2, V3, V4, V5, V6, V7: LongInt;
begin
  V1 := N1 + A; V2 := N2 * B; V3 := N3 xor C; V4 := N4 - D; V5 := N5 + G; V6 := N6 * 3; V7 := N1 xor N6;
  for I := 1 to 20 do
  begin
    A := A + V1 - V7; B := B xor V2; C := C + V3 * I; D := D - V4;
    V1 := V1 + V5; V2 := V2 + V6; V3 := V3 xor V1; V4 := V4 + V2; V5 := V5 + I; V6 := V6 - V3; V7 := V7 + Numbers[I];
    Numbers[I] := V1 + V2 + V3 + V4 + V5 + V6 + V7 + N1 + N2 + N3 + N4 + N5 + N6;
  end;
  Result := V1 xor V2 xor V3 xor V4 xor V5 xor V6 xor V7;
end;

{ exceptions that leave some of the blocks early, and Exit through a finally block }
function Blocks(N: LongInt): LongInt;
var
  I: LongInt;
begin
  Result := N;
  for I := 0 to N do
    try
      try
        Text := Text + Chr(Ord('a') + I);
        Refuse(I);
        Texts[I and 3] := Text;
        if (I > 8) and (B < 0) then
          Exit;
      finally
        Inc(B, Length(Text));
        Text := Copy(Text, Length(Text) - 5, 6);
      end;
      Inc(E, B);
    except
      on X: EAbort do
        Add(Result, Length(X.Message) + A);
      on X: Exception do
      begin
        Add(Result, Length(X.Message) + E);
        Inc(F, Result);
      end;
    end;
end;

function Middle(I: LongInt): LongInt; noinline;
begin
  Result := I * 5 + 1;
end;

{ loops in branches that end in raise: a call comes after the last use of a thread variable }
procedure Report(N: LongInt);
var
  I, K: LongInt;
begin
  A := N;
  C := N;
  if N > 3 then
  begin
    for I := 0 to N do
    begin
      Inc(C, I);
      if Middle(I) > 30 then
      begin
        for K := 0 to 3 do
        begin
          Inc(D, K);
          Middle(Middle(K));
        end;
        raise EAbort.Create('inner');
      end;
      Middle(Middle(I));
    end;
    raise Exception.Create('outer');
  end;
  Inc(B, C);
end;

function Reported(N: LongInt): LongInt;
begin
  Result := N;
  try
    Report(N);
  except
    on X: Exception do
      Add(Result, C + D + Length(X.ClassName));
  end;
end;

{ a nested routine, and a jump back }
function Jumps(N: LongInt): LongInt;
label
  Again;

  procedure Inner(M: LongInt);
  begin
    Inc(A, M);
    Inc(N, A and 1);
    if M > 0 then
      Inner(M - 1);
    Dec(B);
  end;

begin
  Result := 0;
Again:
  Inc(Result, B and 15);
  Inner(2);
  Dec(N, 2);
  if N > 0 then
    goto Again;
  Add(Result, A);
end;

{ floating point and sets }
function Reals(N: LongInt): LongInt;
var
  I: LongInt;
begin
  H := N; J := 0.5;
  Kinds := [KindB];
  for I := 1 to N do
  begin
    H := H * 1.25 + J;
    J := J + H * 0.125;
    if I and 1 = 0 then
      Include(Kinds, TKind(I mod 5))
    else
      Exclude(Kinds, KindC);
    if TKind(I mod 5) in Kinds then
      Inc(G);
  end;
  Result := Trunc(H) + Trunc(J) + LongInt(Kinds);
end;

function Lists(N: LongInt): LongInt;
var
  I: LongInt;
begin
  SetLength(List, N);
  for I := 0 to High(List) do
    List[I] := I * 3 + LongInt(E and 7);
  Result := Length(List);
  for I in List do
    Add(Result, I);
  Part := Parts[N mod 10];
  Inc(Part.Large);
  Parts[(N + 1) mod 10] := Part;
end;

procedure Reset;
var
  I: LongInt;
begin
  A := 1; B := 2; C := 3; D := 4; E := 5; F := 6; G := 7; H := 8; J := 9; Kinds := []; Last := 0;
  FillChar(Parts, SizeOf(Parts), 1);
  for I := 0 to High(Parts) do
    Parts[I].Real := I;
  FillChar(Numbers, SizeOf(Numbers), 0);
  Part := Parts[0];
  Text := 'text';
  for I := 0 to High(Texts) do
    Texts[I] := Text;
  List := nil;
end;

function Run(N: LongInt): LongInt;
var
  I: LongInt;
begin
  Reset;
  Result := N;
  for I := 0 to N mod 5 + 8 do
  begin
    Add(Result, Once(I));
    Add(Result, Overlay(I));
    Add(Result, Loops(I));
    Add(Result, Pressure(I, N, I + 1, N + 1, I + 2, N + 2));
    Add(Result, Blocks(I + 3));
    Add(Result, Jumps(I));
    Add(Result, Reported(I));
    Add(Result, Reals(I));
    Add(Result, Lists(I));
    Add(Result, Int64(A) + B + C + D + E + F + G + Part.Large + PtrInt(@Numbers[100]) - PtrInt(@Numbers[99]));
  end;
  Text := '';
  for I := 0 to High(Texts) do
    Texts[I] := '';
  List := nil;
end;
