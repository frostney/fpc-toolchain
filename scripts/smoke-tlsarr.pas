{ smoke-tlsarr.pas: the smoke row <target>:tlsarr (SMOKE_TLSARR in toolchain.conf). On wasm32-wasip1threads a
  threadvar is a reference relative to its TLS address, and an element of a threadvar array reached through a
  variable index stopped the compiler with internal error 2022071406 at every optimisation level, until patch 0158
  of 3.3.1 (fpc-toolchain issue 54). Arrays of QWords, with a negative lower bound, of records and of bytes in two
  dimensions, read, written and reached through a pointer to an element. Prints "tlsarr ok". }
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
end;

begin
  Run(1);
  Run(7);
  WriteLn('tlsarr ok');
end.
