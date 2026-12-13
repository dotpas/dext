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
{  S53 — Azure Service Bus queue provider (HTTP + SAS).                     }
{                                                                           }
{***************************************************************************}
unit Dext.Cloud.Queue.ServiceBus;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Cloud.Queue,
  Dext.Threading.Async;

type
  /// <summary>Azure Service Bus configuration (Shared Access Policy).</summary>
  TDextServiceBusConfig = record
    /// <summary>Namespace host without scheme (e.g. mybus.servicebus.windows.net).</summary>
    NamespaceHost: string;
    /// <summary>Shared access policy name.</summary>
    KeyName: string;
    /// <summary>Shared access policy primary/secondary key (plain text).</summary>
    Key: string;
    /// <summary>SAS lifetime in minutes (default 60).</summary>
    TokenTtlMinutes: Integer;
    UseSSL: Boolean;
    class function Default: TDextServiceBusConfig; static;
    class function ForNamespace(const ANamespaceHost, AKeyName, AKey: string): TDextServiceBusConfig; static;
  end;

  /// <summary>
  ///   Service Bus HTTP provider. <c>AQueueUrl</c> is the entity path (queue or
  ///   topic/subscription path). Receive uses peek-lock; ReceiptHandle stores the
  ///   message location URL for DeleteAsync.
  /// </summary>
  TDextServiceBusQueueProvider = class(TInterfacedObject, IDextQueueProvider)
  private
    FConfig: TDextServiceBusConfig;
    function Scheme: string;
    function EntityUri(const AEntityPath: string): string;
    function AuthHeader(const AEntityPath: string): string;
  public
    constructor Create(const AConfig: TDextServiceBusConfig);
    function SendAsync(const AQueueUrl, ABody: string): TAsyncBuilder<string>;
    function ReceiveAsync(const AQueueUrl: string; AMaxMessages: Integer = 1;
      AWaitSeconds: Integer = 0): TAsyncBuilder<TArray<TDextQueueMessage>>;
    function DeleteAsync(const AQueueUrl, AReceiptHandle: string): TAsyncBuilder<Boolean>;
  end;

implementation

uses
  System.DateUtils,
  System.StrUtils,
  Dext.Cloud.Azure.ServiceBus.Sas,
  Dext.Net.RestClient,
  Dext.Net.RestRequest;

class function TDextServiceBusConfig.Default: TDextServiceBusConfig;
begin
  Result.NamespaceHost := '';
  Result.KeyName := '';
  Result.Key := '';
  Result.TokenTtlMinutes := 60;
  Result.UseSSL := True;
end;

class function TDextServiceBusConfig.ForNamespace(const ANamespaceHost, AKeyName,
  AKey: string): TDextServiceBusConfig;
begin
  Result := Default;
  Result.NamespaceHost := ANamespaceHost;
  Result.KeyName := AKeyName;
  Result.Key := AKey;
end;

function TDextServiceBusQueueProvider.Scheme: string;
begin
  if FConfig.UseSSL then
    Result := 'https'
  else
    Result := 'http';
end;

function TDextServiceBusQueueProvider.EntityUri(const AEntityPath: string): string;
var
  Path: string;
begin
  Path := Trim(AEntityPath).TrimLeft(['/']);
  Result := Format('%s://%s/%s', [Scheme, FConfig.NamespaceHost, Path]);
end;

function TDextServiceBusQueueProvider.AuthHeader(const AEntityPath: string): string;
var
  Expiry: TDateTime;
begin
  Expiry := IncMinute(TTimeZone.Local.ToUniversalTime(Now), FConfig.TokenTtlMinutes);
  Result := TDextServiceBusSas.BuildToken(EntityUri(AEntityPath), FConfig.KeyName,
    FConfig.Key, Expiry);
end;

constructor TDextServiceBusQueueProvider.Create(const AConfig: TDextServiceBusConfig);
begin
  inherited Create;
  FConfig := AConfig;
  if FConfig.TokenTtlMinutes <= 0 then
    FConfig.TokenTtlMinutes := 60;
  if FConfig.NamespaceHost = '' then
    raise EDextQueueException.Create('Service Bus NamespaceHost is required');
  if FConfig.KeyName = '' then
    raise EDextQueueException.Create('Service Bus KeyName is required');
  if FConfig.Key = '' then
    raise EDextQueueException.Create('Service Bus Key is required');
end;

function TDextServiceBusQueueProvider.SendAsync(const AQueueUrl,
  ABody: string): TAsyncBuilder<string>;
var
  Entity: string;
  Client: TRestClient;
  Builder: TRestRequest;
  BodyStream: TStringStream;
  Path: string;
