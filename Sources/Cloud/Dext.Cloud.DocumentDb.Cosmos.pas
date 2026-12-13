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
{  Created: 2026-11-16                                                      }
{                                                                           }
{  S53 — Azure Cosmos DB NoSQL REST provider (master key).                  }
{                                                                           }
{***************************************************************************}
unit Dext.Cloud.DocumentDb.Cosmos;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Cloud.DocumentDb,
  Dext.Threading.Async;

type
  /// <summary>Cosmos DB master-key authorization helpers (testable).</summary>
  TDextCosmosMasterKeyAuth = class
  public
    /// <summary>RFC 1123 UTC date for x-ms-date (English).</summary>
    class function FormatRfc1123Utc(const AUtc: TDateTime): string; static;
    /// <summary>
    ///   Builds URL-encoded Authorization header value:
    ///   type=master&amp;ver=1.0&amp;sig=…
    /// </summary>
    class function BuildAuthorization(
      const AVerb, AResourceType, AResourceLink, ADateRfc1123,
      AMasterKeyBase64: string): string; static;
    /// <summary>Partition key header value: ["value"].</summary>
    class function PartitionKeyHeader(const APartitionKey: string): string; static;
    /// <summary>Ensures JSON body contains an "id" property.</summary>
    class function EnsureDocumentId(const AJson, AId: string): string; static;
  end;

  /// <summary>Cosmos DB document provider over REST + master key.</summary>
  TDextCosmosDbProvider = class(TInterfacedObject, IDextDocumentDbProvider)
  private
    FConfig: TDextCosmosDbConfig;
    function Scheme: string;
    function HostName: string;
    function BaseUrl: string;
    function CollectionLink(const ADatabase, AContainer: string): string;
    function DocumentLink(const ADatabase, AContainer, AId: string): string;
    function ExecuteDocs(
      const AMethod: string;
      const AResourceLink, APathSuffix: string;
      const APartitionKey, ABodyJson: string;
      AIsUpsert: Boolean
    ): TAsyncBuilder<string>;
  public
    constructor Create(const AConfig: TDextCosmosDbConfig);
    function UpsertAsync(const ADatabase, AContainer: string;
      const AItem: TDextDocumentDbItem): TAsyncBuilder<TDextDocumentDbItem>;
    function GetAsync(const ADatabase, AContainer, AId, APartitionKey: string)
      : TAsyncBuilder<TDextDocumentDbItem>;
    function DeleteAsync(const ADatabase, AContainer, AId, APartitionKey: string)
      : TAsyncBuilder<Boolean>;
  end;

implementation

uses
  System.Classes,
  System.DateUtils,
  System.Hash,
  System.NetEncoding,
  System.StrUtils,
  Dext.Net.RestClient,
  Dext.Net.RestRequest;

class function TDextCosmosMasterKeyAuth.FormatRfc1123Utc(const AUtc: TDateTime): string;
var
  FS: TFormatSettings;
begin
  FS := TFormatSettings.Create('en-US');
  Result := FormatDateTime('ddd, dd mmm yyyy hh:nn:ss', AUtc, FS) + ' GMT';
end;

class function TDextCosmosMasterKeyAuth.BuildAuthorization(
  const AVerb, AResourceType, AResourceLink, ADateRfc1123,
  AMasterKeyBase64: string): string;
var
  Payload: string;
  KeyBytes: TBytes;
  DataBytes: TBytes;
  Mac: TBytes;
  Signature: string;
  Token: string;
begin
  Payload :=
    LowerCase(AVerb) + #10 +
    LowerCase(AResourceType) + #10 +
    AResourceLink + #10 +
    LowerCase(ADateRfc1123) + #10 +
    #10;
  KeyBytes := TNetEncoding.Base64.DecodeStringToBytes(AMasterKeyBase64);
  DataBytes := TEncoding.UTF8.GetBytes(Payload);
  Mac := THashSHA2.GetHMACAsBytes(DataBytes, KeyBytes, SHA256);
  Signature := TNetEncoding.Base64.EncodeBytesToString(Mac);
  Token := 'type=master&ver=1.0&sig=' + Signature;
  Result := TNetEncoding.URL.Encode(Token);
