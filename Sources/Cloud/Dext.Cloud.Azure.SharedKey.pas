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
{           software distributed under the License is distributed on an     }
{           "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,    }
{           either express or implied. See the License for the specific     }
{           language governing permissions and limitations under the        }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{  S53 — Azure Storage Shared Key signing and service SAS.                  }
{                                                                           }
{***************************************************************************}
unit Dext.Cloud.Azure.SharedKey;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes;

type
  /// <summary>Inputs for Azure Shared Key authorization.</summary>
  TAzureSharedKeyRequest = record
    /// <summary>HTTP verb (GET, PUT, DELETE, HEAD, …).</summary>
    Method: string;
    /// <summary>Content-Length as string (empty or 0 when none).</summary>
    ContentLength: string;
    /// <summary>Content-Type header value.</summary>
    ContentType: string;
    /// <summary>Canonicalized x-ms-* headers already sorted (name:value\n…).</summary>
    CanonicalizedHeaders: string;
    /// <summary>Canonicalized resource (/account/container/blob\ncomp:list…).</summary>
    CanonicalizedResource: string;
  end;

  /// <summary>Static helpers for Azure Blob Shared Key and SAS.</summary>
  TDextAzureSharedKey = class
  public
    /// <summary>Decodes a Base64 account key to raw bytes.</summary>
    class function DecodeAccountKey(const AAccountKeyBase64: string): TBytes; static;
    /// <summary>HMAC-SHA256 of UTF-8 string-to-sign, returned as Base64.</summary>
    class function SignStringToSign(const AAccountKeyBase64, AStringToSign: string): string; static;
    /// <summary>Builds the Shared Key string-to-sign (Blob/Queue/File style).</summary>
    class function BuildStringToSign(const ARequest: TAzureSharedKeyRequest): string; static;
    /// <summary>Authorization header value: SharedKey {account}:{signature}.</summary>
    class function AuthorizationHeader(const AAccountName, AAccountKeyBase64,
      AStringToSign: string): string; static;
    /// <summary>
    ///   Builds a service SAS query string for a blob (read-only by default).
    ///   Returns the query without leading '?'.
    /// </summary>
    class function BuildBlobReadSas(
      const AAccountName, AAccountKeyBase64, AContainer, ABlob: string;
      AExpiryUtc: TDateTime;
      const APermissions: string = 'r';
      const AApiVersion: string = '2020-10-02'): string; static;
    /// <summary>Formats UTC as yyyy-mm-ddThh:nn:ssZ.</summary>
    class function FormatIso8601Utc(const AUtc: TDateTime): string; static;
  end;

implementation

uses
  System.DateUtils,
  System.NetEncoding,
  System.Hash;

class function TDextAzureSharedKey.DecodeAccountKey(const AAccountKeyBase64: string): TBytes;
begin
  Result := TNetEncoding.Base64.DecodeStringToBytes(AAccountKeyBase64);
end;

class function TDextAzureSharedKey.SignStringToSign(const AAccountKeyBase64,
  AStringToSign: string): string;
var
  KeyBytes: TBytes;
  DataBytes: TBytes;
  Mac: TBytes;
begin
  KeyBytes := DecodeAccountKey(AAccountKeyBase64);
  DataBytes := TEncoding.UTF8.GetBytes(AStringToSign);
  Mac := THashSHA2.GetHMACAsBytes(DataBytes, KeyBytes, SHA256);
  Result := TNetEncoding.Base64.EncodeBytesToString(Mac);
end;

class function TDextAzureSharedKey.BuildStringToSign(const ARequest: TAzureSharedKeyRequest): string;
begin
  // Verb + Content-Encoding + Content-Language + Content-Length + Content-MD5 +
  // Content-Type + Date + If-Modified-Since + If-Match + If-None-Match +
  // If-Unmodified-Since + Range + CanonicalizedHeaders + CanonicalizedResource
  Result :=
    ARequest.Method + #10 +
    '' + #10 + // Content-Encoding
    '' + #10 + // Content-Language
    ARequest.ContentLength + #10 +
    '' + #10 + // Content-MD5
    ARequest.ContentType + #10 +
    '' + #10 + // Date (empty when using x-ms-date)
    '' + #10 + // If-Modified-Since
    '' + #10 + // If-Match
    '' + #10 + // If-None-Match
    '' + #10 + // If-Unmodified-Since
    '' + #10 + // Range
    ARequest.CanonicalizedHeaders +
    ARequest.CanonicalizedResource;
end;

class function TDextAzureSharedKey.AuthorizationHeader(const AAccountName,
  AAccountKeyBase64, AStringToSign: string): string;
begin
  Result := Format('SharedKey %s:%s',
    [AAccountName, SignStringToSign(AAccountKeyBase64, AStringToSign)]);
end;

class function TDextAzureSharedKey.FormatIso8601Utc(const AUtc: TDateTime): string;
begin
  Result := FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss"Z"', AUtc);
end;

class function TDextAzureSharedKey.BuildBlobReadSas(
  const AAccountName, AAccountKeyBase64, AContainer, ABlob: string;
  AExpiryUtc: TDateTime;
  const APermissions, AApiVersion: string): string;
var
  SignedResource: string;
  SignedExpiry: string;
  StringToSign: string;
  Signature: string;
  CanonicalResource: string;
begin
  SignedResource := 'b';
  SignedExpiry := FormatIso8601Utc(AExpiryUtc);
  CanonicalResource := '/' + AAccountName + '/' + AContainer + '/' + ABlob;

  // Service SAS string-to-sign (API version >= 2015-04-05 / blob)
  StringToSign :=
    APermissions + #10 +
    '' + #10 + // signedstart
    SignedExpiry + #10 +
    CanonicalResource + #10 +
    '' + #10 + // signedidentifier
    '' + #10 + // signedIP
    '' + #10 + // signedProtocol
    AApiVersion + #10 +
    SignedResource + #10 +
    '' + #10 + // signedSnapshotTime
    '' + #10 + // rscc
    '' + #10 + // rscd
    '' + #10 + // rsce
    '' + #10 + // rscl
    '';        // rsct

  Signature := SignStringToSign(AAccountKeyBase64, StringToSign);
  Result :=
    'sv=' + TNetEncoding.URL.Encode(AApiVersion) +
    '&spr=https,http' +
    '&se=' + TNetEncoding.URL.Encode(SignedExpiry) +
    '&sr=' + SignedResource +
    '&sp=' + APermissions +
    '&sig=' + TNetEncoding.URL.Encode(Signature);
end;

end.
