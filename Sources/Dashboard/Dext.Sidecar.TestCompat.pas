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
{           License.                                                        }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{***************************************************************************}
unit Dext.Sidecar.TestCompat;

interface

uses
  System.SysUtils,
  System.Classes,
  System.JSON,
  System.IOUtils,
  System.SyncObjs,
  Dext.DI.Interfaces,
  Dext.Web,
  Dext.Web.Interfaces,
  Dext.WebHost,
  Dext.Web.Results,
  Dext.Logging;

type
  /// <summary>
  ///   TTestCompatServer hosts the REST endpoint compatible with TestInsight client.
  /// </summary>
  TTestCompatServer = class
  private
    FHost: IWebHost;
    FPort: Integer;
    FRunning: Boolean;
    class var FActiveSessionId: string;
    class var FSelectedTests: TArray<string>;
    class var FLock: TCriticalSection;
  public
    constructor Create(APort: Integer = 8102);
    destructor Destroy; override;

    procedure Start;
    procedure Stop;

    class procedure SetSelectedTests(const ATests: TArray<string>);
    class function GetSelectedTests: TArray<string>;

    property Port: Integer read FPort;
    property Running: Boolean read FRunning;
  end;

implementation

uses
  Dext.Dashboard.Routes,
  Dext.Utils,
  Dext.Json,
  Dext.Json.Types;

{ TTestCompatServer }

constructor TTestCompatServer.Create(APort: Integer);
begin
  inherited Create;
  FPort := APort;
  FRunning := False;
  if FLock = nil then
    FLock := TCriticalSection.Create;
end;

destructor TTestCompatServer.Destroy;
begin
  Stop;
  inherited;
end;

class procedure TTestCompatServer.SetSelectedTests(const ATests: TArray<string>);
begin
  FLock.Enter;
  try
    FSelectedTests := ATests;
  finally
    FLock.Leave;
  end;
end;

class function TTestCompatServer.GetSelectedTests: TArray<string>;
begin
  FLock.Enter;
  try
    Result := FSelectedTests;
  finally
    FLock.Leave;
  end;
end;

procedure TTestCompatServer.Start;
begin
  if FRunning then Exit;
  FRunning := True;

  FHost := TWebHostBuilder.CreateDefault(nil)
    .UseUrls(Format('http://localhost:%d', [FPort]))
    .Configure(procedure(App: IApplicationBuilder)
      begin
        // Catch-all TestInsight POST/GET router middleware
        App.Use(procedure(Ctx: IHttpContext; Next: TRequestDelegate)
          var
            Path: string;
            SR: TStreamReader;
            Body: string;
            Streamer: IEventStreamer;
            SelTests: TArray<string>;
            JArr: IDextJsonArray;
            TestName: string;
          begin
            Path := Ctx.Request.Path;
            Streamer := TDextServices.GetService<IEventStreamer>(Ctx.Services);

            // 1. GET /options or /api/options
            if Path.Contains('/options') then
            begin
              // Return standard options
              Ctx.Response.SetContentType('application/json; charset=utf-8');
              Ctx.Response.Write('{"executeTests":true,"showProgress":true}');
              Exit;
            end;

            // 2. GET /tests or /api/tests
            if Path.Contains('/tests') then
            begin
              Ctx.Response.SetContentType('application/json; charset=utf-8');
              SelTests := GetSelectedTests;
              JArr := TDextJson.Provider.CreateArray;
              for TestName in SelTests do
                JArr.Add(TestName);
              Ctx.Response.Write(JArr.ToJson);
              Exit;
            end;

            // 3. POST /postResult or general POST
            if SameText(Ctx.Request.Method, 'POST') then
            begin
              SR := TStreamReader.Create(Ctx.Request.Body);
              try
                Body := SR.ReadToEnd;
              finally
                SR.Free;
              end;

              if not Body.IsEmpty then
              begin
                // Standard TestInsight client might send JSON
                // Translate and broadcast SSE so Dashboard updates reactively
                if Streamer <> nil then
                begin
                  // Map raw legacy test status to active session
                  Streamer.PushEvent('test_complete', Body);
                end;
                
                // Also trigger legacy SSE broadcast
                TDashboardRoutes.BroadcastSSE('test_complete', Body);
              end;

              Ctx.Response.StatusCode := 200;
              Ctx.Response.Write('{"status":"ok"}');
              Exit;
            end;

            Next(Ctx);
          end);
      end)
    .Build;

  try
    FHost.Start;
  except
    on E: Exception do
    begin
      FRunning := False;
      // Fail silently if port 8102 is already occupied by the Delphi IDE TestInsight server
    end;
  end;
end;

procedure TTestCompatServer.Stop;
begin
  if not FRunning then Exit;
  if FHost <> nil then
  begin
    try
      FHost.Stop;
    except
    end;
    FHost := nil;
  end;
  FRunning := False;
end;

initialization
  TTestCompatServer.FActiveSessionId := 'Auto-Session';
  TTestCompatServer.FSelectedTests := [];

finalization
  TTestCompatServer.FLock.Free;

end.
