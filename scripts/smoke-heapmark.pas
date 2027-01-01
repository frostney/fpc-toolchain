{ smoke-heapmark.pas: the smoke row <target>:heapmark (SMOKE_HEAPMARK in toolchain.conf). heaptrc keeps the checksum of a
  block in use and the mark of a released one in the same field. A block whose checksum was equal to that mark,
  $AAAAAAAA, was reported as freed twice at its first free (3.2.4's patch 0067, issue #331). Here blocks get that
  checksum through their extra info, which is part of it. heaptrc must report nothing when such a block is freed or moved,
  and must still report a second free. Prints "heapmark ok", or what went wrong and exits with 1. }
{$mode objfpc}
program heapmark;

uses
  heaptrc;

const
  Mark = LongWord($AAAAAAAA);
  Polynomial = LongWord($EDB88320);
  BlockSize = 24;

type
  { as heaptrc's theap_mem_info }
  PHeader = ^THeader;
  THeader = record
    Previous, Next, ToDoList, ToDoNext: Pointer;
    Size: PtrUInt;
    Sig: LongWord;
    Calls: array[1..tracesize] of CodePointer;
    ExactInfoSize, ExtraInfoSize: Word;
    ExtraInfo: PByte;
  end;
  TChosen = array[0..3] of Byte;

var
  { the extra info of the next block }
  Chosen: TChosen;
  Trace: Text;
  { the first line that heaptrc wrote, and whether it reported a second free }
  FirstLine: ShortString;
  FreedAgain: Boolean;

procedure Fail(const Why: ShortString);
begin
  WriteLn('FAIL: ', Why);
  { no heap dump }
  useheaptrace := False;
  Halt(1);
end;

procedure FillInfo(P: Pointer);
begin
  Move(Chosen, P^, SizeOf(Chosen));
end;

{ gets each line that heaptrc writes }
procedure KeepLine(var T: TextRec);
var
  Line: ShortString;
begin
  SetString(Line, PChar(T.BufPtr), T.BufPos);
  T.BufPos := 0;
  if FirstLine = '' then
    FirstLine := Line;
  if Pos('freed again at', Line) = 1 then
    FreedAgain := True;
end;

procedure KeepTrace;
begin
  Assign(Trace, '');
  Rewrite(Trace);
  TextRec(Trace).InOutFunc := @KeepLine;
  TextRec(Trace).FlushFunc := @KeepLine;
  SetHeapTraceOutput(Trace);
end;

function CrcAfter(Crc: LongWord; P: PByte; Size: PtrUInt): LongWord;
var
  I: LongInt;
begin
  while Size > 0 do
  begin
    Crc := Crc xor P^;
    for I := 1 to 8 do
      if Odd(Crc) then
        Crc := (Crc shr 1) xor Polynomial
      else
        Crc := Crc shr 1;
    Inc(P);
    Dec(Size);
  end;
  Result := Crc;
end;

{ the other way: the checksum before the Size bytes at P, when Crc is the one after them }
function CrcBefore(Crc: LongWord; P: PByte; Size: PtrUInt): LongWord;
var
  I: LongInt;
begin
  while Size > 0 do
  begin
    Dec(Size);
    for I := 1 to 8 do
      if Crc >= $80000000 then
        Crc := LongWord((Crc xor Polynomial) shl 1) or 1
      else
        Crc := LongWord(Crc shl 1);
    Crc := Crc xor P[Size];
  end;
  Result := Crc;
end;

{ A block whose checksum is Mark. The blocks of this loop differ only in their extra info, so the one before says what
  the next one needs. }
function MarkedBlock: Pointer;
const
  None: TChosen = (0, 0, 0, 0);
var
  Header: PHeader;
  Tail: PByte;
  Crc: LongWord;
  Attempt, I: LongInt;
begin
  for Attempt := 1 to 10 do
  begin
    Result := GetMem(BlockSize);
    Header := PHeader(Result - SizeOf(THeader));
    Tail := PByte(Result) + BlockSize;
    Crc := CrcAfter($FFFFFFFF, @Header^.Size, SizeOf(Header^.Size));
    Crc := CrcAfter(Crc, @Header^.Calls, SizeOf(Header^.Calls));
    Crc := CrcAfter(Crc, Header^.ExtraInfo, Header^.ExactInfoSize - SizeOf(Chosen));
    if CrcAfter(CrcAfter(Crc, @Chosen, SizeOf(Chosen)), Tail, tail_size) = Mark then
      Exit;
    if CrcAfter(CrcAfter(Crc, @Chosen, SizeOf(Chosen)), Tail, tail_size) <> Header^.Sig then
      Fail('this check does not calculate the checksum as heaptrc does');
    Crc := Crc xor CrcBefore(CrcBefore(Mark, Tail, tail_size), @None, SizeOf(None));
    for I := 0 to 3 do
      Chosen[I] := Byte(Crc shr (8 * I));
    FreeMem(Result);
  end;
  Fail('no block has the checksum of the mark');
end;

procedure NothingReported(const What: ShortString);
begin
  if FirstLine <> '' then
    Fail(What + ': ' + FirstLine);
end;

procedure SecondFree(P: Pointer; const What: ShortString);
begin
  { a released block stays as it is }
  keepreleased := True;
  FreeMem(P);
  NothingReported('the first free of ' + What);
  FreeMem(P);
  if not FreedAgain then
    Fail('the second free of ' + What + ' is not reported');
  keepreleased := False;
  FirstLine := '';
  FreedAgain := False;
end;

var
  P: Pointer;
begin
  KeepTrace;
  HaltOnError := False;
  SetHeapExtraInfo(SizeOf(Chosen), @FillInfo, nil);

  P := MarkedBlock;
  FreeMem(P);
  NothingReported('a block is freed');

  P := MarkedBlock;
  ReAllocMem(P, 100000);
  NothingReported('a block is moved');
  FreeMem(P);
  NothingReported('a block is freed after its move');

  SecondFree(MarkedBlock, 'a block with the checksum of the mark');
  SecondFree(GetMem(BlockSize), 'another block');

  { the second frees were meant: no heap dump, and no exit code for them }
  useheaptrace := False;
  WriteLn('heapmark ok');
end.
