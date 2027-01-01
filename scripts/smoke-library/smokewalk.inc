{ smokewalk.inc: the walks over the callers' frames that smoke-stackwalk.pas and smokelibunit.pas check: a raise,
  CaptureBacktrace and dump_stack. WalkCount gives the callers that one of them found, with Depth calls on top. }

type
  TWalk = (wRaise, wCapture, wDump);
  EWalk = class
  end;

threadvar
  WalkCalls, WalkLines: LongInt;

procedure CountLines(var F: TextRec);
var
  I: SizeInt;
begin
  for I := 0 to F.BufPos - 1 do
    if F.BufPtr^[I] = #10 then
      Inc(WalkLines);
  F.BufPos := 0;
end;

{ Leaves $2121 in the stack below the caller. Read as the type of a file, that is a character device. 3.2.4 has no
  noinline, and inlines only what asks for it }
procedure FillStack; {$if FPC_FULLVERSION >= 30300}noinline;{$endif}
var
  Left: array[0..4095] of Word;
begin
  FillWord(Left, Length(Left), $2121);
  if Left[WalkLines and 1023] <> $2121 then
    WalkLines := -1;
end;

{ Lists the callers from Frame on, further down in the stack by a number of pages, and gives the count of the lines }
function DumpBelow(var Output: Text; Frame: Pointer; Pages: LongInt): LongInt;
var
  Page: array[0..4095] of Byte;
begin
  Page[Pages] := 1;
  if Pages > 0 then
    Exit(DumpBelow(Output, Frame, Pages - 1) + Page[Pages] - 1);
  WalkLines := 0;
  FillStack;
  dump_stack(Output, Frame);
  Result := WalkLines;
end;

{ every routine keeps a frame }
{$push}{$optimization nostackframe}

function WalkDeep(Depth: LongInt; Walk: TWalk): LongInt;
var
  Frames: array[0..63] of CodePointer;
  Output: Text;
  Handle: THandle;
  Pages, Lines: LongInt;
begin
  Result := 0;
  if Depth > 0 then
  begin
    Result := WalkDeep(Depth - 1, Walk);
    { not a jump to itself }
    Inc(WalkCalls);
    Exit;
  end;
  case Walk of
    wRaise:
      raise EWalk.Create;
    wCapture:
      Result := CaptureBacktrace(0, 64, @Frames[0]);
    wDump:
    begin
      Assign(Output, {$ifdef unix}'/dev/null'{$else}'NUL'{$endif});
      Rewrite(Output);
      TextRec(Output).InOutFunc := @CountLines;
      TextRec(Output).FlushFunc := @CountLines;
      { dump_stack writes only a few lines to a device. This handle is none, whatever the stack has in it (issue #323):
        the calls before, and the bits of an address that are the type of a file, which differ from page to page }
      Handle := TextRec(Output).Handle;
      TextRec(Output).Handle := THandle(-1);
      Result := High(LongInt);
      for Pages := 0 to {$ifdef unix}15{$else}0{$endif} do
      begin
        Lines := DumpBelow(Output, get_frame, Pages);
        if Lines < Result then
          Result := Lines;
      end;
      TextRec(Output).Handle := Handle;
      Close(Output);
    end;
  end;
end;

function WalkCount(Depth: LongInt; Walk: TWalk): LongInt;
begin
  try
    Result := WalkDeep(Depth, Walk);
  except
    on EWalk do
      Result := RaiseList^.FrameCount;
  end;
end;

{$pop}
