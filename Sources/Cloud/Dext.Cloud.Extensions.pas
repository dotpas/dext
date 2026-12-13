{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{                                                                           }
{           Licensed under the Apache License, Version 2.0 (the "License"); }
{           you may not use this file except in compliance with the License.}
{           You may obtain a copy of the License at                         }
{                                                                           }
{               http://www.apache.org/licenses/LICENSE-2.0                  }
{                                                                           }
{           Unless required by applicable law or agreed to in writing,      }
{           software distributed under the License is distributed on an     }
{           "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,    }
{           either express or implied. See the License for the specific     }
{           language governing permissions and limitations under the        }
{           License.                                                        }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  Front 2 §7 — AddDextCloud unified DI registration.                       }
{                                                                           }
{***************************************************************************}
unit Dext.Cloud.Extensions;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.TypInfo,
  Dext.DI.Interfaces,
  Dext.DI.Core,
  Dext.Cloud.Storage,
  Dext.Cloud.Queue,
  Dext.Cloud.Email,
  Dext.Cloud.DocumentDb,
  Dext.Cloud.Memory,
  Dext.Cloud.Storage.S3,
  Dext.Cloud.Storage.Azure,
  Dext.Cloud.Queue.Sqs,
  Dext.Cloud.Queue.ServiceBus,
  Dext.Cloud.Email.Ses,
  Dext.Cloud.Email.SendGrid,
  Dext.Cloud.DocumentDb.Cosmos;

type
  /// <summary>Which storage backend AddDextCloud should register.</summary>
  TDextCloudStorageKind = (cskNone, cskMemory, cskS3, cskMinIO, cskAzureBlob);
  /// <summary>Which queue backend AddDextCloud should register.</summary>
  TDextCloudQueueKind = (cqkNone, cqkMemory, cqkSqs, cqkServiceBus);
  /// <summary>Which email backend AddDextCloud should register.</summary>
  TDextCloudEmailKind = (cekNone, cekMemory, cekSes, cekSendGrid);
  /// <summary>Which document DB backend AddDextCloud should register.</summary>
  TDextCloudDocumentKind = (cdkNone, cdkMemory, cdkCosmos);

  /// <summary>
  ///   Unified cloud options. Prefer <see cref="TDextCloudOptions.Memory"/> for
  ///   local/unit paths; use MinIO/Aws/Azure helpers when credentials exist.
  /// </summary>
  TDextCloudOptions = record
    StorageKind: TDextCloudStorageKind;
    QueueKind: TDextCloudQueueKind;
    EmailKind: TDextCloudEmailKind;
    DocumentKind: TDextCloudDocumentKind;
    S3: TDextS3Config;
    AzureBlob: TDextAzureBlobConfig;
    Sqs: TDextSqsConfig;
    ServiceBus: TDextServiceBusConfig;
    Ses: TDextSesConfig;
    SendGrid: TDextSendGridConfig;
    Cosmos: TDextCosmosDbConfig;
    /// <summary>All four capabilities as in-memory doubles.</summary>
    class function Memory: TDextCloudOptions; static;
    /// <summary>MinIO path-style storage + memory queue/email/docs.</summary>
    class function MinIO(const AAccessKey, ASecretKey, AEndpoint: string;
      AUseSSL: Boolean = False): TDextCloudOptions; static;
    /// <summary>AWS S3 + SQS + SES; documents remain memory unless Cosmos set.</summary>
    class function Aws(const AAccessKey, ASecretKey, ARegion: string)
      : TDextCloudOptions; static;
    /// <summary>Azure Blob + Service Bus; email/docs memory unless configured.</summary>
    class function Azure(const AAccountName, AAccountKey: string)
      : TDextCloudOptions; static;
    /// <summary>
    ///   Parses profile strings: <c>memory</c>, <c>minio</c>, <c>aws</c>, <c>azure</c>.
    ///   Credentials come from options fields / env when using configurator overloads.
    /// </summary>
    class function FromProfile(const AProfile: string): TDextCloudOptions; static;
  end;

  TDextCloudOptionsProc = reference to procedure(var AOptions: TDextCloudOptions);

  /// <summary>
  ///   Facade resolving the providers registered by <c>AddDextCloud</c>.
  /// </summary>
  IDextCloud = interface
    ['{B3C8E201-9D4A-4F70-8C22-A1F0E9D7B601}']
    function GetStorage: IDextStorageProvider;
    function GetQueue: IDextQueueProvider;
    function GetEmail: IDextEmailProvider;
    function GetDocuments: IDextDocumentDbProvider;
    property Storage: IDextStorageProvider read GetStorage;
    property Queue: IDextQueueProvider read GetQueue;
    property Email: IDextEmailProvider read GetEmail;
    property Documents: IDextDocumentDbProvider read GetDocuments;
  end;

  /// <summary>Default <see cref="IDextCloud"/> holding registered providers.</summary>
  TDextCloudFacade = class(TInterfacedObject, IDextCloud)
  private
    FStorage: IDextStorageProvider;
    FQueue: IDextQueueProvider;
    FEmail: IDextEmailProvider;
    FDocuments: IDextDocumentDbProvider;
  public
    constructor Create(const AStorage: IDextStorageProvider;
      const AQueue: IDextQueueProvider; const AEmail: IDextEmailProvider;
      const ADocuments: IDextDocumentDbProvider);
    function GetStorage: IDextStorageProvider;
    function GetQueue: IDextQueueProvider;
    function GetEmail: IDextEmailProvider;
    function GetDocuments: IDextDocumentDbProvider;
  end;

  /// <summary>Service collection helpers for unified cloud DX.</summary>
  TDextCloudServiceExtensions = class
  public
    /// <summary>Registers memory doubles for all cloud capabilities.</summary>
    class function AddDextCloud(const AServices: IServiceCollection)
      : IServiceCollection; overload; static;
    /// <summary>Registers from a profile string (<c>memory</c>/<c>minio</c>/<c>aws</c>/<c>azure</c>).</summary>
    class function AddDextCloud(const AServices: IServiceCollection;
      const AProfile: string): IServiceCollection; overload; static;
    /// <summary>Registers from explicit options.</summary>
    class function AddDextCloud(const AServices: IServiceCollection;
      const AOptions: TDextCloudOptions): IServiceCollection; overload; static;
    /// <summary>Registers using a configurator callback.</summary>
    class function AddDextCloud(const AServices: IServiceCollection;
      AConfigure: TDextCloudOptionsProc): IServiceCollection; overload; static;
  end;

implementation

{ TDextCloudOptions }

class function TDextCloudOptions.Memory: TDextCloudOptions;
begin
  Result := Default(TDextCloudOptions);
  Result.StorageKind := cskMemory;
  Result.QueueKind := cqkMemory;
  Result.EmailKind := cekMemory;
  Result.DocumentKind := cdkMemory;
end;

class function TDextCloudOptions.MinIO(const AAccessKey, ASecretKey,
  AEndpoint: string; AUseSSL: Boolean): TDextCloudOptions;
begin
  Result := Memory;
  Result.StorageKind := cskMinIO;
  Result.S3 := TDextS3Config.ForMinIO(AAccessKey, ASecretKey, AEndpoint, AUseSSL);
end;

class function TDextCloudOptions.Aws(const AAccessKey, ASecretKey,
  ARegion: string): TDextCloudOptions;
begin
  Result := Memory;
  Result.StorageKind := cskS3;
  Result.QueueKind := cqkSqs;
  Result.EmailKind := cekSes;
  Result.S3 := TDextS3Config.ForAws(AAccessKey, ASecretKey, ARegion);
  Result.Sqs := TDextSqsConfig.ForAws(AAccessKey, ASecretKey, ARegion);
  Result.Ses := TDextSesConfig.ForAws(AAccessKey, ASecretKey, ARegion);
end;

class function TDextCloudOptions.Azure(const AAccountName,
  AAccountKey: string): TDextCloudOptions;
begin
  Result := Memory;
  Result.StorageKind := cskAzureBlob;
  Result.AzureBlob := TDextAzureBlobConfig.ForAzure(AAccountName, AAccountKey);
end;

class function TDextCloudOptions.FromProfile(const AProfile: string): TDextCloudOptions;
var
  Profile: string;
begin
  Profile := Trim(AProfile);
  if (Profile = '') or SameText(Profile, 'memory') or SameText(Profile, 'local') then
    Exit(Memory);
  if SameText(Profile, 'minio') then
  begin
    Result := MinIO(
      GetEnvironmentVariable('MINIO_ACCESS_KEY'),
      GetEnvironmentVariable('MINIO_SECRET_KEY'),
      GetEnvironmentVariable('MINIO_ENDPOINT'));
    if Result.S3.Endpoint = '' then
      Result.S3.Endpoint := 'localhost:9000';
    Exit;
  end;
  if SameText(Profile, 'aws') then
    Exit(Aws(
      GetEnvironmentVariable('AWS_ACCESS_KEY_ID'),
      GetEnvironmentVariable('AWS_SECRET_ACCESS_KEY'),
      GetEnvironmentVariable('AWS_DEFAULT_REGION')));
  if SameText(Profile, 'azure') then
    Exit(Azure(
      GetEnvironmentVariable('AZURE_STORAGE_ACCOUNT'),
      GetEnvironmentVariable('AZURE_STORAGE_KEY')));
  raise EArgumentException.CreateFmt(
    'Unknown cloud profile "%s". Use memory, minio, aws, or azure.', [AProfile]);
end;

{ TDextCloudFacade }

constructor TDextCloudFacade.Create(const AStorage: IDextStorageProvider;
  const AQueue: IDextQueueProvider; const AEmail: IDextEmailProvider;
  const ADocuments: IDextDocumentDbProvider);
begin
  inherited Create;
  FStorage := AStorage;
  FQueue := AQueue;
  FEmail := AEmail;
  FDocuments := ADocuments;
end;

function TDextCloudFacade.GetStorage: IDextStorageProvider;
begin
  Result := FStorage;
end;

function TDextCloudFacade.GetQueue: IDextQueueProvider;
begin
  Result := FQueue;
end;

function TDextCloudFacade.GetEmail: IDextEmailProvider;
begin
  Result := FEmail;
end;

function TDextCloudFacade.GetDocuments: IDextDocumentDbProvider;
begin
  Result := FDocuments;
end;

{ TDextCloudServiceExtensions }

class function TDextCloudServiceExtensions.AddDextCloud(
  const AServices: IServiceCollection): IServiceCollection;
begin
  Result := AddDextCloud(AServices, TDextCloudOptions.Memory);
end;

class function TDextCloudServiceExtensions.AddDextCloud(
  const AServices: IServiceCollection; const AProfile: string): IServiceCollection;
begin
  Result := AddDextCloud(AServices, TDextCloudOptions.FromProfile(AProfile));
end;

class function TDextCloudServiceExtensions.AddDextCloud(
  const AServices: IServiceCollection; AConfigure: TDextCloudOptionsProc)
  : IServiceCollection;
var
  Options: TDextCloudOptions;
begin
  Options := TDextCloudOptions.Memory;
  if Assigned(AConfigure) then
    AConfigure(Options);
  Result := AddDextCloud(AServices, Options);
end;

class function TDextCloudServiceExtensions.AddDextCloud(
  const AServices: IServiceCollection; const AOptions: TDextCloudOptions)
  : IServiceCollection;
var
  Services: TDextServices;
  S3Config: TDextS3Config;
  AzureConfig: TDextAzureBlobConfig;
  SqsConfig: TDextSqsConfig;
  SbConfig: TDextServiceBusConfig;
  SesConfig: TDextSesConfig;
  SgConfig: TDextSendGridConfig;
  CosmosConfig: TDextCosmosDbConfig;
begin
  if AServices = nil then
    raise EArgumentNilException.Create('AServices');

  Services := TDextServices.Create(AServices);

  case AOptions.StorageKind of
    cskS3, cskMinIO:
      begin
        S3Config := AOptions.S3;
        Services.AddSingleton<IDextStorageProvider, TDextS3StorageProvider>(
          function(Provider: IServiceProvider): TObject
          begin
            Result := TDextS3StorageProvider.Create(S3Config);
          end);
      end;
    cskAzureBlob:
      begin
        AzureConfig := AOptions.AzureBlob;
        Services.AddSingleton<IDextStorageProvider, TDextAzureBlobProvider>(
          function(Provider: IServiceProvider): TObject
          begin
            Result := TDextAzureBlobProvider.Create(AzureConfig);
          end);
      end;
    cskMemory:
      Services.AddSingleton<IDextStorageProvider, TMemoryStorageProvider>(
        function(Provider: IServiceProvider): TObject
        begin
          Result := TMemoryStorageProvider.Create;
        end);
  end;

  case AOptions.QueueKind of
    cqkSqs:
      begin
        SqsConfig := AOptions.Sqs;
        Services.AddSingleton<IDextQueueProvider, TDextSqsQueueProvider>(
          function(Provider: IServiceProvider): TObject
          begin
            Result := TDextSqsQueueProvider.Create(SqsConfig);
          end);
      end;
    cqkServiceBus:
      begin
        SbConfig := AOptions.ServiceBus;
        Services.AddSingleton<IDextQueueProvider, TDextServiceBusQueueProvider>(
          function(Provider: IServiceProvider): TObject
          begin
            Result := TDextServiceBusQueueProvider.Create(SbConfig);
          end);
      end;
    cqkMemory:
      Services.AddSingleton<IDextQueueProvider, TMemoryQueueProvider>(
        function(Provider: IServiceProvider): TObject
        begin
          Result := TMemoryQueueProvider.Create;
        end);
  end;

  case AOptions.EmailKind of
    cekSes:
      begin
        SesConfig := AOptions.Ses;
        Services.AddSingleton<IDextEmailProvider, TDextSesEmailProvider>(
          function(Provider: IServiceProvider): TObject
          begin
            Result := TDextSesEmailProvider.Create(SesConfig);
          end);
      end;
    cekSendGrid:
      begin
        SgConfig := AOptions.SendGrid;
        Services.AddSingleton<IDextEmailProvider, TDextSendGridEmailProvider>(
          function(Provider: IServiceProvider): TObject
          begin
            Result := TDextSendGridEmailProvider.Create(SgConfig);
          end);
      end;
    cekMemory:
      Services.AddSingleton<IDextEmailProvider, TMemoryEmailProvider>(
        function(Provider: IServiceProvider): TObject
        begin
          Result := TMemoryEmailProvider.Create;
        end);
  end;

  case AOptions.DocumentKind of
    cdkCosmos:
      begin
        CosmosConfig := AOptions.Cosmos;
        Services.AddSingleton<IDextDocumentDbProvider, TDextCosmosDbProvider>(
          function(Provider: IServiceProvider): TObject
          begin
            Result := TDextCosmosDbProvider.Create(CosmosConfig);
          end);
      end;
    cdkMemory:
      Services.AddSingleton<IDextDocumentDbProvider, TMemoryDocumentDbProvider>(
        function(Provider: IServiceProvider): TObject
        begin
          Result := TMemoryDocumentDbProvider.Create;
        end);
  end;

  Services.AddSingleton<IDextCloud, TDextCloudFacade>(
    function(Provider: IServiceProvider): TObject
    begin
      Result := TDextCloudFacade.Create(
        TDextServices.GetService<IDextStorageProvider>(Provider),
        TDextServices.GetService<IDextQueueProvider>(Provider),
        TDextServices.GetService<IDextEmailProvider>(Provider),
        TDextServices.GetService<IDextDocumentDbProvider>(Provider));
    end);

  Result := AServices;
end;

end.
