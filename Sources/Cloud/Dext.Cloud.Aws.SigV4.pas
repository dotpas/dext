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
{  S53 — AWS Signature Version 4 (SigV4) for S3-compatible HTTP APIs.       }
{                                                                           }
{***************************************************************************}
unit Dext.Cloud.Aws.SigV4;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Collections,
  Dext.Collections.Dict;

type
  /// <summary>Inputs for building a SigV4 Authorization header or query auth.</summary>
  TSigV4Request = record
    /// <summary>HTTP method (GET, PUT, DELETE, …).</summary>
    Method: string;
    /// <summary>Canonical URI path beginning with / (AWS-encoded).</summary>
    CanonicalUri: string;
    /// <summary>Raw query string without leading ?, already encoded.</summary>
    CanonicalQueryString: string;
    /// <summary>Host header value (bucket.endpoint or endpoint).</summary>
    Host: string;
    /// <summary>AWS region (e.g. us-east-1).</summary>
    Region: string;
    /// <summary>Service name (s3).</summary>
    Service: string;
    /// <summary>Access key id.</summary>
    AccessKey: string;
    /// <summary>Secret access key.</summary>
    SecretKey: string;
    /// <summary>UTC instant used for x-amz-date / credential scope.</summary>
    RequestTimeUtc: TDateTime;
    /// <summary>Lowercase hex SHA-256 of the payload, or empty for EMPTY_SHA256.</summary>
    PayloadHashHex: string;
    /// <summary>Extra signed headers (lowercase recommended). Host and x-amz-* added by signer.</summary>
    ExtraHeaders: IDictionary<string, string>;
  end;

  /// <summary>Result of signing a request for the Authorization header style.</summary>
  TSigV4SignResult = record
    /// <summary>Full Authorization header value.</summary>
    Authorization: string;
    /// <summary>x-amz-date value (yyyyMMddTHHmmssZ).</summary>
    AmzDate: string;
    /// <summary>Date stamp (yyyyMMdd).</summary>
    DateStamp: string;
    /// <summary>Payload hash hex used in the canonical request.</summary>
    PayloadHashHex: string;
    /// <summary>Headers that must be sent (includes Authorization). Interface-owned.</summary>
    Headers: IDictionary<string, string>;
    /// <summary>Canonical request string (debug / tests).</summary>
    CanonicalRequest: string;
    /// <summary>String to sign (debug / tests).</summary>
    StringToSign: string;
    /// <summary>Hex signature.</summary>
    Signature: string;
  end;

  /// <summary>Static helpers for AWS Signature Version 4.</summary>
  TDextAwsSigV4 = class
  public
    /// <summary>SHA-256 of an empty payload (AWS constant).</summary>
    class function EmptyPayloadHash: string; static;
    /// <summary>SHA-256 hex of a byte buffer.</summary>
    class function HashPayloadHex(const ABytes: TBytes): string; static;
    /// <summary>SHA-256 hex of a stream without keeping the whole body in one allocation when possible.</summary>
    class function HashStreamHex(AStream: TStream): string; static;
    /// <summary>AWS SigV4 URI encode (unreserved: A-Z a-z 0-9 - . _ ~).</summary>
    class function UriEncode(const AValue: string; AEncodeSlash: Boolean = True): string; static;
    /// <summary>Encodes each path segment, preserving slash separators.</summary>
    class function EncodePath(const APath: string): string; static;
    /// <summary>Formats UTC as yyyyMMddTHHmmssZ.</summary>
    class function FormatAmzDate(const AUtc: TDateTime): string; static;
    /// <summary>Formats UTC as yyyyMMdd.</summary>
    class function FormatDateStamp(const AUtc: TDateTime): string; static;
    /// <summary>Signs for Authorization header (typical PUT/GET/DELETE).</summary>
    class function Sign(const ARequest: TSigV4Request): TSigV4SignResult; static;
    /// <summary>Builds a presigned URL (query-string auth).</summary>
    class function PresignUrl(
      const ASchemeHost: string;
      const ACanonicalUri: string;
      const AHost: string;
      const AAccessKey, ASecretKey, ARegion, AService: string;
      AExpirySeconds: Integer;
      const AUtc: TDateTime;
      const AMethod: string = 'GET'
    ): string; static;
  end;

