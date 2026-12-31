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

{ every routine keeps a frame }
{$push}{$optimization nostackframe}

function WalkDeep(Depth: LongInt; Walk: TWalk): LongInt;
var
  Frames: array[0..63] of CodePointer;
  Output: Text;
  Handle: THandle;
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
      { dump_stack writes only a few lines to a device }
      Handle := TextRec(Output).Handle;
      TextRec(Output).Handle := THandle(-1);
      WalkLines := 0;
      dump_stack(Output, get_frame);
      Result := WalkLines;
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
