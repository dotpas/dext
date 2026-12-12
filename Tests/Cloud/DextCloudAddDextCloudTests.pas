{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextCloudAddDextCloudTests;

{$I Dext.inc}

interface

uses
  System.Classes,
  System.SysUtils,
  System.IOUtils,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.DI.Interfaces,
  Dext.DI.Core,
  Dext.Cloud.Storage,
  Dext.Cloud.Queue,
  Dext.Cloud.Email,
  Dext.Cloud.DocumentDb,
  Dext.Cloud.Memory,
  Dext.Cloud.Extensions;

type
  [TestFixture('Dext Cloud AddDextCloud')]
  TDextCloudAddDextCloudTests = class
  public
    [Test]
    procedure MemoryProfile_RegistersFacadeAndProviders;
    [Test]
    procedure MemoryStorage_UploadDownloadRoundtrip;
    [Test]
    procedure MemoryQueue_SendReceiveDelete;
    [Test]
    procedure MemoryEmail_SendIncrements;
    [Test]
    procedure MemoryDocuments_UpsertGetDelete;
    [Test]
    procedure FromProfile_Unknown_Raises;
    [Test]
    procedure CloudTemplate_OnDiskHasAddDextCloud;
  end;

implementation

{ TDextCloudAddDextCloudTests }

procedure TDextCloudAddDextCloudTests.MemoryProfile_RegistersFacadeAndProviders;
var
  Services: IServiceCollection;
  Provider: IServiceProvider;
  Cloud: IDextCloud;
begin
  Services := TDextDIFactory.CreateServiceCollection;
  TDextCloudServiceExtensions.AddDextCloud(Services, 'memory');
  Provider := Services.BuildServiceProvider;
  Cloud := TDextServices.GetRequiredService<IDextCloud>(Provider);
  Dext.Assertions.Should(Cloud <> nil).BeTrue;
  Dext.Assertions.Should(Cloud.Storage <> nil).BeTrue;
  Dext.Assertions.Should(Cloud.Queue <> nil).BeTrue;
  Dext.Assertions.Should(Cloud.Email <> nil).BeTrue;
  Dext.Assertions.Should(Cloud.Documents <> nil).BeTrue;
  Dext.Assertions.Should(
    TDextServices.GetRequiredService<IDextStorageProvider>(Provider) <> nil).BeTrue;
end;

procedure TDextCloudAddDextCloudTests.MemoryStorage_UploadDownloadRoundtrip;
var
  Storage: IDextStorageProvider;
  Up, Down: TMemoryStream;
  Bytes: TBytes;
  Text: string;
begin
  Storage := TMemoryStorageProvider.Create;
  Up := TMemoryStream.Create;
  Down := TMemoryStream.Create;
  try
    Bytes := TEncoding.UTF8.GetBytes('hello-cloud');
    Up.WriteBuffer(Bytes[0], Length(Bytes));
    Up.Position := 0;
    Dext.Assertions.Should(Storage.UploadAsync('b', 'k.txt', Up).Await).BeTrue;
    Dext.Assertions.Should(Storage.DownloadAsync('b', 'k.txt', Down).Await).BeTrue;
    Down.Position := 0;
    SetLength(Bytes, Down.Size);
    if Down.Size > 0 then
      Down.ReadBuffer(Bytes[0], Down.Size);
    Text := TEncoding.UTF8.GetString(Bytes);
    Dext.Assertions.Should(Text).Be('hello-cloud');
    Dext.Assertions.Should(Storage.GetPresignedUrl('b', 'k.txt', 5).Contains('memory://')).BeTrue;
  finally
    Up.Free;
    Down.Free;
  end;
end;

procedure TDextCloudAddDextCloudTests.MemoryQueue_SendReceiveDelete;
var
  Queue: IDextQueueProvider;
  Id: string;
  Msgs: TArray<TDextQueueMessage>;
begin
  Queue := TMemoryQueueProvider.Create;
  Id := Queue.SendAsync('q1', 'payload').Await;
  Dext.Assertions.Should(Id <> '').BeTrue;
  Msgs := Queue.ReceiveAsync('q1', 10).Await;
  Dext.Assertions.Should(Length(Msgs)).Be(1);
  Dext.Assertions.Should(Msgs[0].Body).Be('payload');
  Dext.Assertions.Should(Queue.DeleteAsync('q1', Msgs[0].ReceiptHandle).Await).BeTrue;
  Msgs := Queue.ReceiveAsync('q1', 10).Await;
  Dext.Assertions.Should(Length(Msgs)).Be(0);
end;

procedure TDextCloudAddDextCloudTests.MemoryEmail_SendIncrements;
var
  Email: IDextEmailProvider;
  Msg: TDextEmailMessage;
  SendResult: TDextEmailSendResult;
begin
  Email := TMemoryEmailProvider.Create;
  Msg := Default(TDextEmailMessage);
  Msg.FromAddress := 'a@b.c';
  SetLength(Msg.ToAddresses, 1);
  Msg.ToAddresses[0] := 'd@e.f';
  Msg.Subject := 's';
  Msg.TextBody := 't';
  SendResult := Email.SendAsync(Msg).Await;
  Dext.Assertions.Should(SendResult.MessageId.StartsWith('mem-')).BeTrue;
  Dext.Assertions.Should((Email as TMemoryEmailProvider).GetSentCount).Be(1);
end;

procedure TDextCloudAddDextCloudTests.MemoryDocuments_UpsertGetDelete;
var
  Docs: IDextDocumentDbProvider;
  Item, Got: TDextDocumentDbItem;
begin
  Docs := TMemoryDocumentDbProvider.Create;
  Item := Default(TDextDocumentDbItem);
  Item.Id := '1';
  Item.PartitionKey := 'pk';
  Item.Json := '{"id":"1","n":1}';
  Docs.UpsertAsync('db', 'c', Item).Await;
  Got := Docs.GetAsync('db', 'c', '1', 'pk').Await;
  Dext.Assertions.Should(Got.Json).Be(Item.Json);
  Dext.Assertions.Should(Docs.DeleteAsync('db', 'c', '1', 'pk').Await).BeTrue;
end;

procedure TDextCloudAddDextCloudTests.FromProfile_Unknown_Raises;
var
  Raised: Boolean;
begin
  Raised := False;
  try
    TDextCloudOptions.FromProfile('nope');
  except
    on E: EArgumentException do
      Raised := True;
  end;
  Dext.Assertions.Should(Raised).BeTrue;
end;

procedure TDextCloudAddDextCloudTests.CloudTemplate_OnDiskHasAddDextCloud;
var
  RepoRoot, StartupPath, Startup: string;
  Dir: string;
begin
  Dir := GetCurrentDir;
  RepoRoot := '';
  while (Dir <> '') and DirectoryExists(Dir) do
  begin
    if TFile.Exists(TPath.Combine(Dir, 'Templates\Projects\cloud\Startup.pas.template')) then
    begin
      RepoRoot := Dir;
      Break;
    end;
    if SameText(TPath.GetPathRoot(Dir), Dir) then
      Break;
    Dir := TPath.GetDirectoryName(ExcludeTrailingPathDelimiter(Dir));
  end;
  if RepoRoot = '' then
  begin
    Dir := ExpandFileName(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\..'));
    if TFile.Exists(TPath.Combine(Dir, 'Templates\Projects\cloud\Startup.pas.template')) then
      RepoRoot := Dir;
  end;
  Dext.Assertions.Should(RepoRoot <> '').BeTrue;
  StartupPath := TPath.Combine(RepoRoot, 'Templates\Projects\cloud\Startup.pas.template');
  Startup := TFile.ReadAllText(StartupPath, TEncoding.UTF8);
  Dext.Assertions.Should(Startup.Contains('AddDextCloud')).BeTrue;
  Dext.Assertions.Should(Startup.Contains('@CloudProfile')).BeTrue;
  Dext.Assertions.Should(Startup.Contains('/cloud/ping')).BeTrue;
end;

end.
