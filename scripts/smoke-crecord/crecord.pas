{ crecord.pas: the smoke row <host>:crecord (SMOKE_CRECORD in toolchain.conf). Records by value between C and Pascal, in
  registers and on the stack, with numbers of one and two bytes between them (issue #197). crecord.c, compiled with the
  host's C compiler, has the C half of each type and says what the three ways are. On macOS the program does the same
  calls once more through the Rtti unit and ffi.manager. Prints "crecord ok". }
{$mode objfpc}{$h+}{$packrecords c}
program CRecord;

{$ifdef DARWIN}
  {$define Through_Rtti}
{$endif}
{$ifdef UNIX}{$linklib c}{$endif}
{$L crecordc.o}

{$ifdef Through_Rtti}
uses
  TypInfo, Rtti, ffi.manager;
{$endif}

type
  TBytes1 = record A: Byte; end;
  TBytes3 = record A, B, C: Byte; end;
  TBytes5 = record A: array[0..4] of Byte; end;
  TBytes8 = record A: array[0..7] of Byte; end;
  TBytes9 = record A: array[0..8] of Byte; end;
  TBytes16 = record A: array[0..15] of Byte; end;
  TBytes17 = record A: array[0..16] of Byte; end;
  TWords3 = record A, B, C: SmallInt; end;
  TLongs1 = record A: LongInt; end;
  TLongs3 = record A, B, C: LongInt; end;
  TRange = record A, B: Int64; end; { NSRange }
  TSingles1 = record A: Single; end;
  TSingles2 = record A, B: Single; end;
  TSingles3 = record A, B, C: Single; end;
  TSingles4 = record A: array[0..3] of Single; end;
  TPoint = record X, Y: Double; end; { CGPoint }
  TRect = record Origin, Size: TPoint; end; { CGRect }
  TMatrix = record A: array[0..5] of Double; end; { CGAffineTransform }
  TMixed8 = record A: Single; B: LongInt; end;
  TMixed12 = record A: LongInt; B: Single; C, D: SmallInt; end;
  TPacked9 = packed record A: Byte; B: Double; end;
  TPacked14 = packed record A: SmallInt; B: Int64; C: LongInt; end;
  TVariants8 = record case Byte of 0: (A: Double); 1: (B: array[0..1] of LongInt); end;
  TVariants6 = record case Byte of 0: (A: array[0..2] of SmallInt); 1: (B: array[0..5] of Byte); end;
  TNested7 = record A: TBytes3; B: Byte; C: TBytes3; end;

  TFrom = function(Code: CodePointer; Way: LongInt): LongInt; cdecl;

var
  Wrong: LongInt = 0;

procedure Expect(const AType, AWhat: string; AWay, AMask: LongInt);
begin
  if AMask = 0 then
    Exit;
  Inc(Wrong);
  WriteLn(AType, ', way ', AWay, ', ', AWhat, ': wrong arguments ', BinStr(AMask, 9));
end;

procedure Fill(P: PByte; Size, First: LongInt);
begin
  while Size > 0 do begin
    P^ := Byte(First);
    Inc(P);
    Inc(First);
    Dec(Size);
  end;
end;

function Differs(P: PByte; Size, First: LongInt): LongInt;
begin
  Result := 0;
  while Size > 0 do begin
    if P^ <> Byte(First) then
      Exit(1);
    Inc(P);
    Inc(First);
    Dec(Size);
  end;
end;

type
  generic TCheck<T> = class
  public type
    TWay0 = function(A: T; S: Byte; B: T; N: SmallInt; F: Double): LongInt; cdecl;
    TWay1 = function(I0, I1, I2, I3, I4, I5, I6: LongInt; A: T; S: Byte; B: T; N: SmallInt; F: Double): LongInt; cdecl;
    TWay2 = function(I0, I1, I2, I3, I4, I5, I6, I7: LongInt; D0, D1, D2, D3, D4, D5, D6, D7: Double; R: Byte; A: T;
      S: Byte; B: T; N: SmallInt; F: Single; U: Byte): LongInt; cdecl;
  private
    class function Compare(const A: T; S: Byte; const B: T; N: SmallInt; F: Double): LongInt; static;
    class function Way0(A: T; S: Byte; B: T; N: SmallInt; F: Double): LongInt; cdecl; static;
    class function Way1(I0, I1, I2, I3, I4, I5, I6: LongInt; A: T; S: Byte; B: T; N: SmallInt; F: Double): LongInt;
      cdecl; static;
    class function Way2(I0, I1, I2, I3, I4, I5, I6, I7: LongInt; D0, D1, D2, D3, D4, D5, D6, D7: Double; R: Byte; A: T;
      S: Byte; B: T; N: SmallInt; F: Single; U: Byte): LongInt; cdecl; static;
{$ifdef Through_Rtti}
    class procedure RunRtti(const AName: string; AWay: LongInt; ATo, AFrom: CodePointer); static;
{$endif}
  public
    class procedure Run(const AName: string; ATo0, ATo1, ATo2, AFrom: CodePointer); static;
  end;

class function TCheck.Compare(const A: T; S: Byte; const B: T; N: SmallInt; F: Double): LongInt;
begin
  Result := Differs(@A, SizeOf(T), 11) or Ord(S <> 101) shl 1 or Differs(@B, SizeOf(T), 41) shl 2 or
    Ord(N <> 10203) shl 3 or Ord(F <> 2.5) shl 4;
end;

class function TCheck.Way0(A: T; S: Byte; B: T; N: SmallInt; F: Double): LongInt; cdecl;
begin
  Result := Compare(A, S, B, N, F);
end;

class function TCheck.Way1(I0, I1, I2, I3, I4, I5, I6: LongInt; A: T; S: Byte; B: T; N: SmallInt; F: Double): LongInt;
  cdecl;
begin
  Result := Compare(A, S, B, N, F) or Ord((I0 <> 1) or (I6 <> 7)) shl 5;
end;

class function TCheck.Way2(I0, I1, I2, I3, I4, I5, I6, I7: LongInt; D0, D1, D2, D3, D4, D5, D6, D7: Double; R: Byte;
  A: T; S: Byte; B: T; N: SmallInt; F: Single; U: Byte): LongInt; cdecl;
begin
  Result := Compare(A, S, B, N, F) or Ord((I0 <> 1) or (I7 <> 8)) shl 5 or Ord((D0 <> 1) or (D7 <> 8)) shl 6 or
    Ord(R <> 102) shl 7 or Ord(U <> 103) shl 8;
end;

class procedure TCheck.Run(const AName: string; ATo0, ATo1, ATo2, AFrom: CodePointer);
var
  A, B: T;
begin
  Fill(@A, SizeOf(T), 11);
  Fill(@B, SizeOf(T), 41);
  Expect(AName, 'to C', 0, TWay0(ATo0)(A, 101, B, 10203, 2.5));
  Expect(AName, 'to C', 1, TWay1(ATo1)(1, 2, 3, 4, 5, 6, 7, A, 101, B, 10203, 2.5));
  Expect(AName, 'to C', 2,
    TWay2(ATo2)(1, 2, 3, 4, 5, 6, 7, 8, 1, 2, 3, 4, 5, 6, 7, 8, 102, A, 101, B, 10203, 2.5, 103));
  Expect(AName, 'from C', 0, TFrom(AFrom)(CodePointer(@Way0), 0));
  Expect(AName, 'from C', 1, TFrom(AFrom)(CodePointer(@Way1), 1));
  Expect(AName, 'from C', 2, TFrom(AFrom)(CodePointer(@Way2), 2));
{$ifdef Through_Rtti}
  RunRtti(AName, 0, ATo0, AFrom);
  RunRtti(AName, 1, ATo1, AFrom);
  RunRtti(AName, 2, ATo2, AFrom);
{$endif}
end;

{$ifdef Through_Rtti}
type
  TPointers = specialize TArray<Pointer>;

{ AContext has the arguments that C passes }
procedure Answer(const AArgs: TPointers; AResult, AContext: Pointer);
var
  Expected: TValueArray;
  I: LongInt;
begin
  Expected := TValueArray(AContext);
  PLongInt(AResult)^ := Ord(Length(AArgs) <> Length(Expected));
  if PLongInt(AResult)^ = 0 then
    for I := 0 to High(AArgs) do
      if CompareByte(AArgs[I]^, Expected[I].GetReferenceToRawData^, Expected[I].DataSize) <> 0 then
        PLongInt(AResult)^ := PLongInt(AResult)^ or 1 shl (I - (Length(AArgs) - 5));
end;

class procedure TCheck.RunRtti(const AName: string; AWay: LongInt; ATo, AFrom: CodePointer);
var
  Args: TValueArray;
  Infos: array of TFunctionCallParameterInfo;
  Made: TFunctionCallCallback;
  Number: Double;
  Room: T;
  I: LongInt;

  procedure Add(AData: Pointer; AInfo: PTypeInfo);
  begin
    SetLength(Args, Length(Args) + 1);
    TValue.Make(AData, AInfo, Args[High(Args)]);
  end;

  procedure AddByte(AValue: Byte);
  begin
    Add(@AValue, TypeInfo(Byte));
  end;

  procedure AddRecord(AFirst: LongInt);
  begin
    Fill(@Room, SizeOf(T), AFirst);
    Add(@Room, TypeInfo(T));
  end;

  procedure AddTail;
  var
    N: SmallInt;
    F: Single;
  begin
    AddRecord(11);
    AddByte(101);
    AddRecord(41);
    N := 10203;
    Add(@N, TypeInfo(SmallInt));
    F := 2.5;
    Number := F;
    if AWay = 2 then
      Add(@F, TypeInfo(Single))
    else
      Add(@Number, TypeInfo(Double));
    if AWay = 2 then
      AddByte(103);
  end;

begin
  Args := nil;
  if AWay > 0 then
    for I := 1 to 6 + AWay do
      Add(@I, TypeInfo(LongInt));
  if AWay = 2 then begin
    for I := 1 to 8 do begin
      Number := I;
      Add(@Number, TypeInfo(Double));
    end;
    AddByte(102);
  end;
  AddTail;
  Expect(AName, 'to C through Rtti', AWay, Invoke(ATo, Args, ccCdecl, TypeInfo(LongInt), True, False).AsInteger);
  Infos := nil;
  SetLength(Infos, Length(Args));
  for I := 0 to High(Args) do
    Infos[I].ParamType := Args[I].TypeInfo;
  Made := CreateCallbackProc(@Answer, ccCdecl, Infos, TypeInfo(LongInt), [fcfStatic], Pointer(Args));
  Expect(AName, 'from C through Rtti', AWay, TFrom(AFrom)(Made.CodeAddress, AWay));
  Made.Free;
end;
{$endif}

procedure bytes1_to0; cdecl; external;
procedure bytes1_to1; cdecl; external;
procedure bytes1_to2; cdecl; external;
procedure bytes1_from; cdecl; external;
procedure bytes3_to0; cdecl; external;
procedure bytes3_to1; cdecl; external;
procedure bytes3_to2; cdecl; external;
procedure bytes3_from; cdecl; external;
procedure bytes5_to0; cdecl; external;
procedure bytes5_to1; cdecl; external;
procedure bytes5_to2; cdecl; external;
procedure bytes5_from; cdecl; external;
procedure bytes8_to0; cdecl; external;
procedure bytes8_to1; cdecl; external;
procedure bytes8_to2; cdecl; external;
procedure bytes8_from; cdecl; external;
procedure bytes9_to0; cdecl; external;
procedure bytes9_to1; cdecl; external;
procedure bytes9_to2; cdecl; external;
procedure bytes9_from; cdecl; external;
procedure bytes16_to0; cdecl; external;
procedure bytes16_to1; cdecl; external;
procedure bytes16_to2; cdecl; external;
procedure bytes16_from; cdecl; external;
procedure bytes17_to0; cdecl; external;
procedure bytes17_to1; cdecl; external;
procedure bytes17_to2; cdecl; external;
procedure bytes17_from; cdecl; external;
procedure words3_to0; cdecl; external;
procedure words3_to1; cdecl; external;
procedure words3_to2; cdecl; external;
procedure words3_from; cdecl; external;
procedure longs1_to0; cdecl; external;
procedure longs1_to1; cdecl; external;
procedure longs1_to2; cdecl; external;
procedure longs1_from; cdecl; external;
procedure longs3_to0; cdecl; external;
procedure longs3_to1; cdecl; external;
procedure longs3_to2; cdecl; external;
procedure longs3_from; cdecl; external;
procedure range_to0; cdecl; external;
procedure range_to1; cdecl; external;
procedure range_to2; cdecl; external;
procedure range_from; cdecl; external;
procedure singles1_to0; cdecl; external;
procedure singles1_to1; cdecl; external;
procedure singles1_to2; cdecl; external;
procedure singles1_from; cdecl; external;
procedure singles2_to0; cdecl; external;
procedure singles2_to1; cdecl; external;
procedure singles2_to2; cdecl; external;
procedure singles2_from; cdecl; external;
procedure singles3_to0; cdecl; external;
procedure singles3_to1; cdecl; external;
procedure singles3_to2; cdecl; external;
procedure singles3_from; cdecl; external;
procedure singles4_to0; cdecl; external;
procedure singles4_to1; cdecl; external;
procedure singles4_to2; cdecl; external;
procedure singles4_from; cdecl; external;
procedure point_to0; cdecl; external;
procedure point_to1; cdecl; external;
procedure point_to2; cdecl; external;
procedure point_from; cdecl; external;
procedure rect_to0; cdecl; external;
procedure rect_to1; cdecl; external;
procedure rect_to2; cdecl; external;
procedure rect_from; cdecl; external;
procedure matrix_to0; cdecl; external;
procedure matrix_to1; cdecl; external;
procedure matrix_to2; cdecl; external;
procedure matrix_from; cdecl; external;
procedure mixed8_to0; cdecl; external;
procedure mixed8_to1; cdecl; external;
procedure mixed8_to2; cdecl; external;
procedure mixed8_from; cdecl; external;
procedure mixed12_to0; cdecl; external;
procedure mixed12_to1; cdecl; external;
procedure mixed12_to2; cdecl; external;
procedure mixed12_from; cdecl; external;
procedure packed9_to0; cdecl; external;
procedure packed9_to1; cdecl; external;
procedure packed9_to2; cdecl; external;
procedure packed9_from; cdecl; external;
procedure packed14_to0; cdecl; external;
procedure packed14_to1; cdecl; external;
procedure packed14_to2; cdecl; external;
procedure packed14_from; cdecl; external;
procedure variants8_to0; cdecl; external;
procedure variants8_to1; cdecl; external;
procedure variants8_to2; cdecl; external;
procedure variants8_from; cdecl; external;
procedure variants6_to0; cdecl; external;
procedure variants6_to1; cdecl; external;
procedure variants6_to2; cdecl; external;
procedure variants6_from; cdecl; external;
procedure nested7_to0; cdecl; external;
procedure nested7_to1; cdecl; external;
procedure nested7_to2; cdecl; external;
procedure nested7_from; cdecl; external;

begin
  specialize TCheck<TBytes1>.Run('bytes1', @bytes1_to0, @bytes1_to1, @bytes1_to2, @bytes1_from);
  specialize TCheck<TBytes3>.Run('bytes3', @bytes3_to0, @bytes3_to1, @bytes3_to2, @bytes3_from);
  specialize TCheck<TBytes5>.Run('bytes5', @bytes5_to0, @bytes5_to1, @bytes5_to2, @bytes5_from);
  specialize TCheck<TBytes8>.Run('bytes8', @bytes8_to0, @bytes8_to1, @bytes8_to2, @bytes8_from);
  specialize TCheck<TBytes9>.Run('bytes9', @bytes9_to0, @bytes9_to1, @bytes9_to2, @bytes9_from);
  specialize TCheck<TBytes16>.Run('bytes16', @bytes16_to0, @bytes16_to1, @bytes16_to2, @bytes16_from);
  specialize TCheck<TBytes17>.Run('bytes17', @bytes17_to0, @bytes17_to1, @bytes17_to2, @bytes17_from);
  specialize TCheck<TWords3>.Run('words3', @words3_to0, @words3_to1, @words3_to2, @words3_from);
  specialize TCheck<TLongs1>.Run('longs1', @longs1_to0, @longs1_to1, @longs1_to2, @longs1_from);
  specialize TCheck<TLongs3>.Run('longs3', @longs3_to0, @longs3_to1, @longs3_to2, @longs3_from);
  specialize TCheck<TRange>.Run('range', @range_to0, @range_to1, @range_to2, @range_from);
  specialize TCheck<TSingles1>.Run('singles1', @singles1_to0, @singles1_to1, @singles1_to2, @singles1_from);
  specialize TCheck<TSingles2>.Run('singles2', @singles2_to0, @singles2_to1, @singles2_to2, @singles2_from);
  specialize TCheck<TSingles3>.Run('singles3', @singles3_to0, @singles3_to1, @singles3_to2, @singles3_from);
  specialize TCheck<TSingles4>.Run('singles4', @singles4_to0, @singles4_to1, @singles4_to2, @singles4_from);
  specialize TCheck<TPoint>.Run('point', @point_to0, @point_to1, @point_to2, @point_from);
  specialize TCheck<TRect>.Run('rect', @rect_to0, @rect_to1, @rect_to2, @rect_from);
  specialize TCheck<TMatrix>.Run('matrix', @matrix_to0, @matrix_to1, @matrix_to2, @matrix_from);
  specialize TCheck<TMixed8>.Run('mixed8', @mixed8_to0, @mixed8_to1, @mixed8_to2, @mixed8_from);
  specialize TCheck<TMixed12>.Run('mixed12', @mixed12_to0, @mixed12_to1, @mixed12_to2, @mixed12_from);
  specialize TCheck<TPacked9>.Run('packed9', @packed9_to0, @packed9_to1, @packed9_to2, @packed9_from);
  specialize TCheck<TPacked14>.Run('packed14', @packed14_to0, @packed14_to1, @packed14_to2, @packed14_from);
  specialize TCheck<TVariants8>.Run('variants8', @variants8_to0, @variants8_to1, @variants8_to2, @variants8_from);
  specialize TCheck<TVariants6>.Run('variants6', @variants6_to0, @variants6_to1, @variants6_to2, @variants6_from);
  specialize TCheck<TNested7>.Run('nested7', @nested7_to0, @nested7_to1, @nested7_to2, @nested7_from);
  if Wrong <> 0 then begin
    WriteLn(Wrong, ' wrong calls');
    Halt(1);
  end;
  WriteLn('crecord ok');
end.
