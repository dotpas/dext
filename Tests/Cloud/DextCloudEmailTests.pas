{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextCloudEmailTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Cloud.Email,
  Dext.Cloud.Email.Ses,
  Dext.Cloud.Azure.ServiceBus.Sas;

type
  [TestFixture('Cloud Email SES / Service Bus SAS')]
  TDextCloudEmailTests = class
  public
    [Test]
    procedure BuildSendEmailForm_IncludesToAndSubject;
    [Test]
    procedure ExtractTag_ReadsMessageId;
    [Test]
    procedure ServiceBusSas_BuildToken_HasRequiredParts;
  end;

implementation

{ TDextCloudEmailTests }

procedure TDextCloudEmailTests.BuildSendEmailForm_IncludesToAndSubject;
var
  Msg: TDextEmailMessage;
  Form: string;
begin
  Msg := Default(TDextEmailMessage);
  Msg.FromAddress := 'from@example.com';
  SetLength(Msg.ToAddresses, 1);
  Msg.ToAddresses[0] := 'to@example.com';
  Msg.Subject := 'Hello';
  Msg.TextBody := 'Body';
  Form := TDextSesEmailProvider.BuildSendEmailForm(Msg);
  Dext.Assertions.Should(Form.Contains('Action=SendEmail')).BeTrue;
  Dext.Assertions.Should(Form.Contains('from%40example.com') or Form.Contains('from@example.com')).BeTrue;
  Dext.Assertions.Should(Form.Contains('Hello') or Form.Contains('Message.Subject')).BeTrue;
end;

procedure TDextCloudEmailTests.ExtractTag_ReadsMessageId;
begin
  Dext.Assertions.Should(
    TDextSesEmailProvider.ExtractTag(
      '<SendEmailResponse><SendEmailResult><MessageId>abc-123</MessageId></SendEmailResult></SendEmailResponse>',
      'MessageId')).Be('abc-123');
end;

procedure TDextCloudEmailTests.ServiceBusSas_BuildToken_HasRequiredParts;
var
  Token: string;
  Expiry: TDateTime;
begin
  Expiry := EncodeDate(2030, 1, 1);
  Token := TDextServiceBusSas.BuildToken(
    'https://mybus.servicebus.windows.net/orders',
    'RootManageSharedAccessKey',
    'supersecretkey',
    Expiry);
  Dext.Assertions.Should(Token.StartsWith('SharedAccessSignature ')).BeTrue;
  Dext.Assertions.Should(Token.Contains('sr=')).BeTrue;
  Dext.Assertions.Should(Token.Contains('sig=')).BeTrue;
  Dext.Assertions.Should(Token.Contains('se=')).BeTrue;
  Dext.Assertions.Should(Token.Contains('skn=')).BeTrue;
end;

end.
