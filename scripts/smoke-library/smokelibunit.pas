unit smokelibunit;

{ The part of smokelib that has an initialization and a finalization. }
{$mode objfpc}{$H+}
interface

{ Uses exceptions, reference counted strings, a thread variable, the heap of the calling thread and a thread of the
  library's own. Returns Count }
function SmokeWork(Count: LongInt): LongInt; cdecl;
{ The library's finalization adds 1 to Counter^ }
procedure SmokeWatchFinalization(Counter: PLongInt); cdecl;

implementation

uses
  SysUtils, Classes;

threadvar
  Calls: LongInt;

var
  FinalizationCounter: PLongInt;
  Names: TStringList;

function IncOwnCalls(Data: Pointer): PtrInt;
begin
  Inc(Calls);
  Result := Calls;
end;

function SmokeWork(Count: LongInt): LongInt; cdecl;
var
  I, CallsBefore: LongInt;
  Thread: TThreadID;
  List: TStringList;
begin
  Result := 0;
  Inc(Calls);
  CallsBefore := Calls;
  Thread := BeginThread(@IncOwnCalls);
  WaitForThreadTerminate(Thread, 0);
  CloseThread(Thread);
  List := TStringList.Create;
  try
    for I := 1 to Count do
    begin
      List.Add(IntToStr(I) + Names[I mod Names.Count]);
      try
        raise Exception.Create(List[I - 1]);
      except
        on E: Exception do
          if E.Message = List[List.Count - 1] then
            Inc(Result);
      end;
    end;
  finally
    List.Free;
  end;
  if Calls <> CallsBefore then
    Result := -1;
end;

procedure SmokeWatchFinalization(Counter: PLongInt); cdecl;
begin
  FinalizationCounter := Counter;
end;

initialization
  Names := TStringList.Create;
  Names.Add('one');
  Names.Add('two');

finalization
  Names.Free;
  if Assigned(FinalizationCounter) then
    Inc(FinalizationCounter^);

end.
