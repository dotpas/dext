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
{  S53 — S3-compatible IDextStorageProvider (AWS, MinIO, Spaces, R2, …).    }
{                                                                           }
{***************************************************************************}
unit Dext.Cloud.Storage.S3;

{$I Dext.inc}

interface

uses
  System.Classes,
  System.SysUtils,
  Dext.Collections,
  Dext.Collections.Dict,
  Dext.Cloud.Storage,
  Dext.Cloud.Aws.SigV4,
  Dext.Threading.Async,
  Dext.Net.RestClient;

type
  /// <summary>
  ///   Object storage over any S3-compatible HTTP API using SigV4 and Dext RestClient.
  /// </summary>
  TDextS3StorageProvider = class(TInterfacedObject, IDextStorageProvider)
  private
    FConfig: TDextS3Config;
    function Scheme: string;
    function NormalizedEndpointHost: string;
    function ServiceHost(const ABucket: string): string;
    function ObjectPath(const ABucket, AKey: string): string;
    function ObjectUri(const ABucket, AKey: string): string;
    function ListPath(const ABucket: string): string;
    function ClientFor(const ABucket: string): TRestClient;
    function SignAndExecute(
      const AMethod: TDextHttpMethod;
      const ABucket, ACanonicalUri, AQuery: string;
      ABody: TStream;
      AOwnsBody: Boolean;
      const AContentType: string;
      AResponseStream: TStream
    ): TAsyncBuilder<IRestResponse>;
    class function ParseListBucketXml(const AXml: string): TArray<TDextStorageObject>; static;
    class function ExtractTag(const AXml, ATag: string): string; static;
    class function ExtractAllBlocks(const AXml, ATag: string): TArray<string>; static;
  public
    /// <summary>Creates a provider from S3-compatible configuration.</summary>
    constructor Create(const AConfig: TDextS3Config);
    /// <summary>Uploads a stream (PUT Object).</summary>
    function UploadAsync(const ABucket, AKey: string; Stream: TStream;
      const AContentType: string = ''): TAsyncBuilder<Boolean>;
    /// <summary>Downloads into the caller stream (GET Object).</summary>
    function DownloadAsync(const ABucket, AKey: string;
      Stream: TStream): TAsyncBuilder<Boolean>;
    /// <summary>Deletes an object.</summary>
    function DeleteAsync(const ABucket, AKey: string): TAsyncBuilder<Boolean>;
    /// <summary>Lists objects (ListObjectsV2).</summary>
    function ListObjectsAsync(const ABucket: string;
      const APrefix: string = ''): TAsyncBuilder<TArray<TDextStorageObject>>;
    /// <summary>Builds a presigned GET URL.</summary>
    function GetPresignedUrl(const ABucket, AKey: string;
      ExpiryMinutes: Integer): string;
  end;

implementation

uses
  System.DateUtils,
  System.StrUtils,
  Dext.Net.RestRequest;

function TDextS3StorageProvider.Scheme: string;
begin
  if FConfig.UseSSL then
    Result := 'https'
  else
    Result := 'http';
end;

function TDextS3StorageProvider.NormalizedEndpointHost: string;
var
  Endpoint: string;
begin
  Endpoint := Trim(FConfig.Endpoint);
  Endpoint := StringReplace(Endpoint, 'https://', '', [rfIgnoreCase]);
  Endpoint := StringReplace(Endpoint, 'http://', '', [rfIgnoreCase]);
  while Endpoint.EndsWith('/') do
    SetLength(Endpoint, Length(Endpoint) - 1);
  Result := Endpoint;
  if Result = '' then
    Result := Format('s3.%s.amazonaws.com', [FConfig.Region]);
end;

function TDextS3StorageProvider.ServiceHost(const ABucket: string): string;
begin
  if FConfig.UsePathStyle or (ABucket = '') then
    Result := NormalizedEndpointHost
  else
    Result := ABucket + '.' + NormalizedEndpointHost;
end;

function TDextS3StorageProvider.ObjectPath(const ABucket, AKey: string): string;
var
  EncodedKey: string;
begin
  EncodedKey := TDextAwsSigV4.EncodePath('/' + AKey.TrimLeft(['/']));
  if FConfig.UsePathStyle then
    Result := '/' + TDextAwsSigV4.UriEncode(ABucket, True) + EncodedKey
  else
    Result := EncodedKey;
end;

function TDextS3StorageProvider.ObjectUri(const ABucket, AKey: string): string;
begin
  Result := ObjectPath(ABucket, AKey);
end;

function TDextS3StorageProvider.ListPath(const ABucket: string): string;
begin
  if FConfig.UsePathStyle then
    Result := '/' + TDextAwsSigV4.UriEncode(ABucket, True)
  else
    Result := '/';
end;

function TDextS3StorageProvider.ClientFor(const ABucket: string): TRestClient;
begin
  Result := RestClient(Format('%s://%s', [Scheme, ServiceHost(ABucket)]))
    .AllowSelfSigned(not FConfig.UseSSL);
