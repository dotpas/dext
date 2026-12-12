{***************************************************************************}
{  S80 — Minimal native Delphi Lambda for AWS provided.al2023.              }
{  Build Linux64, rename/copy the executable to "bootstrap", zip, deploy.   }
{***************************************************************************}
program bootstrap;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Dext.Lambda;

begin
  TLambdaRuntime.Run(
    TApiGatewayAdapter.WrapHttp(
      function(const Req: TApiGatewayRequest): string
      begin
        if (Req.RawPath = '/') or (Req.RawPath = '/health') then
          Result := TApiGatewayAdapter.Response(200,
            '{"ok":true,"runtime":"dext-native","path":"' + Req.RawPath + '"}')
        else
          Result := TApiGatewayAdapter.Response(404,
            '{"error":"not found","path":"' + Req.RawPath + '"}');
      end));
end.
