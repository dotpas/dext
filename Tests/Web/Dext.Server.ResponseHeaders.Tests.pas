unit Dext.Server.ResponseHeaders.Tests;

interface

uses
  Dext.Testing.Attributes;

type
  /// <summary>Response header blocks must stay inside the configured bound.</summary>
  [TestFixture('Dext response headers')]
  TResponseHeaderBoundTests = class
  public
    [Test]
    procedure HeaderBlock_AcceptsMoreThan2048Bytes;
    [Test]
    procedure HeaderBlock_RejectsPastLimit;
    [Test]
    procedure ConcurrentCookieVectors_KeepEachResponseDistinct;
  end;

implementation

uses
  System.SysUtils,
  System.Classes,
  Dext.Assertions,
  Dext.Collections.Vector,
  Dext.Core.Span,
  Dext.Server.ResponseHeaders;

procedure TResponseHeaderBoundTests.HeaderBlock_AcceptsMoreThan2048Bytes;
var
  Buffer: TBytes;
  LengthUsed: Integer;
  State: string;
begin
  SetLength(Buffer, 0);
  LengthUsed := 0;
  State := StringOfChar('s', 1900);
  Should(AppendResponseHeaderBytes(Buffer, LengthUsed, 'HTTP/1.1 302 Found'#13#10)).BeTrue;
  Should(AppendResponseHeaderBytes(Buffer, LengthUsed,
    'Location: https://client.example/callback?error=unsupported_response_type&state=' +
    State + #13#10)).BeTrue;
  Should(AppendResponseHeaderBytes(Buffer, LengthUsed,
    'Set-Cookie: session=one; Path=/'#13#10)).BeTrue;
  Should(AppendResponseHeaderBytes(Buffer, LengthUsed,
    'X-Pad: ' + StringOfChar('p', 64) + #13#10)).BeTrue;
  Should(LengthUsed > 2048).BeTrue;
  Should(LengthUsed <= Length(Buffer)).BeTrue;
end;

procedure TResponseHeaderBoundTests.HeaderBlock_RejectsPastLimit;
var
  Buffer: TBytes;
  LengthUsed: Integer;
begin
  SetLength(Buffer, 0);
  LengthUsed := 0;
  Should(AppendResponseHeaderBytes(Buffer, LengthUsed, StringOfChar('a', 32), 16)).BeFalse;
  Should(LengthUsed).Be(0);
end;

type
  TCookieHeaderWorker = class(TThread)
  public
    Index: Integer;
    Failed: string;
    procedure Execute; override;
  end;

procedure BuildCookieHeader(AIndex: Integer);
var
  Cookies: TVector<string>;
  Cookie: string;
  Buffer: TBytes;
  LengthUsed: Integer;
  Header: string;
  i: Integer;
  Expected: string;
begin
  Expected := 'mw=' + IntToStr(AIndex) + '; Path=/; HttpOnly';
  Cookies.Add(Expected);
  LengthUsed := 0;
  SetLength(Buffer, 256);
  if not AppendResponseHeaderBytes(Buffer, LengthUsed, 'HTTP/1.1 200 OK'#13#10) then
    raise Exception.Create('status line');
  for Cookie in Cookies do
  begin
    if not AppendResponseHeaderBytes(Buffer, LengthUsed, 'Set-Cookie: ') then
      raise Exception.Create('cookie name');
    if not AppendResponseHeaderBytes(Buffer, LengthUsed, Cookie) then
      raise Exception.Create('cookie value');
    if not AppendResponseHeaderBytes(Buffer, LengthUsed, #13#10) then
      raise Exception.Create('cookie end');
  end;
  SetLength(Header, LengthUsed);
  for i := 0 to LengthUsed - 1 do
    Header[i + 1] := Char(Buffer[i]);
  if Pos(Expected, Header) = 0 then
    raise Exception.Create('response lost its own cookie');
  if Cookies[0] <> Expected then
    raise Exception.Create('cookie vector was damaged');
  Cookies.Clear;
end;

procedure TCookieHeaderWorker.Execute;
var
  n: Integer;
begin
  try
    for n := 1 to 2000 do
      BuildCookieHeader(Index);
  except
    on E: Exception do
      Failed := E.ClassName + ': ' + E.Message;
  end;
end;

procedure TResponseHeaderBoundTests.ConcurrentCookieVectors_KeepEachResponseDistinct;
var
  Workers: array[0..15] of TCookieHeaderWorker;
  i: Integer;
begin
  for i := 0 to High(Workers) do
  begin
    Workers[i] := TCookieHeaderWorker.Create(True);
    Workers[i].FreeOnTerminate := False;
    Workers[i].Index := i;
    Workers[i].Start;
  end;
  try
    for i := 0 to High(Workers) do
    begin
      Workers[i].WaitFor;
      Should(Workers[i].Failed).Be('');
    end;
  finally
    for i := 0 to High(Workers) do
      Workers[i].Free;
  end;
end;

end.
