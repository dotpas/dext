# REST Client

The `Dext.Net` module provides a modern, fluent, and high-performance HTTP client for Delphi. It is built on top of the native `THttpClient` but adds robust connection pooling, automatic serialization, and a developer-friendly API inspired by modern frameworks like Refit and RestSharp.

## Generate from OpenAPI

For a typed call surface from an OpenAPI 3 JSON document, use the CLI MVP:

```bash
dext generate client -i openapi.json -o ApiClient.pas
```

The generated record wraps `TRestClient` / `Request` builders. Details: [CLI Commands](../09-cli/commands.md#generate-client-generate-client).

## Installation

The REST Client is part of the `Dext.Net` package. Ensure your project references the following units:

```pascal
uses
  Dext.Net.RestClient,
  Dext.Net.RestRequest,
  Dext.Threading.Async;
```

## Basic Usage

The `TRestClient` record provides a fluent interface for making HTTP requests. Use `Create` to initialize it with a base URL, and then chain methods to build and execute the request.

```pascal
var
  LClient: TRestClient;
begin
  LClient := TRestClient.Create('https://api.example.com');
  
  LClient.Get('/users/1')
    .OnComplete(
      procedure(Res: IRestResponse)
      begin
        Writeln('Status: ', Res.StatusCode); // 200
        Writeln('Body: ', Res.ContentString);
      end)
    .Start;
end;
```

> [!NOTE]
> `TRestClient` is a lightweight record. It uses a shared, thread-safe connection pool internally, so you can create instances cheaply without worrying about socket exhaustion.

## Making Requests

### Request Builders

The fluent API supports all standard HTTP verbs:

```pascal
Client.Get('/resource');
Client.Post('/resource');
Client.Put('/resource');
Client.Delete('/resource');
Client.Patch('/resource');
```

#### Builder Mode (`Request`)

While direct methods like `Get`, `Post`, etc., are ideal for quick requests, Dext provides the `.Request` portal for complex constructions. This separates the *execution intent* from the *request configuration*.

```pascal
Client.Request
  .Post('/users')
  .Header('X-Custom', 'Value')
  .QueryParam('debug', 'true')
  .Body(LMyDto)
  .Execute<TResponse>
  .OnComplete(...)
  .Start;
```

### Adding Headers and Query Parameters

You can easily add headers and query parameters using the builder pattern:

```pascal
Client.Get('/search')
  .Header('Authorization', 'Bearer my-token')
  .Header('X-Custom-Header', 'Value')
  .QueryParam('q', 'delphi')
  .QueryParam('page', '1')
  .Start;
```

### Conditional Query Parameters

When building URLs, you often need to omit optional parameters (like filters or searches) or apply default values. Dext provides three ergonomic, **zero-allocation** helpers to handle this fluently:

#### `QueryParamIfNotEmpty(const AName, AValue: string)`
Adds the query parameter only when the value is not empty and not entirely whitespace. It executes in-place to avoid heap allocations.

```pascal
Client.Request.Get('/v1/products')
  .QueryParamIfNotEmpty('search', SearchStr) // Skipped if SearchStr is '' or '   '
  .Start;
```

#### `QueryParam(const AName, AValue, ADefault: string)` (Overload)
Uses `AValue` if it is not empty/blank. If `AValue` is blank, it falls back to `ADefault` (trimmed). If both are blank, it skips the parameter entirely.

```pascal
Client.Request.Get('/v1/users')
  .QueryParam('page', PageStr, '1') // Uses '1' if PageStr is empty/blank
  .Start;
```

#### `QueryParamIf(const AName, AValue: string; AInclude: Boolean)`
Adds the parameter only if the boolean condition `AInclude` is `True`.

```pascal
Client.Request.Get('/v1/reports')
  .QueryParamIf('deleted', 'true', ShowDeleted) // Added only if ShowDeleted is True
  .Start;
```

#### `QueryParam(const AName, AValue: string; AInclude: Boolean)` (Overload)
Alternatively, you can use the overloaded `QueryParam` with a third boolean argument for compact, RestSharp-style conditional logic. The parameter is added only if `AInclude` is `True`.

```pascal
Client.Request.Get('/v1/reports')
  .QueryParam('deleted', 'true', ShowDeleted) // Added only if ShowDeleted is True
  .Start;
```


### Request Body

For `POST` and `PUT` requests, you can provide a body:

**JSON Body (Automatic Serialization)**
```pascal
var
  LUser: TUser;
begin
  LUser := TUser.Create('John Doe');
  try
    Client.Post('/users')
      .Body(LUser) // Automatically serialized to JSON
      .Start;
  finally
    LUser.Free;
  end;
end;
```

**Raw String Body**
```pascal
Client.Post('/data')
  .JsonBody('{"name": "test"}')
  .Start;
```

**Stream Body**
```pascal
Client.Post('/upload')
  .Body(LFileStream)
  .Start;
```

#### Configuring Content-Type

By default, when you submit a request with a body, the client automatically defaults to JSON (`application/json`). You can customize the `Content-Type` header using either the fluent `ContentType` method with the `TDextContentType` enum, or one of the built-in shorthand methods:

```pascal
// Using the enum
Client.Post('/data', BodyStream)
  .ContentType(TDextContentType.ctFormUrlEncoded)
  .Start;

// Using shorthand methods
Client.Post('/data', BodyStream)
  .ContentTypeForm // application/x-www-form-urlencoded
  .Start;
```

The supported content types and their shorthand equivalents are:

| Enum Value | Shorthand Method | Header Value |
| :--- | :--- | :--- |
| `ctJson` | `ContentTypeJson` | `application/json` |
| `ctXml` | `ContentTypeXml` | `application/xml` |
| `ctFormUrlEncoded` | `ContentTypeForm` | `application/x-www-form-urlencoded` |
| `ctMultipartFormData` | `ContentTypeMultipart` | `multipart/form-data` |
| `ctBinary` | `ContentTypeBinary` | `application/octet-stream` |
| `ctText` | `ContentTypePlainText` | `text/plain` |

#### Multipart / Form Data

To send files or fields in a `multipart/form-data` request, use the form-data fluent helpers. If the receiving API requires specific MIME types for individual fields (such as `application/json` for a settings payload), you can pass an optional content-type parameter to `AddFormField`:

```pascal
Client.Request
  .Post('/submit')
  // Add standard form fields
  .AddFormField('name', 'John Doe')
  // Add a field with a specific Content-Type
  .AddFormField('query', '{"IsTrue":true}', 'application/json')
  // Add files
  .AddFile('avatar', 'C:\path\to\avatar.png', 'image/png')
  .Execute
  .Start;
```

#### Record and Collection Support

Dext REST Client natively supports **records** and **arrays of records** as DTOs, eliminating the need to manually manage memory for simple objects.

```pascal
type
  TUserRecord = record
    Id: Integer;
    Name: string;
  end;

var
  LUser: TUserRecord;
begin
  // Send a record
  Client.Post<TUserRecord>('/users', LUser).Start;
  
  // Send a list of records (TArray)
  var LUsers: TArray<TUserRecord>;
  Client.Request.Post('/users/batch')
    .BodyArray<TUserRecord>(LUsers)
    .Execute
    .Start;
end;
```

## Handling Responses

You can handle responses as raw strings, streams, or typed objects.

### Success Verification

The `IRestResponse` provides the `IsSuccess` property to quickly check if the status code is within the success range (200-299).

```pascal
Client.Get('/users/1')
  .OnComplete(
    procedure(Res: IRestResponse)
    begin
      if Res.IsSuccess then
        Writeln('Operation successful!')
      else
        Writeln('Failed: ', Res.StatusCode);
    end)
  .Start;
```

### Typed Responses (Deserialization)

Use `Get<T>`, `Post<T>`, etc., or `.Execute<T>` to automatically deserialize the JSON response into a Delphi object or record.

```pascal
  .Get<TUser>('/users/1') // Returns TAsyncBuilder<TUser>
  .OnComplete(
    procedure(User: TUser)
    begin
      Writeln('User: ', User.Name);
    end)
  .Start;
```

## Asynchronous & Cancellation

The client is fully integrated with `Dext.Threading.Async`.

### Synchronous Execution

If you need to block the current thread and wait for the result (e.g., in a console application or background worker), use `.Await`.

```pascal
var Res := Client.Get<TUser>('/users/1')
  .Await; // Blocks thread until complete
```

### Chaining Operations

```pascal
Client.Get<TToken>('/auth/token')
  .ThenBy<TUser>(
    function(Token: TToken): TUser
    begin
      // Use token to get user profile
      Result := Client.Get('/profile')
        .Header('Authorization', Token.AccessToken)
        .Execute<TUser> // Or use Get<TUser> directly if no headers needed
        .Await; // Synchronous wait inside async task
    end)
  .OnComplete(procedure(User: TUser) ... )
  .Start;
```

### Cancellation

Pass a `ICancellationToken` to cancel long-running requests.

```pascal
var
  LTokenSource: ICancellationTokenSource;
begin
  LTokenSource := TCancellationTokenSource.Create;
  
  Client.Get('/long-process')
    .Cancellation(LTokenSource.Token)
    .Start;
    
  // ... later ...
  LTokenSource.Cancel;
end;
```

## Connection Pooling

The `Dext.Net` client uses a high-performance, thread-safe connection pool (`TConnectionPool`). 

- **Efficient Reuse**: Native `THttpClient` instances are reused, avoiding the overhead of creating new TCP connections and SSL handshakes for every request.
- **Thread Safety**: The pool is fully thread-safe. You can share `TRestClient` instances or create new ones across multiple threads without manual locking.
- **Automatic Cleanup**: Stale connections are automatically managed.

## Redirects and certificates

The client does not follow HTTP redirects by default. Certificate errors are rejected unless you call `IgnoreCertificateErrors`. Indy TLS allows TLS 1.2 only.

## Authentication

The client supports pluggable authentication providers via `IAuthenticationProvider`.

```pascal
// Bearer Token
Client.Auth(TBearerAuthProvider.Create('my-jwt-token'));

// Basic Auth
Client.Auth(TBasicAuthProvider.Create('user', 'password'));

// API Key
Client.Auth(TApiKeyAuthProvider.Create('X-API-Key', '12345'));
```

## Legacy Delphi Compatibility and Indy Fallback

To ensure compatibility with older versions of Delphi (Delphi XE2 to XE7), which do not feature the native `System.Net.HttpClient` framework (introduced in XE8), `Dext.Net` includes an **Automatic Fallback Mechanism using Indy** (`TIdHTTP`).

### How It Works

The framework detects the Delphi compiler version and the availability of `System.Net` at compile-time:
- For **Delphi XE8 or higher**, the default HTTP engine is `TDextNetHttpEngine` (based on `System.Net.HttpClient`).
- For **Delphi XE2 to XE7**, the engine automatically falls back to `TDextIndyHttpEngine` (based on Indy's `TIdHTTP`).

You can also explicitly force Indy usage even on modern Delphi compilers by defining the global compiler directive `DEXT_FORCE_INDY`.

### OpenSSL Dependency

When utilizing Indy fallback (either on legacy IDE versions or when forced via directive), HTTPS requests (TLS/SSL) require the OpenSSL dynamic libraries to be present in the application's executable directory or system library path:

- **Windows**: `ssleay32.dll` and `libeay32.dll`
- **Linux/Android/macOS**: System-installed native OpenSSL libraries.

> [!WARNING]
> Without the correct OpenSSL binaries placed alongside the application, any HTTPS request executed using the Indy fallback will raise an SSL runtime exception. Make sure to ship these dependencies when targeting legacy IDEs.

