{ thumbmul.pas: a part of the smoke row arm-linux:thumb1 (SMOKE_THUMB1 in toolchain.conf). A multiplication with $Q+
  reports an overflow in Thumb code for processors before Thumb-2, whose instruction only gives the lower 32 bits
  (patch 0372, issue #259). In all Thumb code, Thumb-2 included, the addition of a large constant to a LongWord reports
  an overflow when there is one, and only then (patch 0388). Prints "thumbmul ok", or what went wrong and exits
  with 1. }
{$mode objfpc}
{$Q+}
{$R-}
program thumbmul;

uses
  SysUtils;

var
  Bad: LongInt = 0;

function Signed(A, B: LongInt): LongInt; noinline;
begin
  Result := A * B;
end;

function Unsigned(A, B: LongWord): LongWord; noinline;
var
  R: LongWord;
begin
  R := A * B;
  Result := R;
end;

function Times10(A: LongInt): LongInt; noinline;
var
  R: LongInt;
begin
  R := A;
  R := R * 10;
  Result := R;
end;

procedure CheckSigned(A, B: LongInt; Fits: Boolean);
var
  Reported: Boolean;
  Value: LongInt;
begin
  Reported := False;
  Value := 0;
  try
    Value := Signed(A, B);
  except
    on EIntOverflow do
      Reported := True;
  end;
  if (Reported = Fits) or (Fits and (Value <> Int64(A) * B)) then
  begin
    WriteLn(A, ' * ', B, ' gives ', Value, ', overflow reported: ', Reported);
    Inc(Bad);
  end;
end;

procedure CheckUnsigned(A, B: LongWord; Fits: Boolean);
var
  Reported: Boolean;
  Value: LongWord;
begin
  Reported := False;
  Value := 0;
  try
    Value := Unsigned(A, B);
  except
    on EIntOverflow do
      Reported := True;
  end;
  if (Reported = Fits) or (Fits and (Value <> Int64(A) * B)) then
  begin
    WriteLn(A, ' * ', B, ' gives ', Value, ' (LongWord), overflow reported: ', Reported);
    Inc(Bad);
  end;
end;

function AddMax(A: LongWord): LongWord; noinline;
var
  R: LongWord;
begin
  R := A;
  R := R + $FFFFFFFF;
  Result := R;
end;

function AddLarge(A: LongWord): LongWord; noinline;
var
  R: LongWord;
begin
  R := A;
  R := R + $FFFFFF00;
  Result := R;
end;

function AddMinus5(A: LongInt): LongInt; noinline;
var
  R: LongInt;
begin
  R := A;
  R := R + (-5);
  Result := R;
end;

procedure CheckAdd(Kind: LongInt; A, Want: LongWord; Fits: Boolean);
var
  Reported: Boolean;
  Value: LongWord;
begin
  Reported := False;
  Value := 0;
  try
    case Kind of
      1: Value := AddMax(A);
      2: Value := AddLarge(A);
      3: Value := LongWord(AddMinus5(LongInt(A)));
    end;
  except
    on EIntOverflow do
      Reported := True;
  end;
  if (Reported = Fits) or (Fits and (Value <> Want)) then
  begin
    WriteLn('addition ', Kind, ' to ', A, ' gives ', Value, ', overflow reported: ', Reported);
    Inc(Bad);
  end;
end;

begin
  CheckAdd(1, 0, $FFFFFFFF, True);
  CheckAdd(1, 1, 0, False);
  CheckAdd(1, 9, 0, False);
  CheckAdd(2, 0, $FFFFFF00, True);
  CheckAdd(2, 255, $FFFFFFFF, True);
  CheckAdd(2, 256, 0, False);
  CheckAdd(3, 5, 0, True);
  CheckAdd(3, $80000005, $80000000, True);
  CheckAdd(3, $80000004, 0, False);
  CheckSigned(46340, 46340, True);
  CheckSigned(46341, 46341, False);
  CheckSigned(65536, 65536, False);
  CheckSigned(-32768, 65536, True);
  CheckSigned(-32769, 65536, False);
  CheckSigned(-5, -7, True);
  CheckSigned(196608, 65537, False);
  CheckUnsigned(65535, 65537, True);
  CheckUnsigned(65536, 65536, False);
  CheckUnsigned(3, 1431655766, False);
  CheckUnsigned(196608, 65537, False);
  if Times10(214748364) <> 2147483640 then
  begin
    WriteLn('214748364 * 10 gives ', Times10(214748364));
    Inc(Bad);
  end;
  if Bad <> 0 then
    Halt(1);
  WriteLn('thumbmul ok');
end.
