{ thumbframe.pas: a part of the smoke row arm-linux:thumb1 (SMOKE_THUMB1 in toolchain.conf). The stack frame of Thumb
  code for processors before Thumb-2 (issue #259): it is large enough when the routine has parameters on the stack
  (patch 0384), also with a "try" in a "try", and a parameter in a large one keeps its value (patch 0387). Prints "thumbframe ok", or the wrong
  numbers and exits with 1; the old code also returned to a wrong address. }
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
  FillChar(L, SizeOf(L), 0);
  L.Attr := 7;
  L.Low := $10101;
  L.High := $20202;
  Check('a large record', ReadLarge(1, L, L, 5), $20202 * $100000000 + $10101 + 23);
  if Bad <> 0 then
    Halt(1);
  WriteLn('thumbframe ok');
end.
