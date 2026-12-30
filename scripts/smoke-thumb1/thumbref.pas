{ thumbref.pas: a part of the smoke row arm-linux:thumb1 (SMOKE_THUMB1 in toolchain.conf). An address that has a
  register, a second register and an offset keeps the offset in Thumb code for processors before Thumb-2 (patch 0369,
  issue #259). Prints "thumbref ok", or the wrong numbers and exits with 1. }
{$mode objfpc}
program thumbref;

type
  TItem = record
    A, B, C, D: LongInt;
  end;
  PItem = ^TItem;
  TBlock = record
    Head: array[0..199] of Byte;
    Items: array[0..7] of TItem;
    Bytes: array[0..7] of Byte;
    Words: array[0..7] of Word;
  end;
  PBlock = ^TBlock;

var
  Bad: LongInt = 0;

procedure Check(const What: ShortString; Got, Want: LongInt);
begin
  if Got <> Want then
  begin
    WriteLn(What, ' gives ', Got, ', not ', Want);
    Inc(Bad);
  end;
end;

function FieldAt(P: PItem; I: LongInt): LongInt; noinline;
begin
  Result := P[I].C;
end;

procedure SetField(P: PItem; I, Value: LongInt); noinline;
begin
  P[I].D := Value;
end;

function InBlock(P: PBlock; I: LongInt): LongInt; noinline;
begin
  Result := P^.Items[I].B + P^.Bytes[I] + P^.Words[I];
end;

procedure SetBlock(P: PBlock; I: LongInt); noinline;
begin
  P^.Items[I].B := 1000 + I;
  P^.Bytes[I] := 100 + I;
  P^.Words[I] := 10000 + I;
end;

function Local(I: LongInt): LongInt; noinline;
var
  Items: array[0..7] of TItem;
  J: LongInt;
begin
  for J := 0 to 7 do
  begin
    Items[J].A := J;
    Items[J].B := 10 + J;
    Items[J].C := 20 + J;
    Items[J].D := 30 + J;
  end;
  Result := Items[I].A + 100 * Items[I].B + 10000 * Items[I].C + 1000000 * Items[I].D;
end;

var
  Items: array[0..7] of TItem;
  Block: TBlock;
  I: LongInt;
begin
  for I := 0 to 7 do
  begin
    Items[I].A := I;
    Items[I].B := 10 + I;
    Items[I].C := 20 + I;
    Items[I].D := 30 + I;
  end;
  FillChar(Block, SizeOf(Block), 0);
  Check('a field of an element', FieldAt(@Items[0], 3), 23);
  SetField(@Items[0], 5, 77);
  Check('the field that was written', Items[5].D, 77);
  Check('the element after it', Items[6].D, 36);
  SetBlock(@Block, 4);
  Check('an array in a record', InBlock(@Block, 4), 11112);
  Check('its element', Block.Items[4].B, 1004);
  Check('a local array', Local(6), 36261606);
  if Bad <> 0 then
    Halt(1);
  WriteLn('thumbref ok');
end.
