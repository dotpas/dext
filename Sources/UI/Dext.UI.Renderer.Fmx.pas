{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  S86 — FMX renderer scaffold (no FMX package link in Core).               }
{  Real FMX controls land under DEXT_UI_FMX in a dedicated package.         }
{                                                                           }
{***************************************************************************}
unit Dext.UI.Renderer.Fmx;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.UI.Renderer;

type
  /// <summary>
  ///   Headless FMX-shaped renderer: same textual mount as memory, but
  ///   <c>BackendName = fmx</c> so DI / Navigator DSL can target FMX without
  ///   linking FireMonkey into <c>Dext.UI.Core</c>.
  /// </summary>
  TFmxUiRenderer = class(TMemoryUiRenderer)
  public
    function BackendName: string; override;
  end;

implementation

{ TFmxUiRenderer }

function TFmxUiRenderer.BackendName: string;
begin
  Result := 'fmx';
end;

end.
