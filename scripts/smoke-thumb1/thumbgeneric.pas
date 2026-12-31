{ thumbgeneric.pas: a part of the smoke row arm-linux:thumb1 (SMOKE_THUMB1 in toolchain.conf). The program uses generics
  of units that are built for a processor without Thumb-2. Thumb code for such a processor has another frame pointer
  than other code, and the compiler chose it with the processor of the generic's unit. The routine that used the generic
  set up one register and used the other one. The generic had a frame pointer in which the compiler also put variables
  (patch 0394, issue #263).
  Prints "thumbgeneric ok", or what went wrong and exits with 1. }
{$mode delphi}
program thumbgeneric;

uses
  SysUtils, Types, thumbgenericunit;

var
  Bad: LongInt = 0;

procedure Check(const What: ShortString; Right: Boolean);
begin
  if not Right then
  begin
    WriteLn(What, ' is wrong');
    Inc(Bad);
  end;
end;

{ From gets a parameter on the stack, so the routine that calls it has a frame pointer }
procedure FromDouble(const Text: string);
var
  Bytes: TBytes;
  Copied: string;
  Before, After: LongInt;
begin
  Before := 12345678;
  Copied := Text + 'c';
  SetLength(Bytes, SizeOf(Double));
  After := 87654321;
  TBitConverter.From<Double>(Double(3.25), Bytes);
  Check('a Double as bytes', PDouble(@Bytes[0])^ = 3.25);
  Check('a string', Copied = 'abc');
  Check('a local variable', (Before = 12345678) and (After = 87654321));
end;

procedure IntoInteger(const Text: string);
var
  Bytes: TBytes;
  Copied: string;
begin
  Copied := Text + 'c';
  Bytes := TBytes.Create(1, 2, 3, 4);
  Check('bytes as a LongInt', TBitConverter.InTo<LongInt>(Bytes) = $04030201);
  Check('a second string', Copied = 'abc');
end;

{ the same calculation as in TFolder.Fold, without a generic and without a call in the loop }
function Expected(Count, Size, Seed: LongInt): LongInt;
var
  V: array[0..6] of LongInt;
  I: LongInt;
begin
  for I := 0 to 6 do
    V[I] := Seed + I;
  Result := 0;
  for I := 0 to Count - 1 do
  begin
    Result := Result + V[0] + 2 * V[1] + 3 * V[2] + 5 * V[3] + 7 * V[4] + 11 * V[5] + V[6] + Size;
    V[0] := V[0] + V[1];
    V[1] := V[1] xor V[2];
    V[2] := V[2] + I;
    V[3] := V[3] - V[4];
    V[4] := V[4] + V[5];
    V[5] := V[5] xor V[6];
    V[6] := V[6] + 1;
  end;
  for I := 0 to 6 do
    Result := Result + V[I];
end;

begin
  FromDouble('ab');
  IntoInteger('ab');
  Check('a generic with many variables', TFolder.Fold<LongInt>([1, 2, 3, 4, 5], 10) = Expected(5, 4, 10));
  Check('a generic with many variables, for Byte', TFolder.Fold<Byte>([1, 2, 3], 7) = Expected(3, 1, 7));
  if Bad > 0 then
    Halt(1);
  WriteLn('thumbgeneric ok');
end.
