{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit Dext.Web.Idempotency.Tests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Assertions,
  Dext.Testing.Attributes,
  Dext.Caching,
  Dext.Json,
  Dext.Web.Middleware.Idempotency;

type
  [TestFixture('Dext Web Idempotency')]
  TDextIdempotencyTests = class
  public
    [Test]
    procedure Options_Default_ShouldUseIdempotencyHeader;
    [Test]
    procedure Store_RoundTrip_ShouldPreserveStatusAndBody;
    [Test]
    procedure Builder_ShouldApplyStoreAndDuration;
  end;

implementation

{ TDextIdempotencyTests }

procedure TDextIdempotencyTests.Options_Default_ShouldUseIdempotencyHeader;
var
  Options: TIdempotencyOptions;
begin
  Options := TIdempotencyOptions.Default;
  Should(Options.HeaderName).Be('Idempotency-Key');
  Should(Options.DurationSeconds).Be(86400);
  Should(Length(Options.Methods)).Be(3);
end;

procedure TDextIdempotencyTests.Store_RoundTrip_ShouldPreserveStatusAndBody;
var
  Store: ICacheStore;
  Cached: TCachedResponse;
  Json: string;
  Loaded: string;
  RoundTrip: TCachedResponse;
begin
  Store := TMemoryCacheStore.Create;
  Cached.StatusCode := 201;
  Cached.ContentType := 'application/json';
  Cached.Body := '{"ok":true}';
  Json := TDextJson.Serialize<TCachedResponse>(Cached);
  Store.SetValue('idem:abc', Json, 60);
  Should(Store.TryGet('idem:abc', Loaded)).BeTrue;
  RoundTrip := TDextJson.Deserialize<TCachedResponse>(Loaded);
  Should(RoundTrip.StatusCode).Be(201);
  Should(RoundTrip.Body).Be('{"ok":true}');
end;

procedure TDextIdempotencyTests.Builder_ShouldApplyStoreAndDuration;
var
  Builder: TIdempotencyBuilder;
  Options: TIdempotencyOptions;
  Store: ICacheStore;
begin
  Store := TMemoryCacheStore.Create;
  Builder := TIdempotencyBuilder.Create;
  Options := Builder.Store(Store).DurationSeconds(120).HeaderName('X-Idem').Build;
  Should(Options.DurationSeconds).Be(120);
  Should(Options.HeaderName).Be('X-Idem');
  Should(Assigned(Options.Store)).BeTrue;
end;

end.