end;

constructor TDextS3StorageProvider.Create(const AConfig: TDextS3Config);
begin
  inherited Create;
  FConfig := AConfig;
  if FConfig.Region = '' then
    FConfig.Region := 'us-east-1';
  if FConfig.AccessKey = '' then
    raise EDextStorageException.Create('S3 AccessKey is required');
  if FConfig.SecretKey = '' then
    raise EDextStorageException.Create('S3 SecretKey is required');
end;

function TDextS3StorageProvider.SignAndExecute(
  const AMethod: TDextHttpMethod;
  const ABucket, ACanonicalUri, AQuery: string;
  ABody: TStream;
  AOwnsBody: Boolean;
  const AContentType: string;
  AResponseStream: TStream
): TAsyncBuilder<IRestResponse>;
var
  Request: TSigV4Request;
  Signed: TSigV4SignResult;
  MethodStr: string;
  Host: string;
  Client: TRestClient;
  Builder: TRestRequest;
  Pair: TPair<string, string>;
  Extra: IDictionary<string, string>;
  Endpoint: string;
begin
  case AMethod of
    hmGET: MethodStr := 'GET';
    hmPUT: MethodStr := 'PUT';
    hmDELETE: MethodStr := 'DELETE';
    hmPOST: MethodStr := 'POST';
    hmHEAD: MethodStr := 'HEAD';
  else
    MethodStr := 'GET';
  end;

  Host := ServiceHost(ABucket);
  Extra := TCollections.CreateDictionary<string, string>;
  if AContentType <> '' then
    Extra.AddOrSetValue('content-type', AContentType);

  Request.Method := MethodStr;
  Request.CanonicalUri := ACanonicalUri;
  Request.CanonicalQueryString := AQuery;
  Request.Host := Host;
  Request.Region := FConfig.Region;
  Request.Service := 's3';
  Request.AccessKey := FConfig.AccessKey;
  Request.SecretKey := FConfig.SecretKey;
  Request.RequestTimeUtc := TTimeZone.Local.ToUniversalTime(Now);
  if ABody <> nil then
    Request.PayloadHashHex := TDextAwsSigV4.HashStreamHex(ABody)
  else
    Request.PayloadHashHex := TDextAwsSigV4.EmptyPayloadHash;
  Request.ExtraHeaders := Extra;

  Signed := TDextAwsSigV4.Sign(Request);
  Client := ClientFor(ABucket);
  if AQuery <> '' then
    Endpoint := ACanonicalUri + '?' + AQuery
  else
    Endpoint := ACanonicalUri;
  Builder := Client.Request(AMethod, Endpoint);

  for Pair in Signed.Headers do
  begin
    if SameText(Pair.Key, 'host') then
      Continue;
    Builder := Builder.Header(Pair.Key, Pair.Value);
  end;

  if ABody <> nil then
    Builder := Builder.Body(ABody, AOwnsBody);

  if AResponseStream <> nil then
    Result := Builder.ExecuteInto(AResponseStream)
  else
    Result := Builder.Execute;
end;

function TDextS3StorageProvider.UploadAsync(const ABucket, AKey: string; Stream: TStream;
  const AContentType: string): TAsyncBuilder<Boolean>;
var
  Uri: string;
  ContentType: string;
begin
  if Stream = nil then
    raise EDextStorageException.Create('Upload stream is required');
  Uri := ObjectUri(ABucket, AKey);
  ContentType := AContentType;
  if ContentType = '' then
    ContentType := 'application/octet-stream';

  Result := SignAndExecute(hmPUT, ABucket, Uri, '', Stream, False, ContentType, nil)
    .ThenBy<Boolean>(
      function(Resp: IRestResponse): Boolean
      begin
        if not Resp.IsSuccess then
          raise EDextStorageException.CreateFmt(
            'S3 upload failed (%d): %s', [Resp.StatusCode, Resp.ContentString]);
        Result := True;
      end);
end;

function TDextS3StorageProvider.DownloadAsync(const ABucket, AKey: string;
  Stream: TStream): TAsyncBuilder<Boolean>;
var
  Uri: string;
begin
  if Stream = nil then
    raise EDextStorageException.Create('Download target stream is required');
  Uri := ObjectUri(ABucket, AKey);
  Result := SignAndExecute(hmGET, ABucket, Uri, '', nil, False, '', Stream)
    .ThenBy<Boolean>(
      function(Resp: IRestResponse): Boolean
      begin
        if not Resp.IsSuccess then
          raise EDextStorageException.CreateFmt(
            'S3 download failed (%d): %s', [Resp.StatusCode, Resp.ContentString]);
        Result := True;
      end);
end;

function TDextS3StorageProvider.DeleteAsync(const ABucket, AKey: string): TAsyncBuilder<Boolean>;
var
  Uri: string;
