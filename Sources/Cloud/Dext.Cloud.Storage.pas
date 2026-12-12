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
{  S53 — Unified cloud object storage contracts.                            }
{                                                                           }
{***************************************************************************}
unit Dext.Cloud.Storage;

{$I Dext.inc}

interface

uses
  System.Classes,
  System.SysUtils,
  Dext.Threading.Async;

type
  /// <summary>Metadata for an object listed from a bucket.</summary>
  TDextStorageObject = record
    /// <summary>Object key (path) inside the bucket.</summary>
    Key: string;
    /// <summary>Size in bytes.</summary>
    Size: Int64;
    /// <summary>Last modification time (UTC when provided by the service).</summary>
    LastModified: TDateTime;
    /// <summary>Content-Type when known (often empty on list).</summary>
    ContentType: string;
    /// <summary>Entity tag from the store.</summary>
    ETag: string;
  end;

  /// <summary>
  ///   Vendor-neutral object storage surface (S3-compatible now; Azure Blob later).
  ///   Async methods return Dext <c>TAsyncBuilder&lt;T&gt;</c> (Await / Start / ThenBy).
  /// </summary>
  IDextStorageProvider = interface
    ['{F6253457-3B2D-4E90-95B7-1BE526EAF3D1}']
    /// <summary>Uploads a stream to bucket/key.</summary>
    function UploadAsync(
      const ABucket, AKey: string;
      Stream: TStream;
      const AContentType: string = ''
    ): TAsyncBuilder<Boolean>;

    /// <summary>Downloads object body into the target stream.</summary>
    function DownloadAsync(
      const ABucket, AKey: string;
      Stream: TStream
    ): TAsyncBuilder<Boolean>;

    /// <summary>Deletes an object.</summary>
    function DeleteAsync(
      const ABucket, AKey: string
    ): TAsyncBuilder<Boolean>;

    /// <summary>Lists objects under an optional prefix (ListObjectsV2).</summary>
    function ListObjectsAsync(
      const ABucket: string;
      const APrefix: string = ''
    ): TAsyncBuilder<TArray<TDextStorageObject>>;

    /// <summary>Returns a time-limited GET URL (SigV4 query auth for S3).</summary>
    function GetPresignedUrl(
      const ABucket, AKey: string;
      ExpiryMinutes: Integer
    ): string;
  end;

  /// <summary>Configuration for S3-compatible endpoints (AWS, MinIO, Spaces, Linode, R2, OCI).</summary>
  TDextS3Config = record
    /// <summary>Access key id.</summary>
    AccessKey: string;
    /// <summary>Secret access key.</summary>
    SecretKey: string;
    /// <summary>Region (default us-east-1).</summary>
    Region: string;
    /// <summary>Custom endpoint host or URL (e.g. s3.us-east-1.amazonaws.com, localhost:9000).</summary>
    Endpoint: string;
    /// <summary>True = path-style (/bucket/key); False = virtual-hosted (bucket.host/key).</summary>
    UsePathStyle: Boolean;
    /// <summary>Use HTTPS when True.</summary>
    UseSSL: Boolean;
    /// <summary>
    ///   Seekable uploads at or above this size use multipart (default 8 MiB).
    ///   Set to 0 to force single PUT.
    /// </summary>
    MultipartThresholdBytes: Int64;
    /// <summary>Part size for multipart uploads (default 8 MiB; AWS minimum is 5 MiB except last part).</summary>
    MultipartPartSizeBytes: Int64;
    /// <summary>Returns a config with region us-east-1, SSL on, virtual-hosted, multipart at 8 MiB.</summary>
    class function Default: TDextS3Config; static;
    /// <summary>AWS S3 virtual-hosted defaults for the given region.</summary>
    class function ForAws(const AAccessKey, ASecretKey, ARegion: string): TDextS3Config; static;
    /// <summary>MinIO / path-style endpoint helper.</summary>
    class function ForMinIO(const AAccessKey, ASecretKey, AEndpoint: string;
      AUseSSL: Boolean = False): TDextS3Config; static;
  end;

  /// <summary>Configuration for Azure Blob Storage (Shared Key + SAS).</summary>
  TDextAzureBlobConfig = record
    /// <summary>Storage account name.</summary>
    AccountName: string;
    /// <summary>Account key (Base64).</summary>
    AccountKey: string;
    /// <summary>Custom endpoint host (empty = {account}.blob.core.windows.net). Azurite: 127.0.0.1:10000.</summary>
    Endpoint: string;
    /// <summary>Use HTTPS when True.</summary>
    UseSSL: Boolean;
    /// <summary>x-ms-version header value.</summary>
    ApiVersion: string;
    /// <summary>
    ///   Seekable uploads at or above this size use Put Block / Put Block List
    ///   (default 8 MiB). Set to 0 to force single PUT.
    /// </summary>
    MultipartThresholdBytes: Int64;
    /// <summary>Block size for staged uploads (default 8 MiB).</summary>
    MultipartPartSizeBytes: Int64;
    /// <summary>Azure public cloud defaults.</summary>
    class function Default: TDextAzureBlobConfig; static;
    /// <summary>Account on blob.core.windows.net.</summary>
    class function ForAzure(const AAccountName, AAccountKey: string): TDextAzureBlobConfig; static;
    /// <summary>Local Azurite defaults (HTTP, path-style account on host).</summary>
    class function ForAzurite(const AAccountName: string = 'devstoreaccount1';
      const AAccountKey: string = ''; const AEndpoint: string = '127.0.0.1:10000'): TDextAzureBlobConfig; static;
  end;

  /// <summary>Raised for configuration or S3 HTTP failures.</summary>
  EDextStorageException = class(Exception);