implementation

uses
  System.Hash;

const
  EMPTY_SHA256 =
    'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';
  HASH_CHUNK = 8192;

function BytesToHexLower(const ABytes: TBytes): string;
const
  Hex: array[0..15] of Char = ('0','1','2','3','4','5','6','7','8','9','a','b','c','d','e','f');
var
  i: Integer;
begin
  SetLength(Result, Length(ABytes) * 2);
  for i := 0 to High(ABytes) do
  begin
    Result[i * 2 + 1] := Hex[ABytes[i] shr 4];
    Result[i * 2 + 2] := Hex[ABytes[i] and $0F];
  end;
end;

function HmacSha256(const AKey, AData: TBytes): TBytes;
begin
  Result := THashSHA2.GetHMACAsBytes(AData, AKey, SHA256);
end;

function HmacSha256StrKey(const AKey: string; const AData: TBytes): TBytes;
begin
  Result := HmacSha256(TEncoding.UTF8.GetBytes(AKey), AData);
end;

function Sha256Hex(const AData: TBytes): string;
var
  Hash: THashSHA2;
begin
  Hash := THashSHA2.Create;
  if Length(AData) > 0 then
    Hash.Update(AData);
  Result := BytesToHexLower(Hash.HashAsBytes);
end;

function BuildSigningKey(const ASecret, ADateStamp, ARegion, AService: string): TBytes;
var
  KDate: TBytes;
  KRegion: TBytes;
  KService: TBytes;
begin
  KDate := HmacSha256StrKey('AWS4' + ASecret, TEncoding.UTF8.GetBytes(ADateStamp));
  KRegion := HmacSha256(KDate, TEncoding.UTF8.GetBytes(ARegion));
  KService := HmacSha256(KRegion, TEncoding.UTF8.GetBytes(AService));
  Result := HmacSha256(KService, TEncoding.UTF8.GetBytes('aws4_request'));
end;

class function TDextAwsSigV4.EmptyPayloadHash: string;
begin
  Result := EMPTY_SHA256;
end;

class function TDextAwsSigV4.HashPayloadHex(const ABytes: TBytes): string;
begin
  if Length(ABytes) = 0 then
    Exit(EMPTY_SHA256);
  Result := Sha256Hex(ABytes);
end;

class function TDextAwsSigV4.HashStreamHex(AStream: TStream): string;
var
  Hash: THashSHA2;
  Buf: TBytes;
  SavedPos: Int64;
  ReadCount: Integer;
begin
  if (AStream = nil) or (AStream.Size = 0) then
    Exit(EMPTY_SHA256);

  Hash := THashSHA2.Create;
  SetLength(Buf, HASH_CHUNK);
  SavedPos := AStream.Position;
  try
    AStream.Position := 0;
    repeat
      ReadCount := AStream.Read(Buf[0], HASH_CHUNK);
      if ReadCount > 0 then
        Hash.Update(Buf, ReadCount);
    until ReadCount = 0;
    Result := BytesToHexLower(Hash.HashAsBytes);
  finally
    AStream.Position := SavedPos;
  end;
end;

class function TDextAwsSigV4.UriEncode(const AValue: string; AEncodeSlash: Boolean): string;
var
  Utf8: TBytes;
  Builder: TStringBuilder;
  i: Integer;
  C: Byte;