begin
  Uri := ObjectUri(ABucket, AKey);
  Result := SignAndExecute(hmDELETE, ABucket, Uri, '', nil, False, '', nil)
    .ThenBy<Boolean>(
      function(Resp: IRestResponse): Boolean
      begin
        if not (Resp.IsSuccess or (Resp.StatusCode = 204)) then
          raise EDextStorageException.CreateFmt(
            'S3 delete failed (%d): %s', [Resp.StatusCode, Resp.ContentString]);
        Result := True;
      end);
end;

class function TDextS3StorageProvider.ExtractTag(const AXml, ATag: string): string;
var
  OpenTag: string;
  CloseTag: string;
  StartPos: Integer;
  EndPos: Integer;
begin
  OpenTag := '<' + ATag + '>';
  CloseTag := '</' + ATag + '>';
  StartPos := Pos(OpenTag, AXml);
  if StartPos = 0 then
    Exit('');
  StartPos := StartPos + Length(OpenTag);
  EndPos := PosEx(CloseTag, AXml, StartPos);
  if EndPos = 0 then
    Exit('');
  Result := Copy(AXml, StartPos, EndPos - StartPos);
end;

class function TDextS3StorageProvider.ExtractAllBlocks(const AXml, ATag: string): TArray<string>;
var
  OpenTag: string;
  CloseTag: string;
  StartPos: Integer;
  EndPos: Integer;
  OpenLen: Integer;
  Blocks: IList<string>;
begin
  Blocks := TCollections.CreateList<string>;
  OpenTag := '<' + ATag + '>';
  CloseTag := '</' + ATag + '>';
  OpenLen := Length(OpenTag);
  StartPos := Pos(OpenTag, AXml);
  while StartPos > 0 do
  begin
    StartPos := StartPos + OpenLen;
    EndPos := PosEx(CloseTag, AXml, StartPos);
    if EndPos = 0 then
      Break;
    Blocks.Add(Copy(AXml, StartPos, EndPos - StartPos));
    StartPos := PosEx(OpenTag, AXml, EndPos + Length(CloseTag));
  end;
  Result := Blocks.ToArray;
end;

class function TDextS3StorageProvider.ParseListBucketXml(const AXml: string): TArray<TDextStorageObject>;
var
  Blocks: TArray<string>;
  i: Integer;
  Obj: TDextStorageObject;
  SizeStr: string;
  LastModified: string;
begin
  Blocks := ExtractAllBlocks(AXml, 'Contents');
  SetLength(Result, Length(Blocks));
  for i := 0 to High(Blocks) do
  begin
    FillChar(Obj, SizeOf(Obj), 0);
    Obj.Key := ExtractTag(Blocks[i], 'Key');
    SizeStr := ExtractTag(Blocks[i], 'Size');
    if SizeStr <> '' then
      Obj.Size := StrToInt64Def(SizeStr, 0);
    LastModified := ExtractTag(Blocks[i], 'LastModified');
    if LastModified <> '' then
      Obj.LastModified := ISO8601ToDate(LastModified, False);
    Obj.ETag := StringReplace(ExtractTag(Blocks[i], 'ETag'), '"', '', [rfReplaceAll]);
    Obj.ContentType := '';
    Result[i] := Obj;
  end;
end;

function TDextS3StorageProvider.ListObjectsAsync(const ABucket: string;
  const APrefix: string): TAsyncBuilder<TArray<TDextStorageObject>>;
var
  Uri: string;
  Query: string;
begin
  Uri := ListPath(ABucket);
  Query := 'list-type=2';
  if APrefix <> '' then
    Query := Query + '&prefix=' + TDextAwsSigV4.UriEncode(APrefix);

  Result := SignAndExecute(hmGET, ABucket, Uri, Query, nil, False, '', nil)
    .ThenBy<TArray<TDextStorageObject>>(
      function(Resp: IRestResponse): TArray<TDextStorageObject>
      begin
        if not Resp.IsSuccess then
          raise EDextStorageException.CreateFmt(
            'S3 list failed (%d): %s', [Resp.StatusCode, Resp.ContentString]);
        Result := ParseListBucketXml(Resp.ContentString);
      end);
end;

function TDextS3StorageProvider.GetPresignedUrl(const ABucket, AKey: string;
  ExpiryMinutes: Integer): string;
var
  Host: string;
  Uri: string;
  SchemeHost: string;
  Seconds: Integer;
  Minutes: Integer;
begin
  Minutes := ExpiryMinutes;
  if Minutes <= 0 then
    Minutes := 15;
  Seconds := Minutes * 60;
  Host := ServiceHost(ABucket);
  Uri := ObjectPath(ABucket, AKey);
  SchemeHost := Format('%s://%s', [Scheme, Host]);
  Result := TDextAwsSigV4.PresignUrl(
    SchemeHost, Uri, Host,
    FConfig.AccessKey, FConfig.SecretKey, FConfig.Region, 's3',
    Seconds, TTimeZone.Local.ToUniversalTime(Now), 'GET');
end;

end.
