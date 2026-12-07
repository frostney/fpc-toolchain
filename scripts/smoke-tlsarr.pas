{ smoke-tlsarr.pas: the smoke row <target>:tlsarr (SMOKE_TLSARR in toolchain.conf). On wasm32-wasip1threads a
  threadvar is a reference relative to its TLS address, and an element of a threadvar array reached through a
  variable index stopped the compiler with internal error 2022071406 at every optimisation level, until patch 0158
  of 3.3.1 (fpc-toolchain issue 54). Arrays of QWords, with a negative lower bound, of records (a field before and after
  the index) and of bytes in two dimensions, and an array at the start of a threadvar record: written through a
  variable index and read back through constant ones, which address the threadvar without a register, with the
  addresses checked too. Prints "tlsarr ok". }
{$mode objfpc}
program tlsarr;

type
  TRec = record
    A: Byte;
    B: LongInt;
    C: array[0..3] of Word;
  end;

threadvar
  W: array[0..12] of QWord;
  N: array[-3..3] of LongInt;
  R: array[1..4] of TRec;
  M: array[0..2, 0..2] of Byte;
  { a field after the index: a positive offset that stays the memarg offset }
  X: array[0..3] of TRec;
  { an array at offset 0 of a threadvar record }
  Q: record
    A: array[0..3] of LongInt;
    Z: LongInt;
  end;

procedure Check(Got, Want: Int64; Code: LongInt);
begin
  if Got <> Want then
    begin
      WriteLn('tlsarr FAIL: got ', Got, ', expected ', Want, ' (case ', Code, ')');
      Halt(Code);
    end;
end;

function Find(O: QWord): LongInt;
var
  I: LongInt;
begin
  for I := 0 to 12 do
    if W[I] = O then
      Exit(I);
  Result := -1;
end;

procedure Run(Seed: LongInt);
var
  I, J: LongInt;
  P: PLongInt;
  S: Int64;
begin
  for I := 0 to 12 do
    W[I] := Seed * 100 + I;
  for I := -3 to 3 do
    N[I] := Seed * 10 + I;
  for I := 1 to 4 do
    begin
      R[I].A := I;
      R[I].B := Seed + I;
      for J := 0 to 3 do
        R[I].C[J] := I * 10 + J;
    end;
  for I := 0 to 2 do
    for J := 0 to 2 do
      M[I, J] := I * 3 + J + Seed;
  for I := 0 to 3 do
    begin
      X[I].A := I + Seed;
      X[I].B := Seed * 7 + I;
      for J := 0 to 3 do
        X[I].C[J] := I * 4 + J + Seed;
    end;
  for I := 0 to 3 do
    Q.A[I] := Seed + I * 3;
  Q.Z := Seed;
  { read-modify-write through a variable index }
  for I := -3 to 3 do
    Inc(N[I], 1000);
  for I := 1 to 4 do
    Inc(R[I].C[I - 1], 7);
  I := 2;
  P := @N[I];
  Inc(P^);
  S := 0;
  for I := 0 to 12 do
    S := S + W[I];
  Check(S, Seed * 1300 + 78, 1);
  Check(Find(Seed * 100 + 9), 9, 2);
  for I := -3 to 3 do
    Check(N[I], Seed * 10 + I + 1000 + Ord(I = 2), 3);
  for I := 1 to 4 do
    begin
      Check(R[I].A, I, 4);
      Check(R[I].B, Seed + I, 5);
      Check(R[I].C[I - 1], I * 10 + I - 1 + 7, 6);
      if R[I].B <> Seed + I then
        Halt(7);
    end;
  S := 0;
  for I := 0 to 2 do
    for J := 0 to 2 do
      S := S + M[I, J];
  Check(S, 36 + 9 * Seed, 8);
  { the writes above went through a variable index; read them back through
    constant ones, which address the threadvar without a register }
  Check(W[0], Seed * 100, 9);
  Check(W[12], Seed * 100 + 12, 10);
  Check(N[-3], Seed * 10 - 3 + 1000, 11);
  Check(N[2], Seed * 10 + 2 + 1000 + 1, 12);
  Check(N[3], Seed * 10 + 3 + 1000, 13);
  Check(R[1].B, Seed + 1, 14);
  Check(R[4].B, Seed + 4, 15);
  Check(R[1].C[0], 10 + 7, 16);
  Check(R[2].C[0], 20, 17);
  Check(R[4].C[3], 43 + 7, 18);
  Check(X[0].B, Seed * 7, 19);
  Check(X[3].B, Seed * 7 + 3, 20);
  Check(X[2].A, 2 + Seed, 21);
  Check(X[3].C[2], 14 + Seed, 22);
  Check(Q.A[0], Seed, 23);
  Check(Q.A[3], Seed + 9, 24);
  Check(Q.Z, Seed, 25);
  S := 0;
  for I := 0 to 3 do
    S := S + X[I].B + X[I].C[I];
  Check(S, Seed * 28 + 6 + 30 + 4 * Seed, 26);
  S := 0;
  for I := 0 to 3 do
    S := S + Q.A[I];
  Check(S, 4 * Seed + 18, 27);
  { the addresses themselves }
  for I := 1 to 4 do
    Check(PtrUInt(@R[I]) - PtrUInt(@R[1]), (I - 1) * SizeOf(TRec), 28);
  for I := 0 to 3 do
    Check(PtrUInt(@X[I].B) - PtrUInt(@X[0]), I * SizeOf(TRec) + (PtrUInt(@X[0].B) - PtrUInt(@X[0])), 29);
end;

begin
  Run(1);
  Run(7);
  WriteLn('tlsarr ok');
end.