begin
  Utf8 := TEncoding.UTF8.GetBytes(AValue);
  Builder := TStringBuilder.Create(Length(Utf8) * 3);
  try
    for i := 0 to High(Utf8) do
    begin
      C := Utf8[i];
      if ((C >= Ord('A')) and (C <= Ord('Z'))) or
         ((C >= Ord('a')) and (C <= Ord('z'))) or
         ((C >= Ord('0')) and (C <= Ord('9'))) or
         (C = Ord('-')) or (C = Ord('.')) or (C = Ord('_')) or (C = Ord('~')) or
         ((C = Ord('/')) and not AEncodeSlash) then
        Builder.Append(Chr(C))
      else
        Builder.Append('%').Append(IntToHex(C, 2));
    end;
    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
end;

class function TDextAwsSigV4.EncodePath(const APath: string): string;
var
  Parts: TArray<string>;
  Builder: TStringBuilder;
  Path: string;
  i: Integer;
begin
  Path := APath;
  if Path = '' then
    Exit('/');
  if not Path.StartsWith('/') then
    Path := '/' + Path;
  if Path = '/' then
    Exit('/');

  Parts := Path.Substring(1).Split(['/']);
  Builder := TStringBuilder.Create(Length(Path) * 2);
  try
    for i := 0 to High(Parts) do
      Builder.Append('/').Append(UriEncode(Parts[i], True));
    Result := Builder.ToString;
    if Result = '' then
      Result := '/';
  finally
    Builder.Free;
  end;
end;

class function TDextAwsSigV4.FormatAmzDate(const AUtc: TDateTime): string;
begin
  Result := FormatDateTime('yyyymmdd"T"hhnnss"Z"', AUtc);
end;

class function TDextAwsSigV4.FormatDateStamp(const AUtc: TDateTime): string;
begin
  Result := FormatDateTime('yyyymmdd', AUtc);
end;

class function TDextAwsSigV4.Sign(const ARequest: TSigV4Request): TSigV4SignResult;
var
  AmzDate: string;
  DateStamp: string;
  PayloadHash: string;
  HeadersLower: IDictionary<string, string>;
  HeaderNames: IList<string>;
  Pair: TPair<string, string>;
  CanonicalHeaders: string;
  SignedHeaders: string;
  CanonicalRequest: string;
  CredentialScope: string;
  StringToSign: string;
  SigningKey: TBytes;
  Signature: string;
  Name: string;
  i: Integer;
  BuilderCanon: TStringBuilder;
  BuilderSigned: TStringBuilder;
