{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{           Licensed under the Apache License, Version 2.0 (the "License"); }
{           you may not use this file except in compliance with the License.}
{           You may obtain a copy of the License at                         }
{                                                                           }
{               http://www.apache.org/licenses/LICENSE-2.0                  }
{                                                                           }
{           Unless required by applicable law or agreed to in writing,      }
{           software distributed under the LICENSE is distributed on an     }
{           "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,    }
{           either express or implied. See the License for the specific     }
{           language governing permissions and limitations under the        }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{  S53 — DI helpers: storage + SQS.                                         }
{                                                                           }
{***************************************************************************}
unit Dext.Cloud.Storage.Extensions;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.DI.Interfaces,
  Dext.Cloud.Storage,
  Dext.Cloud.Storage.S3,
  Dext.Cloud.Storage.Azure,
  Dext.Cloud.Queue,
  Dext.Cloud.Queue.Sqs;

type
  /// <summary>Mutating configurator — record must be var so field writes stick.</summary>
  TDextS3ConfigProc = reference to procedure(var AConfig: TDextS3Config);
  /// <summary>Mutating configurator for Azure Blob.</summary>
  TDextAzureBlobConfigProc = reference to procedure(var AConfig: TDextAzureBlobConfig);
  /// <summary>Mutating configurator for SQS.</summary>
  TDextSqsConfigProc = reference to procedure(var AConfig: TDextSqsConfig);

  /// <summary>Registers cloud storage and queue providers.</summary>
  TDextCloudStorageServicesHelper = record helper for TDextServices
    /// <summary>Registers an S3-compatible storage provider as singleton IDextStorageProvider.</summary>
    function AddS3Storage(const AConfig: TDextS3Config): TDextServices; overload;
    /// <summary>Registers S3 storage using a configurator callback.</summary>
    function AddS3Storage(AConfigure: TDextS3ConfigProc): TDextServices; overload;
    /// <summary>AWS convenience: virtual-hosted S3 in the given region.</summary>
    function UseS3(const AAccessKey, ASecretKey, ARegion: string): TDextServices;
    /// <summary>MinIO / path-style convenience.</summary>
    function UseMinIO(const AAccessKey, ASecretKey, AEndpoint: string;
      AUseSSL: Boolean = False): TDextServices;
    /// <summary>Registers Azure Blob as singleton IDextStorageProvider.</summary>
    function AddAzureBlobStorage(const AConfig: TDextAzureBlobConfig): TDextServices; overload;
    /// <summary>Registers Azure Blob using a configurator callback.</summary>
    function AddAzureBlobStorage(AConfigure: TDextAzureBlobConfigProc): TDextServices; overload;
    /// <summary>Azure public cloud convenience.</summary>
    function UseAzureBlob(const AAccountName, AAccountKey: string): TDextServices;
    /// <summary>Registers AWS SQS as singleton IDextQueueProvider.</summary>
    function AddSqsQueue(const AConfig: TDextSqsConfig): TDextServices; overload;
    /// <summary>Registers SQS using a configurator callback.</summary>
    function AddSqsQueue(AConfigure: TDextSqsConfigProc): TDextServices; overload;
    /// <summary>AWS SQS convenience.</summary>
    function UseSqs(const AAccessKey, ASecretKey, ARegion: string): TDextServices;
  end;

implementation

function TDextCloudStorageServicesHelper.AddS3Storage(const AConfig: TDextS3Config): TDextServices;
var
  Config: TDextS3Config;
begin
  Config := AConfig;
  Result := AddSingleton<IDextStorageProvider, TDextS3StorageProvider>(
    function(Provider: IServiceProvider): TObject
    begin
      Result := TDextS3StorageProvider.Create(Config);
    end);
end;

function TDextCloudStorageServicesHelper.AddS3Storage(AConfigure: TDextS3ConfigProc): TDextServices;
var
  Config: TDextS3Config;
begin
  Config := TDextS3Config.Default;
  if Assigned(AConfigure) then
    AConfigure(Config);
  Result := AddS3Storage(Config);
end;

function TDextCloudStorageServicesHelper.UseS3(const AAccessKey, ASecretKey, ARegion: string): TDextServices;
begin
  Result := AddS3Storage(TDextS3Config.ForAws(AAccessKey, ASecretKey, ARegion));
end;

function TDextCloudStorageServicesHelper.UseMinIO(const AAccessKey, ASecretKey, AEndpoint: string;
  AUseSSL: Boolean): TDextServices;
begin
  Result := AddS3Storage(TDextS3Config.ForMinIO(AAccessKey, ASecretKey, AEndpoint, AUseSSL));
end;

function TDextCloudStorageServicesHelper.AddAzureBlobStorage(
  const AConfig: TDextAzureBlobConfig): TDextServices;
var
  Config: TDextAzureBlobConfig;
begin
  Config := AConfig;
  Result := AddSingleton<IDextStorageProvider, TDextAzureBlobProvider>(
    function(Provider: IServiceProvider): TObject
    begin
      Result := TDextAzureBlobProvider.Create(Config);
    end);
end;

function TDextCloudStorageServicesHelper.AddAzureBlobStorage(
  AConfigure: TDextAzureBlobConfigProc): TDextServices;
var
  Config: TDextAzureBlobConfig;
begin
  Config := TDextAzureBlobConfig.Default;
  if Assigned(AConfigure) then
    AConfigure(Config);
  Result := AddAzureBlobStorage(Config);
end;

function TDextCloudStorageServicesHelper.UseAzureBlob(const AAccountName,
  AAccountKey: string): TDextServices;
begin
  Result := AddAzureBlobStorage(TDextAzureBlobConfig.ForAzure(AAccountName, AAccountKey));
end;

function TDextCloudStorageServicesHelper.AddSqsQueue(
  const AConfig: TDextSqsConfig): TDextServices;
var
  Config: TDextSqsConfig;
begin
  Config := AConfig;
  Result := AddSingleton<IDextQueueProvider, TDextSqsQueueProvider>(
    function(Provider: IServiceProvider): TObject
    begin
      Result := TDextSqsQueueProvider.Create(Config);
    end);
end;

function TDextCloudStorageServicesHelper.AddSqsQueue(
  AConfigure: TDextSqsConfigProc): TDextServices;
var
  Config: TDextSqsConfig;
begin
  Config := TDextSqsConfig.Default;
  if Assigned(AConfigure) then
    AConfigure(Config);
  Result := AddSqsQueue(Config);
end;

function TDextCloudStorageServicesHelper.UseSqs(const AAccessKey, ASecretKey,
  ARegion: string): TDextServices;
begin
  Result := AddSqsQueue(TDextSqsConfig.ForAws(AAccessKey, ASecretKey, ARegion));
end;

end.
