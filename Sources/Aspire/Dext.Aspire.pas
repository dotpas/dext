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
{  Facade for Aspire-style AppHost scaffold.                                }
{                                                                           }
{***************************************************************************}
unit Dext.Aspire;

{$I Dext.inc}

interface

uses
  Dext.Aspire.AppHost;

type
  TAppHostResourceKind = Dext.Aspire.AppHost.TAppHostResourceKind;
  IAppHostResource = Dext.Aspire.AppHost.IAppHostResource;
  IAppHostProjectResource = Dext.Aspire.AppHost.IAppHostProjectResource;
  IDistributedApplication = Dext.Aspire.AppHost.IDistributedApplication;
  TDistributedApplicationBuilder = Dext.Aspire.AppHost.TDistributedApplicationBuilder;

implementation

end.