begin
  AmzDate := FormatAmzDate(ARequest.RequestTimeUtc);
  DateStamp := FormatDateStamp(ARequest.RequestTimeUtc);
  if ARequest.PayloadHashHex <> '' then
    PayloadHash := LowerCase(ARequest.PayloadHashHex)
  else
    PayloadHash := EMPTY_SHA256;

  HeadersLower := TCollections.CreateDictionary<string, string>;
  HeaderNames := TCollections.CreateList<string>;
  Result.Headers := TCollections.CreateDictionary<string, string>;

  HeadersLower.AddOrSetValue('host', ARequest.Host);
  HeadersLower.AddOrSetValue('x-amz-date', AmzDate);
  HeadersLower.AddOrSetValue('x-amz-content-sha256', PayloadHash);
  if ARequest.ExtraHeaders <> nil then
    for Pair in ARequest.ExtraHeaders do
      HeadersLower.AddOrSetValue(LowerCase(Pair.Key), Pair.Value);

  for Pair in HeadersLower do
    HeaderNames.Add(Pair.Key);
  HeaderNames.Sort;

  BuilderCanon := TStringBuilder.Create;
  BuilderSigned := TStringBuilder.Create;
  try
    for i := 0 to HeaderNames.Count - 1 do
    begin
      Name := HeaderNames[i];
      BuilderCanon.Append(Name).Append(':').Append(Trim(HeadersLower[Name])).Append(#10);
      if BuilderSigned.Length > 0 then
        BuilderSigned.Append(';');
      BuilderSigned.Append(Name);
    end;
    CanonicalHeaders := BuilderCanon.ToString;
    SignedHeaders := BuilderSigned.ToString;
  finally
    BuilderCanon.Free;
    BuilderSigned.Free;
  end;

  CanonicalRequest :=
    UpperCase(ARequest.Method) + #10 +
    ARequest.CanonicalUri + #10 +
    ARequest.CanonicalQueryString + #10 +
    CanonicalHeaders + #10 +
    SignedHeaders + #10 +
    PayloadHash;

  CredentialScope := DateStamp + '/' + ARequest.Region + '/' + ARequest.Service + '/aws4_request';
  StringToSign :=
    'AWS4-HMAC-SHA256' + #10 +
    AmzDate + #10 +
    CredentialScope + #10 +
    Sha256Hex(TEncoding.UTF8.GetBytes(CanonicalRequest));

  SigningKey := BuildSigningKey(ARequest.SecretKey, DateStamp, ARequest.Region, ARequest.Service);
  Signature := BytesToHexLower(HmacSha256(SigningKey, TEncoding.UTF8.GetBytes(StringToSign)));

  Result.Authorization :=
    'AWS4-HMAC-SHA256 Credential=' + ARequest.AccessKey + '/' + CredentialScope +
    ', SignedHeaders=' + SignedHeaders +
    ', Signature=' + Signature;
  Result.AmzDate := AmzDate;
  Result.DateStamp := DateStamp;
  Result.PayloadHashHex := PayloadHash;
  Result.CanonicalRequest := CanonicalRequest;
  Result.StringToSign := StringToSign;
  Result.Signature := Signature;

  for Pair in HeadersLower do
    Result.Headers.AddOrSetValue(Pair.Key, Pair.Value);
  Result.Headers.AddOrSetValue('Authorization', Result.Authorization);
end;

class function TDextAwsSigV4.PresignUrl(
  const ASchemeHost, ACanonicalUri, AHost, AAccessKey, ASecretKey, ARegion, AService: string;
  AExpirySeconds: Integer; const AUtc: TDateTime; const AMethod: string): string;
var
  AmzDate: string;
  DateStamp: string;
  CredentialScope: string;
  Credential: string;
  CanonicalQuery: string;
  CanonicalRequest: string;
  StringToSign: string;
  Signature: string;
  SigningKey: TBytes;
  Algorithm: string;
begin
  AmzDate := FormatAmzDate(AUtc);
  DateStamp := FormatDateStamp(AUtc);
  Algorithm := 'AWS4-HMAC-SHA256';
  CredentialScope := DateStamp + '/' + ARegion + '/' + AService + '/aws4_request';
  Credential := AAccessKey + '/' + CredentialScope;

  CanonicalQuery :=
    'X-Amz-Algorithm=' + UriEncode(Algorithm) + '&' +
    'X-Amz-Credential=' + UriEncode(Credential) + '&' +
    'X-Amz-Date=' + UriEncode(AmzDate) + '&' +
    'X-Amz-Expires=' + IntToStr(AExpirySeconds) + '&' +
    'X-Amz-SignedHeaders=host';

  CanonicalRequest :=
    UpperCase(AMethod) + #10 +
    ACanonicalUri + #10 +
    CanonicalQuery + #10 +
    'host:' + AHost + #10 +
    #10 +
    'host' + #10 +
    'UNSIGNED-PAYLOAD';

  StringToSign :=
    Algorithm + #10 +
    AmzDate + #10 +
    CredentialScope + #10 +
    Sha256Hex(TEncoding.UTF8.GetBytes(CanonicalRequest));

  SigningKey := BuildSigningKey(ASecretKey, DateStamp, ARegion, AService);
  Signature := BytesToHexLower(HmacSha256(SigningKey, TEncoding.UTF8.GetBytes(StringToSign)));

  Result := ASchemeHost + ACanonicalUri + '?' + CanonicalQuery +
    '&X-Amz-Signature=' + Signature;
end;

end.
