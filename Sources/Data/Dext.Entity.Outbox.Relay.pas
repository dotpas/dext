{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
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
{  S85 — In-process outbox relay hosted service.                            }
{                                                                           }
{***************************************************************************}
unit Dext.Entity.Outbox.Relay;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Hosting.BackgroundService,
  Dext.Threading.CancellationToken,
  Dext.DI.Interfaces,
  Dext.Entity.Context,
  Dext.Entity.Outbox;

type
  /// <summary>
  ///   Factory that opens a short-lived DbContext for each relay poll.
  /// </summary>
  TOutboxContextFactory = reference to function: TDbContext;

  /// <summary>
  ///   Background worker that waits on <see cref="TOutboxSignal"/> (or polls)
  ///   and publishes pending outbox rows.
  /// </summary>
  TOutboxRelayService = class(TBackgroundService)
  private
    FContextFactory: TOutboxContextFactory;
    FPublisher: IOutboxPublisher;
    FPollIntervalMs: Cardinal;
  protected
    /// <summary>Relay loop until cancellation.</summary>
    procedure Execute(Token: ICancellationToken); override;
  public
    /// <summary>
    ///   Creates a relay. When APublisher is nil, uses <see cref="TDiagnosticOutboxPublisher"/>.
    /// </summary>
    constructor Create(const AContextFactory: TOutboxContextFactory;
      const APublisher: IOutboxPublisher = nil; APollIntervalMs: Cardinal = 1000);
  end;

implementation

constructor TOutboxRelayService.Create(const AContextFactory: TOutboxContextFactory;
  const APublisher: IOutboxPublisher; APollIntervalMs: Cardinal);
begin
  inherited Create;
  FContextFactory := AContextFactory;
  if APublisher <> nil then
    FPublisher := APublisher
  else
    FPublisher := TDiagnosticOutboxPublisher.Create;
  if APollIntervalMs = 0 then
    FPollIntervalMs := 1000
  else
    FPollIntervalMs := APollIntervalMs;
end;

procedure TOutboxRelayService.Execute(Token: ICancellationToken);
var
  Context: TDbContext;
begin
  while (Token = nil) or (not Token.IsCancellationRequested) do
  begin
    TOutboxSignal.Wait(FPollIntervalMs);
    if (Token <> nil) and Token.IsCancellationRequested then
      Break;
    if not Assigned(FContextFactory) then
      Continue;

    Context := FContextFactory();
    try
      TOutbox.ProcessPending(Context, FPublisher);
    finally
      Context.Free;
    end;
  end;
end;

end.
