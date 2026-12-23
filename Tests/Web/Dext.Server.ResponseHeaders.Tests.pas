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
  end;

implementation

uses
  System.SysUtils,
  Dext.Assertions,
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

end.
