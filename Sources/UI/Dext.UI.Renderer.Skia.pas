{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit Dext.UI.Renderer.Skia;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.UI.Renderer;

type
  /// <summary>Headless Skia-shaped renderer (no Skia package link in Core).</summary>
  TSkiaUiRenderer = class(TMemoryUiRenderer)
  public
    function BackendName: string; override;
  end;

implementation

function TSkiaUiRenderer.BackendName: string;
begin
  Result := 'skia';
end;

end.