implementation

class function TDextS3Config.Default: TDextS3Config;
begin
  Result.AccessKey := '';
  Result.SecretKey := '';
  Result.Region := 'us-east-1';
  Result.Endpoint := '';
  Result.UsePathStyle := False;
  Result.UseSSL := True;
  Result.MultipartThresholdBytes := 8 * 1024 * 1024;
  Result.MultipartPartSizeBytes := 8 * 1024 * 1024;
end;

class function TDextS3Config.ForAws(const AAccessKey, ASecretKey, ARegion: string): TDextS3Config;
begin
  Result := Default;
  Result.AccessKey := AAccessKey;
  Result.SecretKey := ASecretKey;
  Result.Region := ARegion;
  Result.Endpoint := Format('s3.%s.amazonaws.com', [ARegion]);
  Result.UsePathStyle := False;
  Result.UseSSL := True;
end;

class function TDextS3Config.ForMinIO(const AAccessKey, ASecretKey, AEndpoint: string;
  AUseSSL: Boolean): TDextS3Config;
begin
  Result := Default;
  Result.AccessKey := AAccessKey;
  Result.SecretKey := ASecretKey;
  Result.Region := 'us-east-1';
  Result.Endpoint := AEndpoint;
  Result.UsePathStyle := True;
  Result.UseSSL := AUseSSL;
end;

const
  // Well-known Azurite account key (public test key, not a secret).
  CAzuriteAccountKey =
    'Eby8vdM02xNOcqFlqUwJPLlmEtlCDXJ1OUzFT50uSRZ6IFsuFq2UVErCz4I6tq/K1SZFPTOtr/KBHBeksoGMGw==';

class function TDextAzureBlobConfig.Default: TDextAzureBlobConfig;
begin
  Result.AccountName := '';
  Result.AccountKey := '';
  Result.Endpoint := '';
  Result.UseSSL := True;
  Result.ApiVersion := '2020-10-02';
  Result.MultipartThresholdBytes := 8 * 1024 * 1024;
  Result.MultipartPartSizeBytes := 8 * 1024 * 1024;
end;

class function TDextAzureBlobConfig.ForAzure(const AAccountName, AAccountKey: string): TDextAzureBlobConfig;
begin
  Result := Default;
  Result.AccountName := AAccountName;
  Result.AccountKey := AAccountKey;
  Result.Endpoint := Format('%s.blob.core.windows.net', [AAccountName]);
  Result.UseSSL := True;
end;

class function TDextAzureBlobConfig.ForAzurite(const AAccountName, AAccountKey, AEndpoint: string): TDextAzureBlobConfig;
begin
  Result := Default;
  Result.AccountName := AAccountName;
  if AAccountKey <> '' then
    Result.AccountKey := AAccountKey
  else
    Result.AccountKey := CAzuriteAccountKey;
  Result.Endpoint := AEndpoint;
  Result.UseSSL := False;
end;

end.
