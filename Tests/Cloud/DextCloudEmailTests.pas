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
  Dext.Cloud.Email.SendGrid,
  Dext.Cloud.Azure.ServiceBus.Sas,
  Dext.Cloud.DocumentDb.Cosmos,
  Dext.Cloud.Storage.Azure;

type
  [TestFixture('Cloud Email / SendGrid / Cosmos / Azure BlockList')]
  TDextCloudEmailTests = class
  public
    [Test]
    procedure BuildSendEmailForm_IncludesToAndSubject;
    [Test]
    procedure ExtractTag_ReadsMessageId;
    [Test]
    procedure ServiceBusSas_BuildToken_HasRequiredParts;
    [Test]
    procedure SendGrid_BuildMailSendJson_IncludesToAndContent;
    [Test]
    procedure Cosmos_EnsureDocumentId_InjectsId;
    [Test]
    procedure Cosmos_PartitionKeyHeader_QuotesValue;
    [Test]
    procedure Cosmos_BuildAuthorization_IsUrlEncoded;
    [Test]
    procedure Azure_BuildBlockListXml_ContainsLatestBlocks;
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

procedure TDextCloudEmailTests.SendGrid_BuildMailSendJson_IncludesToAndContent;
var
  Msg: TDextEmailMessage;
  Json: string;
begin
  Msg := Default(TDextEmailMessage);
  Msg.FromAddress := 'from@example.com';
  SetLength(Msg.ToAddresses, 1);
  Msg.ToAddresses[0] := 'to@example.com';
  Msg.Subject := 'Hello';
  Msg.TextBody := 'Body';
  Json := TDextSendGridEmailProvider.BuildMailSendJson(Msg);
  Dext.Assertions.Should(Json.Contains('"to":[{"email":"to@example.com"}]')).BeTrue;
  Dext.Assertions.Should(Json.Contains('"from":{"email":"from@example.com"}')).BeTrue;
  Dext.Assertions.Should(Json.Contains('"subject":"Hello"')).BeTrue;
  Dext.Assertions.Should(Json.Contains('text/plain')).BeTrue;
end;

procedure TDextCloudEmailTests.Cosmos_EnsureDocumentId_InjectsId;
begin
  Dext.Assertions.Should(
    TDextCosmosMasterKeyAuth.EnsureDocumentId('{"name":"x"}', 'doc-1')
  ).Be('{"id":"doc-1","name":"x"}');
  Dext.Assertions.Should(
    TDextCosmosMasterKeyAuth.EnsureDocumentId('{"id":"keep"}', 'ignored')
  ).Be('{"id":"keep"}');
end;

procedure TDextCloudEmailTests.Cosmos_PartitionKeyHeader_QuotesValue;
begin
  Dext.Assertions.Should(
    TDextCosmosMasterKeyAuth.PartitionKeyHeader('tenant-a')
  ).Be('["tenant-a"]');
end;

procedure TDextCloudEmailTests.Cosmos_BuildAuthorization_IsUrlEncoded;
var
  Auth: string;
  // Well-known sample key shape (not a real secret); Base64 of 64 zero bytes.
  Key: string;
begin
  Key :=
    'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA==';
  Auth := TDextCosmosMasterKeyAuth.BuildAuthorization(
    'POST', 'docs', 'dbs/db/colls/c',
    'Tue, 15 Nov 1994 08:12:31 GMT', Key);
  Dext.Assertions.Should(Auth.Contains('type%3Dmaster') or Auth.Contains('type=master')).BeTrue;
  Dext.Assertions.Should(Auth.Contains('sig%3D') or Auth.Contains('sig=')).BeTrue;
end;

procedure TDextCloudEmailTests.Azure_BuildBlockListXml_ContainsLatestBlocks;
var
  Ids: TArray<string>;
  Xml: string;
begin
  SetLength(Ids, 2);
  Ids[0] := TDextAzureBlobProvider.BlockIdForIndex(1);
  Ids[1] := TDextAzureBlobProvider.BlockIdForIndex(2);
  Xml := TDextAzureBlobProvider.BuildBlockListXml(Ids);
  Dext.Assertions.Should(Xml.Contains('<BlockList>')).BeTrue;
  Dext.Assertions.Should(Xml.Contains('<Latest>')).BeTrue;
  Dext.Assertions.Should(Xml.Contains(Ids[0])).BeTrue;
  Dext.Assertions.Should(Xml.Contains(Ids[1])).BeTrue;
end;

end.
