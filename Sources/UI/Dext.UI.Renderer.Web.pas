{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit Dext.UI.Renderer.Web;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.UI.Renderer;

type
  /// <summary>Headless Web-shaped renderer (HTML/DOM package later).</summary>
  TWebUiRenderer = class(TMemoryUiRenderer)
  public
    function BackendName: string; override;
  end;

implementation

function TWebUiRenderer.BackendName: string;
begin
  Result := 'web';
end;

end.
