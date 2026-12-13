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
{  Local TCP bind for Azure Functions custom handler (localhost only).      }
{                                                                           }
{***************************************************************************}
unit Dext.AzureFunctions.HttpHost;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  IdHTTPServer,
  IdContext,
  IdCustomHTTPServer,
  Dext.AzureFunctions.Handler;

type
  /// <summary>
  ///   Binds Indy HTTP on localhost:<c>FUNCTIONS_CUSTOMHANDLER_PORT</c> (or
  ///   explicit port) and dispatches to <see cref="TAzureFunctionHandler"/>.
  /// </summary>
  TAzureFunctionsHttpHost = class
  private
    FServer: TIdHTTPServer;
    FHandler: TAzureFunctionHandler;
    FPort: Integer;
    procedure OnCommandGet(AContext: TIdContext; ARequestInfo: TIdHTTPRequestInfo;
      AResponseInfo: TIdHTTPResponseInfo);
  public
    constructor Create(const AHandler: TAzureFunctionHandler; APort: Integer = 0);
    destructor Destroy; override;
    procedure Start;
    procedure Stop;
    function GetActive: Boolean;
    property Port: Integer read FPort;
    property Active: Boolean read GetActive;
  end;

implementation

constructor TAzureFunctionsHttpHost.Create(const AHandler: TAzureFunctionHandler;
  APort: Integer);
var
  EnvPort: string;
begin
  inherited Create;
  if not Assigned(AHandler) then
    raise EArgumentNilException.Create('AHandler');
  FHandler := AHandler;
  if APort > 0 then
    FPort := APort
  else
  begin
    EnvPort := TInMemoryAzureFunctionsHost.CustomHandlerPortFromEnv;
    FPort := StrToIntDef(EnvPort, 7071);
  end;
  FServer := TIdHTTPServer.Create(nil);
  FServer.DefaultPort := FPort;
  FServer.OnCommandGet := OnCommandGet;
  FServer.OnCommandOther := OnCommandGet;
end;

destructor TAzureFunctionsHttpHost.Destroy;
begin
  Stop;
  FServer.Free;
  inherited;
end;

procedure TAzureFunctionsHttpHost.Start;
begin
  // Localhost-only bind
  FServer.Bindings.Clear;
  with FServer.Bindings.Add do
  begin
    IP := '127.0.0.1';
    Port := FPort;
  end;
  FServer.Active := True;
end;

procedure TAzureFunctionsHttpHost.Stop;
begin
  if FServer.Active then
    FServer.Active := False;
end;

function TAzureFunctionsHttpHost.GetActive: Boolean;
begin
  Result := (FServer <> nil) and FServer.Active;
end;

procedure TAzureFunctionsHttpHost.OnCommandGet(AContext: TIdContext;
  ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo);
var
  Inv: TAzureFunctionInvocation;
  Body, Fn: string;
  SS: TStringStream;
begin
  Fn := ARequestInfo.Document;
  if Fn.StartsWith('/') then
    Fn := Copy(Fn, 2, MaxInt);
  if Fn = '' then
    Fn := 'HttpTrigger';
  Body := '';
  if (ARequestInfo.PostStream <> nil) and (ARequestInfo.PostStream.Size > 0) then
  begin
    SS := TStringStream.Create('', TEncoding.UTF8);
    try
      SS.CopyFrom(ARequestInfo.PostStream, 0);
      Body := SS.DataString;
    finally
      SS.Free;
    end;
  end;
  Inv := TAzureHttpTriggerAdapter.FromHttp(Fn, ARequestInfo.Command,
    ARequestInfo.Document, Body);
  AResponseInfo.ContentType := 'application/json';
  AResponseInfo.ContentText := FHandler(Inv);
  AResponseInfo.ResponseNo := 200;
end;

end.
