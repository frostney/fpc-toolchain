{ thumbframe.pas: a part of the smoke row arm-linux:thumb1 (SMOKE_THUMB1 in toolchain.conf). The stack frame of Thumb
  code for processors before Thumb-2 (issue #259): it is large enough when the routine has parameters on the stack
  (patch 0384), also with a "try" in a "try" or many small variables of an inlined routine, and a parameter in a large
  one keeps its value (patch 0387). Prints "thumbframe ok", or the wrong numbers and exits with 1; the old code also
  returned to a wrong address. }
{$mode objfpc}
{$Q-}
{$R-}
program thumbframe;

uses
  SysUtils;

type
  TFive = record
    C: array[1..5] of Byte;
  end;
  TSeven = record
    C: array[1..7] of Byte;
  end;
  TLarge = record
    Attr, Time, High, Low: LongWord;
    Name: array[0..259] of Byte;
  end;

var
  Bad: LongInt = 0;

procedure Check(const What: ShortString; Got, Want: Int64);
begin
  if Got <> Want then
  begin
    WriteLn(What, ' gives ', Got, ', not ', Want);
    Inc(Bad);
  end;
end;

function Five(A, B: TFive): LongInt; noinline;
begin
  Result := A.C[1] + 10 * A.C[5] + 100 * B.C[1] + 1000 * B.C[4] + 10000 * B.C[5];
end;

function Seven(A, B, C: TSeven): LongInt; noinline;
begin
  Result := A.C[1] + 10 * A.C[7] + 100 * B.C[1] + 1000 * B.C[6] + 10000 * B.C[7] + 100000 * C.C[7];
end;

function Many(A, B, C, D: Int64): Int64; noinline;
begin
  Result := A * B xor (B * C + (C * D xor (D * A + (A * C xor (B * D + (A * A xor (B * B + (C * C xor (D * D +
    ((A + 3) * B xor ((B + 5) * C + ((C + 7) * D xor (D + 9) * A)))))))))))) + D;
end;

function Nested(A, B, C, D, E: LongInt): LongInt; noinline;
begin
  Result := A;
  try
    try
      try
        try
          raise Exception.Create('x');
        except
          on X: Exception do
          begin
            Inc(Result, B);
            raise;
          end;
        end;
      except
        on X: Exception do
        begin
          Inc(Result, C);
          raise;
        end;
      end;
    except
      on X: Exception do
      begin
        Inc(Result, D);
        raise;
      end;
    end;
  except
    on X: Exception do
      Inc(Result, E);
  end;
end;

function NestedFinally(A, B, C, D, E: LongInt): LongInt; noinline;
begin
  Result := A;
  try
    try
      try
        try
          if E = 0 then
            Exit;
        finally
          Inc(Result, B);
        end;
      finally
        Inc(Result, C);
      end;
    finally
      Inc(Result, D);
    end;
  finally
    Inc(Result, 5);
  end;
end;

procedure Mix(N: Byte; var R: LongInt); inline;
var
  B1, B2, B3, B4, B5, B6, B7, B8, B9, B10, B11, B12, B13, B14, B15, B16, B17, B18, B19, B20, B21,
  B22, B23, B24, B25, B26, B27, B28, B29, B30, B31, B32, B33, B34, B35, B36, B37, B38, B39, B40: Byte;
begin
  B1 := N; B2 := N; B3 := N; B4 := N; B5 := N; B6 := N; B7 := N; B8 := N; B9 := N; B10 := N;
  B11 := N; B12 := N; B13 := N; B14 := N; B15 := N; B16 := N; B17 := N; B18 := N; B19 := N;
  B20 := N; B21 := N; B22 := N; B23 := N; B24 := N; B25 := N; B26 := N; B27 := N; B28 := N;
  B29 := N; B30 := N; B31 := N; B32 := N; B33 := N; B34 := N; B35 := N; B36 := N; B37 := N;
  B38 := N; B39 := N; B40 := N;
  Inc(R, B1); Inc(R, B2); Inc(R, B3); Inc(R, B4); Inc(R, B5); Inc(R, B6); Inc(R, B7); Inc(R, B8);
  Inc(R, B9); Inc(R, B10); Inc(R, B11); Inc(R, B12); Inc(R, B13); Inc(R, B14); Inc(R, B15);
  Inc(R, B16); Inc(R, B17); Inc(R, B18); Inc(R, B19); Inc(R, B20); Inc(R, B21); Inc(R, B22);
  Inc(R, B23); Inc(R, B24); Inc(R, B25); Inc(R, B26); Inc(R, B27); Inc(R, B28); Inc(R, B29);
  Inc(R, B30); Inc(R, B31); Inc(R, B32); Inc(R, B33); Inc(R, B34); Inc(R, B35); Inc(R, B36);
  Inc(R, B37); Inc(R, B38); Inc(R, B39); Inc(R, B40);
end;

function InlinedBytes(A, B, C, D, E: LongInt): LongInt; noinline;
begin
  Result := E;
  Mix(A, Result);
  Result := Result + D * 1000;
end;

function ReadLarge(X: LongWord; const S: TLarge; Copy: TLarge; Count: LongInt): Int64; noinline;
var
  Room: array[0..299] of Byte;
  I: LongInt;
begin
  for I := 0 to 299 do
    Room[I] := I and 15;
  Result := Copy.Low + (QWord($FFFFFFFF) + 1) * Copy.High + S.Attr + X;
  for I := 1 to Count do
    Inc(Result, Room[I]);
end;

var
  A5, B5: TFive;
  A7, B7: TSeven;
  L: TLarge;
  I: LongInt;
begin
  for I := 1 to 5 do
  begin
    A5.C[I] := I;
    B5.C[I] := I + 1;
  end;
  for I := 1 to 7 do
  begin
    A7.C[I] := I;
    B7.C[I] := I + 1;
  end;
  Check('records of 5 bytes', Five(A5, B5), 65251);
  Check('records of 7 bytes', Seven(A7, B7, A7), 787271);
  Check('exceptions in each other', Nested(1, 20, 300, 4000, 50000), 54321);
  Check('finally blocks in each other', NestedFinally(1, 20, 300, 4000, 0), 4326);
  Check('a long expression', Many(1000001, 1000002, 1000003, 1000004), 65830173);
  Check('the bytes of an inlined routine', InlinedBytes(1, 2, 3, 4, 5), 4045);
  FillChar(L, SizeOf(L), 0);
  L.Attr := 7;
  L.Low := $10101;
  L.High := $20202;
  Check('a large record', ReadLarge(1, L, L, 5), $20202 * $100000000 + $10101 + 23);
  if Bad <> 0 then
    Halt(1);
  WriteLn('thumbframe ok');
end.
