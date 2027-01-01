namespace Origo.Bifrost.Maventa;

using System.Environment.Configuration;
using System.Utilities;

/// <summary>
/// The only HTTP adapter of Bifrost Maventa. Requests go only to the fixed Maventa host of the connection's environment,
/// over HTTPS, with a bounded timeout and bounded response size. Any 3xx answer is refused without reading, storing or
/// caching the answer and without a retry or follow-up call. Business Central cannot switch automatic redirects off, so this
/// adapter refuses redirect answers; it cannot prove that the platform sent no redirect request (see .claude/CLAUDE.md).
/// Retries happen only for 429, 500, 503 and transport failures of retryable (read) calls, at most 3 attempts.
/// Only the invoice document read (ReadInvoiceDocument) gets every final HTTP answer back, with status and content type, instead of an error here.
/// A request that Business Central refused because Allow HttpClient Requests is off for the app is refused at once with BlockedErr, without retry.
/// A transport failure reports "timeout" only when the measured time reached the timeout; a faster failure reports "no connection".
/// Credentials and response bodies are never written to an error, a log or telemetry.
/// </summary>
codeunit 10075951 "Maventa HTTP ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;
    Permissions = tabledata "NAV App Setting" = R;

    var
        WebhookMayHaveLeft: Boolean;
        TestHostTok: Label 'https://ax-stage.maventa.com', Locked = true;
        ProductionHostTok: Label 'https://ax.maventa.com', Locked = true;
        UnknownTypeTxt: Label 'unknown', Comment = 'is-IS=óþekkt';
        TypeCharsTok: Label 'abcdefghijklmnopqrstuvwxyz0123456789!#$&^_.+-', Locked = true;
        BillingTestHostTok: Label 'https://bling-stage.maventa.com', Locked = true;
        BillingTestOnlyErr: Label 'Billing reports are available only in the Test environment until the production release of Bifrost Maventa.', Comment = 'is-IS=Reikningsskýrslur eru aðeins í boði í Prófunarumhverfi þar til útgáfa Bifrost Maventa í raunumhverfi liggur fyrir.';
        ValidatorTestHostTok: Label 'https://validator-stage.maventa.com', Locked = true;
        ValidatorProductionHostTok: Label 'https://validator.maventa.com', Locked = true;
        FormContentTypeTok: Label 'application/x-www-form-urlencoded', Locked = true;
        RetryAfterTok: Label 'Retry-After', Locked = true;
        BearerTok: Label 'Bearer %1', Locked = true;
        TimeoutRangeErr: Label 'The timeout must be between 1 and %1 milliseconds.', Comment = '%1 = the upper limit in milliseconds, is-IS=Tímamörkin verða að vera á bilinu 1 til %1 millisekúndur.';
        MaxFileRangeErr: Label 'The largest file size must be between 1 and %1 bytes.', Comment = '%1 = the upper limit in bytes, is-IS=Hámarksstærð skrár verður að vera á bilinu 1 til %1 bæti.';
        HostNotAllowedErr: Label 'The address is not an allowed Maventa address. Requests go only to the fixed Maventa host of the environment, over HTTPS.', Comment = 'is-IS=Slóðin er ekki leyfð Maventa-slóð. Beiðnir fara aðeins á fasta Maventa-hýsil umhverfisins, um HTTPS.';
        RedirectRefusedErr: Label 'Maventa answered with a redirect (HTTP %1). The answer was refused and not read; no further request was made. Check the environment of the connection and try again later.', Comment = '%1 = HTTP status code, is-IS=Maventa svaraði með framvísun (HTTP %1). Svarinu var hafnað og það ekki lesið; engin frekari beiðni var send. Athugaðu umhverfi tengingarinnar og reyndu aftur síðar.';
        BlockedErr: Label 'The Business Central environment blocked the request to Maventa. Allow outgoing HTTP requests for Bifrost Maventa in Extension Management and try again.', Comment = 'is-IS=Business Central-umhverfið hindraði beiðnina til Maventa. Leyfðu HTTP-beiðnir út fyrir Bifröst Maventa í Viðbótastjórnun og reyndu aftur.';
        TooLargeErr: Label 'The answer from Maventa is larger than the limit of %1 bytes and was refused.', Comment = '%1 = the limit in bytes, is-IS=Svarið frá Maventa er stærra en mörkin %1 bæti og því var hafnað.';
        UnknownBodySizeErr: Label 'The size of the answer from Maventa could not be verified. The answer was refused without decoding it.', Comment = 'is-IS=Ekki tókst að staðfesta stærð svarsins frá Maventa. Svarinu var hafnað án þess að afkóða það.';
        UnavailableErr: Label 'Maventa could not be reached after %1 attempts (last answer: %2). Try again later.', Comment = '%1 = number of attempts, %2 = HTTP status code, timeout or no connection, is-IS=Ekki náðist í Maventa eftir %1 tilraunir (síðasta svar: %2). Reyndu aftur síðar.';
        TimeoutTxt: Label 'timeout', Comment = 'is-IS=tímamörk';
        NoConnectionTxt: Label 'no connection', Comment = 'is-IS=engin tenging';
        RetryAfterTooLongErr: Label 'Maventa asked to wait %1 seconds before the next attempt, which is longer than the limit of %2 seconds. Try again later.', Comment = '%1 = seconds asked, %2 = limit in seconds, is-IS=Maventa bað um %1 sekúndna bið fyrir næstu tilraun, sem er lengra en mörkin %2 sekúndur. Reyndu aftur síðar.';

    /// <summary>Sends company webhook JSON reads or writes to the fixed host; writes are never retried.</summary>
    [NonDebuggable]
    internal procedure SendWebhook(Environment: Enum "Maventa Environment ori"; Method: Text; Path: Text; Body: SecretText; HasBody: Boolean; AccessToken: SecretText; TimeoutMs: Integer; PublicBodyPart: Text; var StatusCode: Integer; var ResponseText: Text): Integer
    begin
        if not ((Method = 'GET') and (Path = '/v1/company/notifications')) and not ((Method = 'POST') and (Path = '/v1/company/notifications')) and not ((Method = 'DELETE') and Path.StartsWith('/v1/company/notifications/')) then
            Error(HostNotAllowedErr);
        WebhookMayHaveLeft := false;
        exit(SendTyped(BaseUrl(Environment), Method, Path, Body, HasBody, AccessToken, true, TimeoutMs, Method = 'GET', PublicBodyPart, 'application/json', StatusCode, ResponseText));
    end;

    /// <summary>The default and upper limit of the HTTP timeout: 30,000 milliseconds.</summary>
    /// <returns>Integer. 30000.</returns>
    procedure DefaultTimeout(): Integer
    begin
        exit(30000);
    end;

    /// <summary>The default and upper limit of one file: 10,485,760 bytes (10 MiB).</summary>
    /// <returns>Integer. 10485760.</returns>
    procedure DefaultMaxFileBytes(): Integer
    begin
        exit(10485760);
    end;

    /// <summary>The fixed limit of one call: 26,214,400 bytes (25 MiB).</summary>
    /// <returns>Integer. 26214400.</returns>
    procedure MaxCallBytes(): Integer
    begin
        exit(26214400);
    end;

    /// <summary>The largest number of attempts of a retryable call, including the first one.</summary>
    /// <returns>Integer. 3.</returns>
    procedure MaxAttempts(): Integer
    begin
        exit(3);
    end;

    /// <summary>Refuses a timeout that is zero, negative or above 30,000 milliseconds.</summary>
    /// <param name="TimeoutMs">The timeout in milliseconds.</param>
    procedure CheckTimeout(TimeoutMs: Integer)
    begin
        if (TimeoutMs < 1) or (TimeoutMs > DefaultTimeout()) then
            Error(TimeoutRangeErr, DefaultTimeout());
    end;

    /// <summary>Refuses a largest file size that is zero, negative or above 10,485,760 bytes.</summary>
    /// <param name="MaxFileBytes">The largest file size in bytes.</param>
    procedure CheckMaxFileBytes(MaxFileBytes: Integer)
    begin
        if (MaxFileBytes < 1) or (MaxFileBytes > DefaultMaxFileBytes()) then
            Error(MaxFileRangeErr, DefaultMaxFileBytes());
    end;

    /// <summary>Returns the fixed AutoXChange base address of an environment.</summary>
    /// <param name="Environment">The Maventa environment.</param>
    /// <returns>Text. The base address, without a trailing slash.</returns>
    procedure BaseUrl(Environment: Enum "Maventa Environment ori"): Text
    begin
        case Environment of
            Environment::Test:
                exit(TestHostTok);
            Environment::Production:
                exit(ProductionHostTok);
        end;
    end;

    /// <summary>Returns the fixed Validator base address of an environment (M2).</summary>
    /// <param name="Environment">The Maventa environment.</param>
    /// <returns>Text. The base address, without a trailing slash.</returns>
    procedure ValidatorBaseUrl(Environment: Enum "Maventa Environment ori"): Text
    begin
        case Environment of
            Environment::Test:
                exit(ValidatorTestHostTok);
            Environment::Production:
                exit(ValidatorProductionHostTok);
        end;
    end;

    /// <summary>Tells whether an address is on the fixed HTTPS Validator host of the environment.</summary>
    /// <param name="Environment">The Maventa environment.</param>
    /// <param name="Url">The full address.</param>
    /// <returns>Boolean. True when the address starts with the fixed Validator host followed by a slash.</returns>
    procedure IsAllowedValidatorUrl(Environment: Enum "Maventa Environment ori"; Url: Text): Boolean
    begin
        exit(Url.StartsWith(ValidatorBaseUrl(Environment) + '/') and (StrPos(Url, '@') = 0) and (StrPos(Url, '\') = 0));
    end;

    /// <summary>Tells whether an address is on the fixed HTTPS host of the environment.</summary>
    /// <param name="Environment">The Maventa environment.</param>
    /// <param name="Url">The full address.</param>
    /// <returns>Boolean. True when the address starts with the fixed host followed by a slash.</returns>
    procedure IsAllowedUrl(Environment: Enum "Maventa Environment ori"; Url: Text): Boolean
    begin
        exit(Url.StartsWith(BaseUrl(Environment) + '/') and (StrPos(Url, '@') = 0) and (StrPos(Url, '\') = 0));
    end;

    /// <summary>
    /// Sends one request to the fixed Maventa host of the environment and returns the status and the answer body.
    /// A 3xx answer, an address outside the host or an answer above the call limit is refused with an error; the body is then not read or returned.
    /// </summary>
    /// <param name="Environment">The environment, already read back from the connection.</param>
    /// <param name="Method">GET or POST.</param>
    /// <param name="Path">The path below the host, starting with a slash.</param>
    /// <param name="FormBody">The form-encoded body (only when HasBody).</param>
    /// <param name="HasBody">True when the request has a body.</param>
    /// <param name="AccessToken">The bearer token (only when HasToken).</param>
    /// <param name="HasToken">True when the request carries a bearer token.</param>
    /// <param name="TimeoutMs">The timeout in milliseconds, 1 to 30,000.</param>
    /// <param name="Retryable">True for reads: 429, 500, 503 and transport failures are retried, at most 3 attempts.</param>
    /// <param name="PublicBodyPart">The non-secret part of the body (for example grant type and scope), passed to the internal test seam only.</param>
    /// <param name="StatusCode">Receives the final HTTP status code.</param>
    /// <param name="ResponseText">Receives the final answer body.</param>
    /// <returns>Integer. The number of HTTP requests this call sent.</returns>
    [NonDebuggable]
    procedure Send(Environment: Enum "Maventa Environment ori"; Method: Text; Path: Text; FormBody: SecretText; HasBody: Boolean; AccessToken: SecretText; HasToken: Boolean; TimeoutMs: Integer; Retryable: Boolean; PublicBodyPart: Text; var StatusCode: Integer; var ResponseText: Text) Requests: Integer
    begin
        exit(SendTyped(BaseUrl(Environment), Method, Path, FormBody, HasBody, AccessToken, HasToken, TimeoutMs, Retryable, PublicBodyPart, FormContentTypeTok, StatusCode, ResponseText));
    end;

    /// <summary>
    /// Sends one bearer-token GET to the fixed Billing API host (bling-stage.maventa.com, Test only). No caller-controlled host or scope.
    /// </summary>
    /// <param name="Environment">The environment, already read back from the connection. Only Test is allowed.</param>
    /// <param name="Path">The path below the host, starting with a slash.</param>
    /// <param name="AccessToken">The bearer token.</param>
    /// <param name="TimeoutMs">The timeout in milliseconds, 1 to 30,000.</param>
    /// <param name="StatusCode">Receives the final HTTP status code.</param>
    /// <param name="ResponseText">Receives the final answer body.</param>
    /// <returns>Integer. The number of HTTP requests this call sent.</returns>
    [NonDebuggable]
    procedure SendBilling(Environment: Enum "Maventa Environment ori"; Path: Text; AccessToken: SecretText; TimeoutMs: Integer; var StatusCode: Integer; var ResponseText: Text): Integer
    var
        EmptyBody: SecretText;
    begin
        if Environment <> Environment::Test then
            Error(BillingTestOnlyErr);
        exit(SendTyped(BillingTestHostTok, 'GET', Path, EmptyBody, false, AccessToken, true, TimeoutMs, true, '', FormContentTypeTok, StatusCode, ResponseText));
    end;

    /// <summary>
    /// Sends one multipart/form-data file upload (part name file) to the fixed Validator host of the environment, with the bearer token.
    /// Same host, redirect, size, retry (429, 500, 503, transport) and secret rules as Send.
    /// </summary>
    /// <param name="Environment">The environment, already read back from the connection.</param>
    /// <param name="Path">The path below the Validator host, starting with a slash.</param>
    /// <param name="MultipartBody">The complete multipart body.</param>
    /// <param name="Boundary">The boundary used in the body.</param>
    /// <param name="AccessToken">The bearer token.</param>
    /// <param name="TimeoutMs">The timeout in milliseconds, 1 to 30,000.</param>
    /// <param name="StatusCode">Receives the final HTTP status code.</param>
    /// <param name="ResponseText">Receives the final answer body.</param>
    /// <returns>Integer. The number of HTTP requests this call sent.</returns>
    [NonDebuggable]
    procedure SendValidate(Environment: Enum "Maventa Environment ori"; Path: Text; MultipartBody: SecretText; Boundary: Text; AccessToken: SecretText; TimeoutMs: Integer; var StatusCode: Integer; var ResponseText: Text): Integer
    begin
        exit(SendTyped(ValidatorBaseUrl(Environment), 'POST', Path, MultipartBody, true, AccessToken, true, TimeoutMs, true, 'content-type=multipart/form-data;part=file', 'multipart/form-data; boundary=' + Boundary, StatusCode, ResponseText));
    end;

    /// <summary>Sends one non-retryable onboarding write using its provider-declared content type.</summary>
    [NonDebuggable]
    procedure SendCreate(Environment: Enum "Maventa Environment ori"; Path: Text; Body: SecretText; ContentType: Text; PublicBodyPart: Text; var StatusCode: Integer; var ResponseText: Text) Requests: Integer
    var
        EmptyToken: SecretText;
    begin
        if not (Path in ['/v1/users', '/v1/companies']) then
            Error(HostNotAllowedErr);
        exit(SendTyped(BaseUrl(Environment), 'POST', Path, Body, true, EmptyToken, false, DefaultTimeout(), false, PublicBodyPart, ContentType, StatusCode, ResponseText));
    end;

    /// <summary>Sends one JSON authorization write with a bearer token. Only the two authorization paths are allowed and the write is never retried.</summary>
    /// <param name="Environment">The connection environment.</param>
    /// <param name="Path">/v1/company/authorization or /v1/companies/authorizations.</param>
    /// <param name="Body">The JSON body.</param>
    /// <param name="AccessToken">The company:write bearer token.</param>
    /// <param name="PublicBodyPart">A description of the body without e-mail, reference or ids.</param>
    /// <param name="StatusCode">The HTTP status.</param>
    /// <param name="ResponseText">The response body.</param>
    /// <returns>Integer. The number of requests sent.</returns>
    [NonDebuggable]
    procedure SendAuthorization(Environment: Enum "Maventa Environment ori"; Path: Text; Body: SecretText; AccessToken: SecretText; PublicBodyPart: Text; var StatusCode: Integer; var ResponseText: Text) Requests: Integer
    begin
        if not (Path in ['/v1/company/authorization', '/v1/companies/authorizations']) then
            Error(HostNotAllowedErr);
        exit(SendTyped(BaseUrl(Environment), 'POST', Path, Body, true, AccessToken, true, DefaultTimeout(), false, PublicBodyPart, 'application/json', StatusCode, ResponseText));
    end;

    [NonDebuggable]
    local procedure SendTyped(HostUrl: Text; Method: Text; Path: Text; FormBody: SecretText; HasBody: Boolean; AccessToken: SecretText; HasToken: Boolean; TimeoutMs: Integer; Retryable: Boolean; PublicBodyPart: Text; ContentType: Text; var StatusCode: Integer; var ResponseText: Text) : Integer
    var
        BinaryBody: Codeunit "Temp Blob";
    begin
        exit(SendTypedContent(HostUrl, Method, Path, FormBody, HasBody, AccessToken, HasToken, TimeoutMs, Retryable,
            PublicBodyPart, ContentType, BinaryBody, StatusCode, ResponseText));
    end;

    /// <summary>Sends the exact persisted invoice bytes once as multipart data; writes never use the adapter retry loop.</summary>
    internal procedure SendInvoice(Environment: Enum "Maventa Environment ori"; var File: Codeunit "Temp Blob"; FileName: Text; InvoiceId: Guid; Route: JsonObject; AccessToken: SecretText; TimeoutMs: Integer; var StatusCode: Integer; var ResponseText: Text)
    var
        Multipart: Codeunit "Temp Blob";
        InStr: InStream;
        OutStr: OutStream;
        Boundary: Text;
        CRLF: Text[2];
        Empty: SecretText;
        Routes: JsonArray;
        RouteValue: JsonToken;
    begin
        CRLF[1] := 13;
        CRLF[2] := 10;
        Boundary := 'bift' + DelChr(Format(InvoiceId, 0, 4), '=', '-');
        Multipart.CreateOutStream(OutStr, TextEncoding::UTF8);
        WritePart(OutStr, Boundary, 'uuid', LowerCase(Format(InvoiceId, 0, 4)), CRLF);
        WritePart(OutStr, Boundary, 'format', 'PEPPOLBIS30', CRLF);
        WritePart(OutStr, Boundary, 'recipient_type', 'b2b', CRLF);
        WritePart(OutStr, Boundary, 'recipient_eia', Route.GetText('recipientAddress'), CRLF);
        WritePart(OutStr, Boundary, 'recipient_operator', Route.GetText('recipientOperator'), CRLF);
        Routes := Route.GetArray('disabledRoutes');
        foreach RouteValue in Routes do
            WritePart(OutStr, Boundary, 'disabled_routes[]', RouteValue.AsValue().AsText(), CRLF);
        OutStr.WriteText('--' + Boundary + CRLF + 'Content-Disposition: form-data; name="file"; filename="' + FileName + '"' + CRLF +
            'Content-Type: application/xml' + CRLF + CRLF);
        File.CreateInStream(InStr);
        CopyStream(OutStr, InStr);
        OutStr.WriteText(CRLF + '--' + Boundary + '--' + CRLF);
        OnBeforeInvoiceSend(Multipart, Boundary);
        SendTypedContent(BaseUrl(Environment), 'POST', '/v1/invoices', Empty, true, AccessToken, true, TimeoutMs, false,
            'invoice=' + LowerCase(Format(InvoiceId, 0, 4)), 'multipart/form-data; boundary=' + Boundary, Multipart, StatusCode, ResponseText);
    end;

    local procedure WritePart(var OutStr: OutStream; Boundary: Text; Name: Text; Value: Text; CRLF: Text)
    begin
        OutStr.WriteText('--' + Boundary + CRLF + 'Content-Disposition: form-data; name="' + Name + '"' + CRLF + CRLF + Value + CRLF);
    end;

    [InternalEvent(false)]
    local procedure OnBeforeInvoiceSend(var Multipart: Codeunit "Temp Blob"; Boundary: Text)
    begin
    end;

    [NonDebuggable]
    local procedure SendTypedContent(HostUrl: Text; Method: Text; Path: Text; FormBody: SecretText; HasBody: Boolean; AccessToken: SecretText; HasToken: Boolean; TimeoutMs: Integer; Retryable: Boolean; PublicBodyPart: Text; ContentType: Text; var BinaryBody: Codeunit "Temp Blob"; var StatusCode: Integer; var ResponseText: Text) : Integer
    var
        Download: Codeunit "Temp Blob";
        AnswerType: Text;
    begin
        exit(SendContentCore(HostUrl, Method, Path, FormBody, HasBody, AccessToken, HasToken, TimeoutMs, Retryable,
            PublicBodyPart, ContentType, BinaryBody, StatusCode, ResponseText, false, 0, Download, false, AnswerType));
    end;

    /// <summary>Retrieves bounded binary content on a fixed invoice path, preserving every byte.</summary>
    internal procedure ReadInvoiceFile(Setup: Record "Maventa Setup ori"; Path: Text; AccessToken: SecretText; var StatusCode: Integer; var File: Codeunit "Temp Blob")
    var
        BinaryBody: Codeunit "Temp Blob";
        Empty: SecretText;
        ResponseText: Text;
        AnswerType: Text;
    begin
        CheckMaxFileBytes(Setup."Max File Bytes");
        SendContentCore(BaseUrl(Setup.Environment), 'GET', Path, Empty, false, AccessToken, true, Setup."Timeout Milliseconds", true,
            '', '', BinaryBody, StatusCode, ResponseText, true, Setup."Max File Bytes", File, false, AnswerType);
    end;

    /// <summary>
    /// Reads an invoice document like ReadInvoiceFile, but hands every final HTTP answer back to the caller with its status and
    /// safe content type. The body is read only for status 200.
    /// </summary>
    internal procedure ReadInvoiceDocument(Setup: Record "Maventa Setup ori"; Path: Text; AccessToken: SecretText; var StatusCode: Integer; var ContentType: Text; var File: Codeunit "Temp Blob")
    var
        BinaryBody: Codeunit "Temp Blob";
        Empty: SecretText;
        ResponseText: Text;
        AnswerType: Text;
    begin
        CheckMaxFileBytes(Setup."Max File Bytes");
        Clear(File);
        SendContentCore(BaseUrl(Setup.Environment), 'GET', Path, Empty, false, AccessToken, true, Setup."Timeout Milliseconds", true,
            '', '', BinaryBody, StatusCode, ResponseText, true, Setup."Max File Bytes", File, true, AnswerType);
        ContentType := SafeContentType(AnswerType);
    end;

    /// <summary>
    /// Keeps only a well-formed type/subtype of at most 100 characters; anything else is reported as unknown. A comma means several
    /// header values, so it is checked before the parameters are cut off.
    /// </summary>
    local procedure SafeContentType(Value: Text): Text
    var
        Result: Text;
        Parts: List of [Text];
    begin
        if Value.Contains(',') then
            exit(UnknownTypeTxt);
        if Value.Contains(';') then
            Value := CopyStr(Value, 1, StrPos(Value, ';') - 1);
        Result := LowerCase(Value.Trim());
        if StrLen(Result) > 100 then
            exit(UnknownTypeTxt);
        Parts := Result.Split('/');
        if Parts.Count() <> 2 then
            exit(UnknownTypeTxt);
        if (Parts.Get(1) = '') or (Parts.Get(2) = '') then
            exit(UnknownTypeTxt);
        if DelChr(Parts.Get(1) + Parts.Get(2), '=', TypeCharsTok) <> '' then
            exit(UnknownTypeTxt);
        exit(Result);
    end;

    /// <summary>Joins all Content-Type values with a comma, also empty ones, so that several values stay visible to SafeContentType.</summary>
    local procedure RawContentType(Response: HttpResponseMessage) Result: Text
    var
        Headers: HttpHeaders;
        Values: List of [Text];
        Index: Integer;
    begin
        Response.Content.GetHeaders(Headers);
        if not Headers.Contains('Content-Type') then
            exit;
        Headers.GetValues('Content-Type', Values);
        for Index := 1 to Values.Count() do begin
            if Index > 1 then
                Result += ',';
            Result += Values.Get(Index);
        end;
    end;

    /// <summary>Issues one approved reroute PUT; the transport never retries a write.</summary>
    internal procedure RerouteInvoice(Setup: Record "Maventa Setup ori"; Path: Text; Payload: Text; AccessToken: SecretText; var StatusCode: Integer; var ResponseText: Text)
    var
        Body: SecretText;
    begin
        Body := Payload;
        SendTyped(BaseUrl(Setup.Environment), 'PUT', Path, Body, true, AccessToken, true, Setup."Timeout Milliseconds", false,
            '', 'application/json', StatusCode, ResponseText);
    end;

    [NonDebuggable]
    local procedure SendContentCore(HostUrl: Text; Method: Text; Path: Text; FormBody: SecretText; HasBody: Boolean; AccessToken: SecretText; HasToken: Boolean; TimeoutMs: Integer; Retryable: Boolean; PublicBodyPart: Text; ContentType: Text; var BinaryBody: Codeunit "Temp Blob"; var StatusCode: Integer; var ResponseText: Text; DownloadBinary: Boolean; MaxFileBytes: Integer; var Download: Codeunit "Temp Blob"; ReturnFinalAnswer: Boolean; var AnswerType: Text) Requests: Integer
    var
        BinaryStream: InStream;
        Client: HttpClient;
        Request: HttpRequestMessage;
        Response: HttpResponseMessage;
        Content: HttpContent;
        RequestHeaders: HttpHeaders;
        ContentHeaders: HttpHeaders;
        Url: Text;
        LastAnswer: Text;
        MockBody: Text;
        MockRetryAfter: Text;
        MockContentType: Text;
        Sent: Boolean;
        Handled: Boolean;
        FailureHandled: Boolean;
        HttpAllowed: Boolean;
        RetryAfterSeconds: Integer;
        Attempt: Integer;
        SendStart: DateTime;
        ElapsedMs: BigInteger;
    begin
        CheckTimeout(TimeoutMs);
        Url := HostUrl + Path;
        if not (Url.StartsWith(HostUrl + '/') and (StrPos(Url, '@') = 0) and (StrPos(Url, '\') = 0)) then
            Error(HostNotAllowedErr);
        StatusCode := 0;
        ResponseText := '';

        for Attempt := 1 to MaxAttempts() do begin
            Clear(Client);
            Clear(Request);
            Clear(Response);
            Clear(Content);
            Client.Timeout(TimeoutMs);
            Request.Method(Method);
            Request.SetRequestUri(Url);
            Request.GetHeaders(RequestHeaders);
            RequestHeaders.TryAddWithoutValidation('Accept', 'application/json');
            if HasToken then
                RequestHeaders.Add('Authorization', SecretStrSubstNo(BearerTok, AccessToken));
            if HasBody then begin
                if BinaryBody.HasValue() then begin
                    BinaryBody.CreateInStream(BinaryStream);
                    Content.WriteFrom(BinaryStream);
                end else
                    Content.WriteFrom(FormBody);
                Content.GetHeaders(ContentHeaders);
                ContentHeaders.Clear();
                ContentHeaders.Add('Content-Type', ContentType);
                Request.Content(Content);
            end;

            Requests += 1;
            Handled := false;
            MockContentType := '';
            SendStart := CurrentDateTime();
            OnBeforeSendRequest(Method, Url, PublicBodyPart, HasToken, Sent, StatusCode, MockBody, MockRetryAfter, MockContentType, Handled);
            WebhookMayHaveLeft := true;
            if not Handled then begin
                Sent := Client.Send(Request, Response);
                if Sent then begin
                    if Response.IsBlockedByEnvironment() then begin
                        WebhookMayHaveLeft := false;
                        Error(BlockedErr);
                    end;
                    StatusCode := Response.HttpStatusCode();
                end;
            end;
            if Sent then begin
                if ReturnFinalAnswer then
                    if Handled then
                        AnswerType := MockContentType
                    else
                        AnswerType := RawContentType(Response);
                if (StatusCode >= 300) and (StatusCode <= 399) then begin
                    if ReturnFinalAnswer then
                        exit(Requests);
                    Error(RedirectRefusedErr, StatusCode);
                end;
                LastAnswer := Format(StatusCode);
                if not (Retryable and IsRetryableStatus(StatusCode)) then begin
                    if Handled then
                        Response.Content.WriteFrom(MockBody);
                    if DownloadBinary then begin
                        if (not ReturnFinalAnswer) or (StatusCode = 200) then
                            ReadBinaryBody(Response, MaxFileBytes, Download);
                    end else
                        ReadBody(Response, ResponseText);
                    exit(Requests);
                end;
                if Handled then
                    RetryAfterSeconds := ParseRetryAfter(MockRetryAfter)
                else
                    RetryAfterSeconds := GetRetryAfter(Response);
            end else begin
                ElapsedMs := CurrentDateTime() - SendStart;
                HttpAllowed := true;
                FailureHandled := false;
                OnTransportFailure(TimeoutMs, ElapsedMs, HttpAllowed, FailureHandled);
                if (not FailureHandled) and (not Handled) then
                    HttpAllowed := IsHttpAllowed();
                if not HttpAllowed then begin
                    WebhookMayHaveLeft := false;
                    Error(BlockedErr);
                end;
                LastAnswer := TransportFailureAnswer(ElapsedMs, TimeoutMs);
                RetryAfterSeconds := -1;
                if not Retryable then
                    Error(UnavailableErr, Attempt, LastAnswer);
            end;

            if Attempt < MaxAttempts() then begin
                if ReturnFinalAnswer and Sent and (RetryAfterSeconds > MaxRetryAfterSeconds()) then
                    exit(Requests);
                Wait(RetryAfterSeconds, Attempt);
            end;
        end;
        if ReturnFinalAnswer and Sent then
            exit(Requests);
        Error(UnavailableErr, MaxAttempts(), LastAnswer);
    end;

    /// <summary>True when the last webhook request may have left BC; a blocked request is known not to have left.</summary>
    internal procedure WebhookRequestMayHaveLeft(): Boolean
    begin
        exit(WebhookMayHaveLeft);
    end;

    /// <summary>
    /// Tells whether Business Central allows this app to send HTTP requests (Allow HttpClient Requests in Extension Management).
    /// Unknown counts as allowed: without read permission on NAV App Setting, without a row for the app or when the read fails, it returns true and never raises a permission error.
    /// </summary>
    /// <returns>Boolean. False only when the app's row is read and Allow HttpClient Requests is off.</returns>
    procedure IsHttpAllowed(): Boolean
    var
        AppSetting: Record "NAV App Setting";
        Allowed: Boolean;
    begin
        if not AppSetting.ReadPermission() then
            exit(true);
        if not TryReadHttpAllowed(Allowed) then
            exit(true);
        exit(Allowed);
    end;

    [TryFunction]
    local procedure TryReadHttpAllowed(var Allowed: Boolean)
    var
        AppSetting: Record "NAV App Setting";
        Module: ModuleInfo;
    begin
        Allowed := true;
        NavApp.GetCurrentModuleInfo(Module);
        if AppSetting.Get(Module.Id()) then
            Allowed := AppSetting."Allow HttpClient Requests";
    end;

    /// <summary>The answer word of a transport failure: "timeout" when the elapsed time reached the timeout, else "no connection". No tolerance.</summary>
    /// <param name="ElapsedMs">The measured time of the failed attempt in milliseconds.</param>
    /// <param name="TimeoutMs">The timeout of the attempt in milliseconds.</param>
    /// <returns>Text. The translated word for the last answer of UnavailableErr.</returns>
    procedure TransportFailureAnswer(ElapsedMs: BigInteger; TimeoutMs: Integer): Text
    begin
        if ElapsedMs >= TimeoutMs then
            exit(TimeoutTxt);
        exit(NoConnectionTxt);
    end;

    /// <summary>Tells whether an HTTP status may be retried for a read: 429, 500 and 503.</summary>
    /// <param name="StatusCode">The HTTP status code.</param>
    /// <returns>Boolean. True for 429, 500 and 503.</returns>
    procedure IsRetryableStatus(StatusCode: Integer): Boolean
    begin
        exit(StatusCode in [429, 500, 503]);
    end;

    /// <summary>Refuses responses above the raw byte cap before text decoding, even without Content-Length.</summary>
    /// <param name="Response">The HTTP response.</param>
    /// <param name="ResponseText">Receives the decoded body only when within the cap.</param>
    [NonDebuggable]
    procedure ReadBody(Response: HttpResponseMessage; var ResponseText: Text)
    var
        ContentHeaders: HttpHeaders;
        Values: List of [Text];
        BodyStream: InStream;
        Length: BigInteger;
    begin
        ResponseText := '';
        Response.Content.GetHeaders(ContentHeaders);
        if ContentHeaders.Contains('Content-Length') then begin
            ContentHeaders.GetValues('Content-Length', Values);
            if Values.Count() > 0 then
                if Evaluate(Length, Values.Get(1), 9) then
                    if Length > MaxCallBytes() then
                        Error(TooLargeErr, MaxCallBytes());
        end;
        Response.Content.ReadAs(BodyStream);
        // HttpContent exposes the buffered raw stream length, also for chunked UTF-8 responses.
        Length := BodyStream.Length();
        if Length < 0 then
            Error(UnknownBodySizeErr);
        if Length > MaxCallBytes() then
            Error(TooLargeErr, MaxCallBytes());
        // Decode only after proving the complete raw byte length is within the cap.
        Response.Content.ReadAs(ResponseText);
    end;

    local procedure ReadBinaryBody(Response: HttpResponseMessage; MaxFileBytes: Integer; var File: Codeunit "Temp Blob")
    var
        Input: InStream;
        Output: OutStream;
    begin
        Response.Content.ReadAs(Input);
        if Input.Length() < 0 then
            Error(UnknownBodySizeErr);
        if Input.Length() > MaxFileBytes then
            Error(TooLargeErr, MaxFileBytes);
        Clear(File);
        File.CreateOutStream(Output);
        CopyStream(Output, Input);
    end;

    local procedure GetRetryAfter(Response: HttpResponseMessage): Integer
    var
        Headers: HttpHeaders;
        Values: List of [Text];
    begin
        Headers := Response.Headers();
        if not Headers.Contains(RetryAfterTok) then
            exit(-1);
        Headers.GetValues(RetryAfterTok, Values);
        if Values.Count() = 0 then
            exit(-1);
        exit(ParseRetryAfter(Values.Get(1)));
    end;

    local procedure ParseRetryAfter(Value: Text): Integer
    var
        Seconds: Integer;
    begin
        if Value.Trim() = '' then
            exit(-1);
        if not Evaluate(Seconds, Value.Trim(), 9) then
            exit(-1);
        if Seconds < 0 then
            exit(-1);
        exit(Seconds);
    end;

    local procedure Wait(RetryAfterSeconds: Integer; Attempt: Integer)
    begin
        if RetryAfterSeconds > MaxRetryAfterSeconds() then
            Error(RetryAfterTooLongErr, RetryAfterSeconds, MaxRetryAfterSeconds());
        if RetryAfterSeconds >= 0 then
            Sleep(RetryAfterSeconds * 1000)
        else
            Sleep(Attempt * 1000 + Random(250));
    end;

    /// <summary>
    /// Internal test seam (visible only to Bifrost Maventa - Tests): a subscriber can answer a request instead of the network,
    /// so the adapter's host, redirect, retry, size and secret rules run against synthetic answers. Never raised with a credential.
    /// </summary>
    /// <param name="Method">The HTTP method.</param>
    /// <param name="Url">The full address on the fixed host.</param>
    /// <param name="PublicBodyPart">The non-secret part of the body.</param>
    /// <param name="HasToken">True when the request carries a bearer token.</param>
    /// <param name="Sent">Set to false to simulate a transport failure or timeout.</param>
    /// <param name="StatusCode">The simulated HTTP status.</param>
    /// <param name="Body">The simulated answer body.</param>
    /// <param name="RetryAfter">The simulated Retry-After header value.</param>
    /// <param name="ContentType">The simulated Content-Type header value; empty means no header.</param>
    /// <param name="Handled">Set to true when the subscriber answered.</param>
    [InternalEvent(false)]
    local procedure OnBeforeSendRequest(Method: Text; Url: Text; PublicBodyPart: Text; HasToken: Boolean; var Sent: Boolean; var StatusCode: Integer; var Body: Text; var RetryAfter: Text; var ContentType: Text; var Handled: Boolean)
    begin
    end;

    /// <summary>
    /// Internal test seam (visible only to Bifrost Maventa - Tests): raised when an attempt was not sent. A subscriber can set the measured
    /// time and whether HTTP is allowed, so the blocked, no-connection and timeout paths run without the network or the extension setting.
    /// </summary>
    /// <param name="TimeoutMs">The timeout of the attempt in milliseconds.</param>
    /// <param name="ElapsedMs">The measured time of the attempt; a subscriber may change it.</param>
    /// <param name="HttpAllowed">True by default; set to false to simulate a request blocked by the environment.</param>
    /// <param name="Handled">Set to true when the subscriber decided HttpAllowed; otherwise a native send reads the extension setting.</param>
    [InternalEvent(false)]
    local procedure OnTransportFailure(TimeoutMs: Integer; var ElapsedMs: BigInteger; var HttpAllowed: Boolean; var Handled: Boolean)
    begin
    end;

    local procedure MaxRetryAfterSeconds(): Integer
    begin
        exit(60);
    end;
}
