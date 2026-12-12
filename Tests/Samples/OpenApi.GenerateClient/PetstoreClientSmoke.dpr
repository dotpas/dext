program PetstoreClientSmoke;

{$APPTYPE CONSOLE}

{ Compiles the generated PetstoreClient against Dext.Net.RestClient (no network). }

uses
  System.SysUtils,
  PetstoreClient in 'PetstoreClient.pas';

var
  Client: TPetstoreClient;
  Pet: TPet;
begin
  Client := TPetstoreClient.Create;
  if Client.BaseUrl = '' then
  begin
    Writeln('FAIL: empty BaseUrl');
    Halt(1);
  end;
  Pet.id := 1;
  Pet.name := 'Rex';
  Pet.tag := 'dog';
  // Touch method signatures (builders are not started — no HTTP).
  Client.ListPets(10);
  Client.GetPetById('1');
  Client.CreatePet(Pet);
  Writeln('OK PetstoreClient smoke: BaseUrl=', Client.BaseUrl);
end.