begin
  Entity := Trim(AQueueUrl).TrimLeft(['/']);
  Path := '/' + Entity + '/messages';
  BodyStream := TStringStream.Create(ABody, TEncoding.UTF8);
  Client := RestClient(Format('%s://%s', [Scheme, FConfig.NamespaceHost]))
    .AllowSelfSigned(not FConfig.UseSSL);
  Builder := Client.Request(hmPOST, Path)
    .Header('Authorization', AuthHeader(Entity))
    .Header('Content-Type', 'text/plain; charset=utf-8')
    .Body(BodyStream, True);
  Result := Builder.Execute
    .ThenBy<string>(
      function(Resp: IRestResponse): string
      begin
        if (Resp.StatusCode < 200) or (Resp.StatusCode >= 300) then
          raise EDextQueueException.CreateFmt('Service Bus send HTTP %d: %s',
            [Resp.StatusCode, Resp.ContentString]);
        Result := Resp.GetHeader('BrokerProperties');
        if Result = '' then
          Result := 'ok';
      end);
end;

function TDextServiceBusQueueProvider.ReceiveAsync(const AQueueUrl: string;
  AMaxMessages, AWaitSeconds: Integer): TAsyncBuilder<TArray<TDextQueueMessage>>;
var
  Entity: string;
  Client: TRestClient;
  Builder: TRestRequest;
  Path: string;
  Timeout: Integer;
begin
  Entity := Trim(AQueueUrl).TrimLeft(['/']);
  Timeout := AWaitSeconds;
  if Timeout < 0 then
    Timeout := 0;
  if Timeout > 60 then
    Timeout := 60;
  // Peek-lock one message (Service Bus HTTP receives one message per call).
  Path := Format('/%s/messages/head?timeout=%d', [Entity, Timeout]);
  Client := RestClient(Format('%s://%s', [Scheme, FConfig.NamespaceHost]))
    .AllowSelfSigned(not FConfig.UseSSL);
  Builder := Client.Request(hmPOST, Path)
    .Header('Authorization', AuthHeader(Entity));
  Result := Builder.Execute
    .ThenBy<TArray<TDextQueueMessage>>(
      function(Resp: IRestResponse): TArray<TDextQueueMessage>
      var
        Msg: TDextQueueMessage;
        Location: string;
        Broker: string;
      begin
        SetLength(Result, 0);
        // 204 = empty queue
        if Resp.StatusCode = 204 then
          Exit;
        if (Resp.StatusCode < 200) or (Resp.StatusCode >= 300) then
          raise EDextQueueException.CreateFmt('Service Bus receive HTTP %d: %s',
            [Resp.StatusCode, Resp.ContentString]);
        Msg := Default(TDextQueueMessage);
        Msg.Body := Resp.ContentString;
        Broker := Resp.GetHeader('BrokerProperties');
        Msg.MessageId := Broker;
        Location := Resp.GetHeader('Location');
        if Location = '' then
          Location := Resp.GetHeader('location');
        Msg.ReceiptHandle := Location;
        Result := [Msg];
      end);
end;

function TDextServiceBusQueueProvider.DeleteAsync(const AQueueUrl,
  AReceiptHandle: string): TAsyncBuilder<Boolean>;
var
  Client: TRestClient;
  Builder: TRestRequest;
  Entity: string;
  Url: string;
  Path: string;
begin
  Entity := Trim(AQueueUrl).TrimLeft(['/']);
  Url := Trim(AReceiptHandle);
  if Url = '' then
  begin
    Result := TAsyncTask.Run<Boolean>(
      function: Boolean
      begin
        Result := True;
      end);
    Exit;
  end;
  // Location is absolute; strip host to path for RestClient base.
  if StartsText('http', Url) then
  begin
    Path := Copy(Url, Pos(FConfig.NamespaceHost, Url) + Length(FConfig.NamespaceHost), MaxInt);
    if Path = '' then
      Path := Url;
  end
  else
    Path := Url;
  if not StartsText('/', Path) then
    Path := '/' + Path;
  Client := RestClient(Format('%s://%s', [Scheme, FConfig.NamespaceHost]))
    .AllowSelfSigned(not FConfig.UseSSL);
  Builder := Client.Request(hmDELETE, Path)
    .Header('Authorization', AuthHeader(Entity));
  Result := Builder.Execute
    .ThenBy<Boolean>(
      function(Resp: IRestResponse): Boolean
      begin
        if (Resp.StatusCode < 200) or (Resp.StatusCode >= 300) then
          raise EDextQueueException.CreateFmt('Service Bus delete HTTP %d: %s',
            [Resp.StatusCode, Resp.ContentString]);
        Result := True;
      end);
end;

end.
