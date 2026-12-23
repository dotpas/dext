unit Dext.Identity.TlsClose.Tests;

{$I Dext.inc}

interface

uses
  Dext.Testing.Attributes;

type
  /// <summary>TLS close_notify must look closed after a real handshake.</summary>
  [TestFixture('Dext identity TLS close')]
  TIdentityTlsCloseTests = class
  public
    [Test]
    procedure OpenSSL_CloseNotify_ReportsClosed;
  end;

implementation

uses
  System.SysUtils,
  Dext.Assertions,
  Dext.Net.Security,
  Dext.Net.Security.OpenSSL,
  Dext.Net.Security.TestCerts;

procedure TIdentityTlsCloseTests.OpenSSL_CloseNotify_ReportsClosed;
var
  ClientOptions: TDextTLSOptions;
  ServerOptions: TDextTLSOptions;
  ClientEngine: IDextTLSEngine;
  ServerEngine: IDextTLSEngine;
  ClientStatus: TDextTLSEngineStatus;
  ServerStatus: TDextTLSEngineStatus;
  NetworkBuffer: TBytes;
  Decrypted: TBytes;
  CertFile: string;
  KeyFile: string;
  ReadCount: Integer;
  WireCount: Integer;
  Iteration: Integer;
begin
{$IFNDEF DEXT_ENABLE_SSL}
  Exit;
{$ENDIF}
  EnsureTestCertificates(CertFile, KeyFile);
  ServerOptions := TDextTLSOptions.DefaultServer(CertFile, KeyFile);
  ServerOptions.ALPNProtocols := ['http/1.1'];
  ClientOptions := TDextTLSOptions.DefaultClient;
  ClientOptions.VerifyServerCertificate := False;
  ClientOptions.Host := 'localhost';
  ClientOptions.ALPNProtocols := ['http/1.1'];
  ClientEngine := TDextOpenSSLTLSEngine.Create(ClientOptions, tlsmClient);
  ServerEngine := TDextOpenSSLTLSEngine.Create(ServerOptions, tlsmServer);
  SetLength(NetworkBuffer, 16 * 1024);

  for Iteration := 1 to 100 do
  begin
    ClientStatus := ClientEngine.DoHandshake;
    repeat
      WireCount := ClientEngine.EncryptedOutgoing(
        @NetworkBuffer[0], Length(NetworkBuffer));
      if WireCount > 0 then
        Should(ServerEngine.EncryptedIncoming(
          @NetworkBuffer[0], WireCount)).Be(WireCount);
    until WireCount = 0;

    ServerStatus := ServerEngine.DoHandshake;
    repeat
      WireCount := ServerEngine.EncryptedOutgoing(
        @NetworkBuffer[0], Length(NetworkBuffer));
      if WireCount > 0 then
        Should(ClientEngine.EncryptedIncoming(
          @NetworkBuffer[0], WireCount)).Be(WireCount);
    until WireCount = 0;

    if ClientEngine.IsHandshakeCompleted and
       ServerEngine.IsHandshakeCompleted then
      Break;
    Should(ClientStatus = tlsError).BeFalse;
    Should(ServerStatus = tlsError).BeFalse;
  end;

  Should(ClientEngine.IsHandshakeCompleted).BeTrue;
  Should(ServerEngine.IsHandshakeCompleted).BeTrue;
  Should(ClientEngine.Shutdown = tlsIOError).BeFalse;
  repeat
    WireCount := ClientEngine.EncryptedOutgoing(
      @NetworkBuffer[0], Length(NetworkBuffer));
    if WireCount > 0 then
      ServerEngine.EncryptedIncoming(@NetworkBuffer[0], WireCount);
  until WireCount = 0;

  SetLength(Decrypted, 64);
  ReadCount := ServerEngine.PlaintextRead(@Decrypted[0], Length(Decrypted));
  Should(ReadCount).Be(0);
  Should(ServerEngine.GetLastIOStatus = tlsIOClosed).BeTrue;
end;

end.
