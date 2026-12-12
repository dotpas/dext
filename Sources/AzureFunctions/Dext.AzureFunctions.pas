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
{  Facade for Azure Functions custom-handler scaffold.                      }
{                                                                           }
{***************************************************************************}
unit Dext.AzureFunctions;

{$I Dext.inc}

interface

uses
  Dext.AzureFunctions.Handler;

type
  TAzureFunctionInvocation = Dext.AzureFunctions.Handler.TAzureFunctionInvocation;
  TAzureFunctionHandler = Dext.AzureFunctions.Handler.TAzureFunctionHandler;
  TInMemoryAzureFunctionsHost = Dext.AzureFunctions.Handler.TInMemoryAzureFunctionsHost;
  TAzureHttpTriggerAdapter = Dext.AzureFunctions.Handler.TAzureHttpTriggerAdapter;

implementation

end.