end;

class function TDextCosmosMasterKeyAuth.PartitionKeyHeader(
  const APartitionKey: string): string;
var
  Escaped: string;
begin
  Escaped := StringReplace(APartitionKey, '\', '\\', [rfReplaceAll]);
  Escaped := StringReplace(Escaped, '"', '\"', [rfReplaceAll]);
  Result := '["' + Escaped + '"]';
end;

class function TDextCosmosMasterKeyAuth.EnsureDocumentId(
  const AJson, AId: string): string;
var
  Trimmed: string;
  EscapedId: string;
begin
  Trimmed := Trim(AJson);
  if Trimmed = '' then
    Trimmed := '{}';
  if Pos('"id"', Trimmed) > 0 then
    Exit(Trimmed);
  if not Trimmed.StartsWith('{') then
    raise EDextDocumentDbException.Create('Cosmos document JSON must be an object');
  EscapedId := StringReplace(AId, '\', '\\', [rfReplaceAll]);
  EscapedId := StringReplace(EscapedId, '"', '\"', [rfReplaceAll]);
  if Trimmed = '{}' then
    Result := '{"id":"' + EscapedId + '"}'
  else
    Result := '{"id":"' + EscapedId + '",' + Copy(Trimmed, 2, MaxInt);
end;

function TDextCosmosDbProvider.Scheme: string;
begin
  if FConfig.UseSSL then
    Result := 'https'
  else
    Result := 'http';
end;

function TDextCosmosDbProvider.HostName: string;
var
  Endpoint: string;
begin
  Endpoint := Trim(FConfig.Endpoint);
  Endpoint := StringReplace(Endpoint, 'https://', '', [rfIgnoreCase]);
  Endpoint := StringReplace(Endpoint, 'http://', '', [rfIgnoreCase]);
  while Endpoint.EndsWith('/') do
    SetLength(Endpoint, Length(Endpoint) - 1);
  if Endpoint <> '' then
    Result := Endpoint
  else
    Result := Format('%s.documents.azure.com', [FConfig.AccountName]);
end;

function TDextCosmosDbProvider.BaseUrl: string;
begin
  Result := Format('%s://%s', [Scheme, HostName]);
end;

function TDextCosmosDbProvider.CollectionLink(const ADatabase, AContainer: string): string;
begin
  Result := Format('dbs/%s/colls/%s', [ADatabase, AContainer]);
end;

function TDextCosmosDbProvider.DocumentLink(const ADatabase, AContainer,
  AId: string): string;
begin
  Result := Format('dbs/%s/colls/%s/docs/%s', [ADatabase, AContainer, AId]);
end;

constructor TDextCosmosDbProvider.Create(const AConfig: TDextCosmosDbConfig);
begin
  inherited Create;
  FConfig := AConfig;
  if FConfig.ApiVersion = '' then
    FConfig.ApiVersion := '2018-12-31';
  if FConfig.AccountName = '' then
    raise EDextDocumentDbException.Create('Cosmos AccountName is required');
  if FConfig.MasterKey = '' then
    raise EDextDocumentDbException.Create('Cosmos MasterKey is required');
end;

function TDextCosmosDbProvider.ExecuteDocs(
  const AMethod: string;
  const AResourceLink, APathSuffix: string;
  const APartitionKey, ABodyJson: string;
  AIsUpsert: Boolean): TAsyncBuilder<string>;
var
  UtcNow: TDateTime;
  DateHdr: string;
  Auth: string;
  Client: TRestClient;
  Builder: TRestRequest;
  HttpMethod: TDextHttpMethod;
  Path: string;
begin
  UtcNow := TTimeZone.Local.ToUniversalTime(Now);
  DateHdr := TDextCosmosMasterKeyAuth.FormatRfc1123Utc(UtcNow);
  Auth := TDextCosmosMasterKeyAuth.BuildAuthorization(
    AMethod, 'docs', AResourceLink, DateHdr, FConfig.MasterKey);

  if SameText(AMethod, 'GET') then
    HttpMethod := hmGET
  else if SameText(AMethod, 'POST') then
    HttpMethod := hmPOST
  else if SameText(AMethod, 'DELETE') then
    HttpMethod := hmDELETE
  else if SameText(AMethod, 'PUT') then
    HttpMethod := hmPUT
  else
    raise EDextDocumentDbException.CreateFmt('Unsupported Cosmos verb: %s', [AMethod]);

  Path := '/' + APathSuffix;
  Client := RestClient(BaseUrl).AllowSelfSigned(not FConfig.UseSSL);
  Builder := Client.Request(HttpMethod, Path)
    .Header('Authorization', Auth)
    .Header('x-ms-date', DateHdr)
    .Header('x-ms-version', FConfig.ApiVersion)
    .Header('Accept', 'application/json');
  if APartitionKey <> '' then
    Builder := Builder.Header('x-ms-documentdb-partitionkey',
      TDextCosmosMasterKeyAuth.PartitionKeyHeader(APartitionKey));
  if AIsUpsert then
    Builder := Builder.Header('x-ms-documentdb-is-upsert', 'True');
  if ABodyJson <> '' then
    Builder := Builder.JsonBody(ABodyJson);

  Result := Builder.Execute
    .ThenBy<string>(
      function(Resp: IRestResponse): string
      begin
        if (Resp.StatusCode < 200) or (Resp.StatusCode >= 300) then
          raise EDextDocumentDbException.CreateFmt('Cosmos HTTP %d: %s',
            [Resp.StatusCode, Resp.ContentString]);
        Result := Resp.ContentString;
      end);
end;

function TDextCosmosDbProvider.UpsertAsync(const ADatabase, AContainer: string;
  const AItem: TDextDocumentDbItem): TAsyncBuilder<TDextDocumentDbItem>;
var
  Id: string;
  Body: string;
  CollLink: string;
  PartitionKey: string;
begin
  Id := Trim(AItem.Id);
  if Id = '' then
    raise EDextDocumentDbException.Create('Cosmos document Id is required');
  PartitionKey := AItem.PartitionKey;
  if PartitionKey = '' then
    PartitionKey := Id;
  Body := TDextCosmosMasterKeyAuth.EnsureDocumentId(AItem.Json, Id);
  CollLink := CollectionLink(ADatabase, AContainer);
  Result := ExecuteDocs('POST', CollLink, CollLink + '/docs', PartitionKey, Body, True)
    .ThenBy<TDextDocumentDbItem>(
      function(Json: string): TDextDocumentDbItem
      begin
        Result.Id := Id;
        Result.PartitionKey := PartitionKey;
        Result.Json := Json;
      end);
end;

function TDextCosmosDbProvider.GetAsync(const ADatabase, AContainer, AId,
  APartitionKey: string): TAsyncBuilder<TDextDocumentDbItem>;
var
  DocLink: string;
  PartitionKey: string;
  Id: string;
begin
  Id := Trim(AId);
  if Id = '' then
    raise EDextDocumentDbException.Create('Cosmos document Id is required');
  PartitionKey := APartitionKey;
  if PartitionKey = '' then
    PartitionKey := Id;
  DocLink := DocumentLink(ADatabase, AContainer, Id);
  Result := ExecuteDocs('GET', DocLink, DocLink, PartitionKey, '', False)
    .ThenBy<TDextDocumentDbItem>(
      function(Json: string): TDextDocumentDbItem
      begin
        Result.Id := Id;
        Result.PartitionKey := PartitionKey;
        Result.Json := Json;
      end);
end;

function TDextCosmosDbProvider.DeleteAsync(const ADatabase, AContainer, AId,
  APartitionKey: string): TAsyncBuilder<Boolean>;
var
  DocLink: string;
  PartitionKey: string;
  Id: string;
begin
  Id := Trim(AId);
  if Id = '' then
    raise EDextDocumentDbException.Create('Cosmos document Id is required');
  PartitionKey := APartitionKey;
  if PartitionKey = '' then
    PartitionKey := Id;
  DocLink := DocumentLink(ADatabase, AContainer, Id);
  Result := ExecuteDocs('DELETE', DocLink, DocLink, PartitionKey, '', False)
    .ThenBy<Boolean>(
      function(Json: string): Boolean
      begin
        Result := True;
      end);
end;

end.
