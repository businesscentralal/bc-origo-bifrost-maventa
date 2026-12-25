namespace Origo.Bifrost.Maventa.Test;

using Origo.Bifrost;
using Origo.Bifrost.Maventa;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>
/// M1a (issue #3): isolated customer and partner connections, the HTTP/token adapter and payload-bound approvals.
/// HTTP answers come from the adapter's internal test seam (OnBeforeSendRequest; HttpClientHandler is OnPrem-only and the app is Cloud),
/// so the host, redirect, retry, size, scope and secret rules run against synthetic answers; keys and tokens are synthetic test-only values.
/// Product rights come from the real sets MAV Admin ori and MAV PtnrAdmin ori through Permissions Mock, never SUPER.
/// </summary>
codeunit 99602 "Mav M1a Tests ori"
{
    Subtype = Test;
    TestPermissions = Restrictive;
    TestHttpRequestPolicy = BlockOutboundRequests;
    EventSubscriberInstance = Manual;

    var
        Assert: Codeunit "Library Assert";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        PermissionsMock: Codeunit "Permissions Mock";
        MockStatus: List of [Integer];
        MockBody: List of [Text];
        MockRetryAfter: List of [Text];
        CallPaths: List of [Text];
        CallMethods: List of [Text];
        CallBodies: List of [Text];
        CallCount: Integer;
        ConfirmAnswer: Boolean;
        Bound: Boolean;
        UserKeyTok: Label 'bift-test-user-key-0001', Locked = true;
        VendorKeyTok: Label 'bift-test-vendor-key-0001', Locked = true;
        TokenTok: Label 'bift-test-token-value-0001', Locked = true;
        TokenGlobalTok: Label '{"access_token":"bift-test-token-value-0001","token_type":"bearer","expires_in":3600,"scope":"global"}', Locked = true;
        TokenNoScopeTok: Label '{"access_token":"bift-test-token-value-0001","token_type":"bearer","expires_in":3600}', Locked = true;
        TokenNarrowTok: Label '{"access_token":"bift-test-token-value-0001","token_type":"bearer","expires_in":3600,"refresh_token":"BIFT-EXAMPLE","scope":"company:read"}', Locked = true;
        TokenExtraTok: Label '{"access_token":"bift-test-token-value-0001","token_type":"bearer","expires_in":3600,"scope":"global company:write"}', Locked = true;
        BroadScopesTok: Label 'global company:read company:write lookup invoice:send invoice:receive document:send document:receive validate analysis partner:lookups partner:invoice_delivery_actions billing:reports', Locked = true;
        CurrentTok: Label '{"user":{"id":"00000000-0000-0000-0000-000000000001","first_name":"BIFT-EXAMPLE","last_name":"BIFT-EXAMPLE","email":"bift-test-example-invalid"},"company":{"bid":"BIFT-EXAMPLE","name":"BIFT-EXAMPLE","country":"IS","vat":"BIFT-EXAMPLE","id":"00000000-0000-0000-0000-000000000002","wizard_done":false,"disabled":false},"scopes":["global"]}', Locked = true;
        ErrorWithTokenTok: Label '{"code":"invalid_client","message":"bad key bift-test-user-key-0001 token bift-test-token-value-0001"}', Locked = true;
        CodeIsTokenTok: Label '{"code":"bift-test-token-value-0001","message":"x"}', Locked = true;
        CanonicalTok: Label '{"operation":"Maventa.Test.Write","amount":1}', Locked = true;
        ChangedCanonicalTok: Label '{"operation":"Maventa.Test.Write","amount":2}', Locked = true;
        TokenPathTok: Label '/oauth2/token', Locked = true;
        CurrentPathTok: Label '/oauth2/current', Locked = true;

    // ---------------------------------------------------------------- AC1: separate setups, no credential returned

    /// <summary>AC1 happy: customer and partner secret codes live in separate C/ and P/ namespaces; the rows hold no key value.</summary>
    [Test]
    procedure M1a_AC1_SeparateSecretNamespaces()
    var
        MaventaSetup: Record "Maventa Setup ori";
        PartnerSetup: Record "Maventa Partner Setup ori";
    begin
        SetPermissions('MAV Admin ori', 'MAV PtnrAdmin ori');
        CreateCustomer('X1');
        CreatePartner('X1');
        MaventaSetup.Get('X1');
        PartnerSetup.Get('X1');
        Assert.AreEqual('C/X1/USER', MaventaSetup."User Secret Code", 'Customer user key code.');
        Assert.AreEqual('C/X1/VENDOR', MaventaSetup."Vendor Secret Code", 'Customer vendor key code.');
        Assert.AreEqual('C/X1/TOKEN', MaventaSetup."Token Secret Code", 'Customer token code.');
        Assert.AreEqual('P/X1/USER', PartnerSetup."User Secret Code", 'Partner user key code.');
        Assert.AreEqual('P/X1/TOKEN', PartnerSetup."Token Secret Code", 'Partner token code.');
        Assert.IsFalse(MaventaSetup.Enabled, 'A new connection starts disabled.');
        Assert.AreEqual(MaventaSetup."Receiving Owner"::Disabled, MaventaSetup."Receiving Owner", 'Receiving starts Disabled.');
        Assert.IsFalse(MaventaSetup."Acknowledge Enabled", 'Acknowledge starts off.');
        Assert.AreEqual(MaventaSetup.Environment::Test, MaventaSetup.Environment, 'A new connection starts in Test.');
        Assert.AreEqual(30000, MaventaSetup."Timeout Milliseconds", 'Default timeout.');
        Assert.AreEqual(10485760, MaventaSetup."Max File Bytes", 'Default file limit.');
        Assert.IsTrue(MaventaSetup."Credential Revision" > 0, 'Storing keys raises the credential revision.');
    end;

    /// <summary>AC1 happy: customer Test Connection makes exactly POST /oauth2/token with scope global and GET /oauth2/current, and returns no credential.</summary>
    [Test]
    procedure M1a_AC1_CustomerTestConnection_Happy()
    var
        MaventaSetup: Record "Maventa Setup ori";
        MaventaToken: Codeunit "Maventa Token ori";
        Result: Text;
    begin
        SetPermissions('MAV Admin ori', '');
        CreateCustomer('C1');
        Enqueue(200, TokenGlobalTok, '');
        Enqueue(200, CurrentTok, '');
        Result := MaventaToken.TestConnection(false, 'C1');
        Assert.AreEqual(2, CallCount, 'Exactly two provider calls.');
        Assert.AreEqual('POST', CallMethods.Get(1), 'Token call method.');
        Assert.IsTrue(CallPaths.Get(1).EndsWith('https://ax-stage.maventa.com' + TokenPathTok) or (CallPaths.Get(1) = 'https://ax-stage.maventa.com' + TokenPathTok), 'Token call path: ' + CallPaths.Get(1));
        Assert.IsTrue(CallBodies.Get(1).Contains('scope=global'), 'The token request asks for the scope global.');
        Assert.IsTrue(CallBodies.Get(1).Contains('grant_type=client_credentials'), 'Client credentials grant.');
        Assert.AreEqual('GET', CallMethods.Get(2), 'Current call method.');
        Assert.AreEqual('https://ax-stage.maventa.com' + CurrentPathTok, CallPaths.Get(2), 'Current call path.');
        AssertNoSecret(Result);
        Assert.IsTrue(Result.Contains('C1'), 'The result names the connection.');
        MaventaSetup.Get('C1');
        Assert.AreEqual('global', MaventaSetup."Token Scopes", 'The token is cached for the requested scope set.');
        Assert.IsTrue(MaventaSetup."Token Expires At" > CurrentDateTime(), 'The token expiry is stored.');
    end;

    /// <summary>AC2 cache: a second Test Connection reuses the cached token (one more call, no token call).</summary>
    [Test]
    procedure M1a_AC2_TokenCached()
    var
        MaventaToken: Codeunit "Maventa Token ori";
    begin
        SetPermissions('MAV Admin ori', '');
        CreateCustomer('C2');
        Enqueue(200, TokenGlobalTok, '');
        Enqueue(200, CurrentTok, '');
        Enqueue(200, CurrentTok, '');
        MaventaToken.TestConnection(false, 'C2');
        MaventaToken.TestConnection(false, 'C2');
        Assert.AreEqual(3, CallCount, 'The second test reuses the cached token.');
        Assert.AreEqual('https://ax-stage.maventa.com' + CurrentPathTok, CallPaths.Get(3), 'Third call reads the account.');
    end;

    /// <summary>AC2 renewal: a token that expires within 60 seconds is renewed before use.</summary>
    [Test]
    procedure M1a_AC2_TokenRenewedWithin60Seconds()
    var
        MaventaSetup: Record "Maventa Setup ori";
        MaventaToken: Codeunit "Maventa Token ori";
    begin
        SetPermissions('MAV Admin ori', '');
        CreateCustomer('C3');
        Enqueue(200, TokenGlobalTok, '');
        Enqueue(200, TokenGlobalTok, '');
        MaventaToken.GetToken(false, 'C3', 'global');
        MaventaSetup.Get('C3');
        MaventaSetup."Token Expires At" := CurrentDateTime() + 30000;
        MaventaSetup.Modify();
        MaventaToken.GetToken(false, 'C3', 'global');
        Assert.AreEqual(2, CallCount, 'A token expiring within 60 seconds is renewed.');
    end;

    /// <summary>AC2 renewal: changed credentials (new key) invalidate the cached token.</summary>
    [Test]
    procedure M1a_AC2_CredentialChangeInvalidatesToken()
    var
        MaventaSetup: Record "Maventa Setup ori";
        MaventaToken: Codeunit "Maventa Token ori";
    begin
        SetPermissions('MAV Admin ori', '');
        CreateCustomer('C4');
        Enqueue(200, TokenGlobalTok, '');
        Enqueue(200, TokenGlobalTok, '');
        MaventaToken.GetToken(false, 'C4', 'global');
        MaventaToken.StoreKey(false, 'C4', false, SecretText.SecretStrSubstNo(UserKeyTok + '-new'));
        MaventaSetup.Get('C4');
        Assert.AreEqual(0DT, MaventaSetup."Token Expires At", 'A new key clears the token cache.');
        MaventaToken.GetToken(false, 'C4', 'global');
        Assert.AreEqual(2, CallCount, 'A new token is acquired after a credential change.');
    end;

    // ---------------------------------------------------------------- AC2: scope policy (ruling 7801823304)

    /// <summary>Scope ruling: a missing requested scope (narrow fixture company:read) is refused and nothing is cached; no account read follows.</summary>
    [Test]
    procedure M1a_AC2_MissingScopeRefused()
    var
        MaventaSetup: Record "Maventa Setup ori";
        MaventaToken: Codeunit "Maventa Token ori";
    begin
        SetPermissions('MAV Admin ori', '');
        CreateCustomer('S1');
        Enqueue(200, TokenNarrowTok, '');
        asserterror MaventaToken.TestConnection(false, 'S1');
        Assert.ExpectedError(ExpectedErrorText('did not grant the requested scope global', 'veitti ekki umbeðnu heimildina global'));
        AssertNoSecret(GetLastErrorText());
        Assert.AreEqual(1, CallCount, 'No account read after a refused token.');
        MaventaSetup.Get('S1');
        Assert.AreEqual(0DT, MaventaSetup."Token Expires At", 'A refused token is not cached.');
    end;

    /// <summary>Scope ruling: an unexplained extra scope is refused and the token is not cached.</summary>
    [Test]
    procedure M1a_AC2_ExtraScopeRefused()
    var
        MaventaSetup: Record "Maventa Setup ori";
        MaventaToken: Codeunit "Maventa Token ori";
    begin
        SetPermissions('MAV Admin ori', '');
        CreateCustomer('S2');
        Enqueue(200, TokenExtraTok, '');
        asserterror MaventaToken.GetToken(false, 'S2', 'global');
        Assert.ExpectedError(ExpectedErrorText('granted scopes that were not requested (company:write)', 'veitti heimildir sem ekki var beðið um (company:write)'));
        MaventaSetup.Get('S2');
        Assert.AreEqual('', MaventaSetup."Token Scopes", 'A refused token is not cached.');
    end;

    /// <summary>Scope ruling: an answer without scope counts as the requested set (RFC 6749, 5.1).</summary>
    [Test]
    procedure M1a_AC2_OmittedScopeIsRequested()
    var
        MaventaSetup: Record "Maventa Setup ori";
        MaventaToken: Codeunit "Maventa Token ori";
    begin
        SetPermissions('MAV Admin ori', '');
        CreateCustomer('S3');
        Enqueue(200, TokenNoScopeTok, '');
        MaventaToken.GetToken(false, 'S3', 'global');
        MaventaSetup.Get('S3');
        Assert.AreEqual('global', MaventaSetup."Token Scopes", 'Omitted scope is the requested set.');
    end;

    /// <summary>Scope ruling: the observed broad test-server answer is valid against its own broad request and refused against global.</summary>
    [Test]
    procedure M1a_AC2_ObservedBroadFixture()
    var
        MaventaToken: Codeunit "Maventa Token ori";
        Missing: Text;
        Extra: Text;
        Broad: Text;
    begin
        SetPermissions('MAV Admin ori', '');
        Broad := MaventaToken.NormalizeScopes(BroadScopesTok);
        Assert.IsTrue(MaventaToken.CheckGrantedScopes(Broad, Broad, Missing, Extra), 'The broad answer matches its broad request.');
        Assert.IsFalse(MaventaToken.CheckGrantedScopes('global', Broad, Missing, Extra), 'The broad answer does not match the global request.');
        Assert.AreEqual('', Missing, 'global is granted.');
        Assert.IsTrue(Extra.Contains('company:write'), 'The extras are named.');
        CreateCustomer('S4');
        Enqueue(200, '{"access_token":"bift-test-token-value-0001","token_type":"bearer","expires_in":3600,"scope":"' + BroadScopesTok + '"}', '');
        MaventaToken.GetToken(false, 'S4', BroadScopesTok);
        Assert.AreEqual(1, CallCount, 'One token call.');
    end;

    /// <summary>Documented global aliases work for both connection kinds, including redundant literal global.</summary>
    [Test]
    procedure M1a_AC2_DocumentedAliases()
    var
        MaventaSetup: Record "Maventa Setup ori";
        PartnerSetup: Record "Maventa Partner Setup ori";
        MaventaToken: Codeunit "Maventa Token ori";
    begin
        SetPermissions('MAV Admin ori', 'MAV PtnrAdmin ori');
        CreateCustomer('XALIAS');
        CreatePartner('XALIAS');
        Enqueue(200, TokenGlobalTok.Replace('"scope":"global"', '"scope":"company:read document:receive document:send lookup"'), '');
        Enqueue(200, CurrentTok, '');
        Enqueue(200, TokenGlobalTok.Replace('"scope":"global"', '"scope":"global company:read"'), '');
        Enqueue(200, CurrentTok, '');
        MaventaToken.TestConnection(false, 'XALIAS');
        MaventaToken.TestConnection(true, 'XALIAS');
        Assert.AreEqual(4, CallCount, 'Both connections accept documented grants and read the account.');
        MaventaSetup.Get('XALIAS');
        PartnerSetup.Get('XALIAS');
        Assert.AreEqual('global', MaventaSetup."Token Scopes", 'Cache remains bound to requested set.');
        Assert.AreEqual('global', PartnerSetup."Token Scopes", 'Partner cache remains bound to requested set.');
    end;

    /// <summary>Alias normalization requires every grant, rejects broader aliases and accepts exact documented equivalence.</summary>
    [Test]
    procedure M1a_AC2_AliasBoundaries()
    var
        MaventaToken: Codeunit "Maventa Token ori";
        Missing: Text;
        Extra: Text;
    begin
        Assert.IsFalse(MaventaToken.CheckGrantedScopes('global', 'company:read document:receive lookup', Missing, Extra), 'Incomplete expansion is refused.');
        Assert.AreEqual('global', Missing, 'Missing alias is named.');
        Assert.IsTrue(MaventaToken.CheckGrantedScopes('company:read document:receive document:send lookup', 'global', Missing, Extra), 'Reverse equivalence grants exactly the same rights.');
        Assert.IsTrue(MaventaToken.CheckGrantedScopes('company', 'company:write company:read', Missing, Extra), 'Company alias expands exactly.');
        Assert.IsFalse(MaventaToken.CheckGrantedScopes('company:read', 'company', Missing, Extra), 'A broader alias is refused.');
        Assert.AreEqual('company:write', Extra, 'Additional authority is identified.');
        Assert.IsTrue(MaventaToken.CheckGrantedScopes('eui', 'eui:open company:read company:write lookup receivables:assignments document:send document:receive invoice:receive invoice:send analysis', Missing, Extra), 'EUI alias expands exactly.');
        Assert.IsFalse(MaventaToken.CheckGrantedScopes('global', '', Missing, Extra), 'Empty grant is refused.');
    end;

    // ---------------------------------------------------------------- AC2: transport rules

    /// <summary>Redirect ruling: a 3xx answer is refused with no retry and no follow-up call, and nothing is cached.</summary>
    [Test]
    procedure M1a_AC2_RedirectRefused()
    var
        MaventaSetup: Record "Maventa Setup ori";
        MaventaToken: Codeunit "Maventa Token ori";
    begin
        SetPermissions('MAV Admin ori', '');
        CreateCustomer('R1');
        Enqueue(302, TokenGlobalTok, '');
        Enqueue(200, TokenGlobalTok, '');
        asserterror MaventaToken.TestConnection(false, 'R1');
        Assert.ExpectedError(ExpectedErrorText('redirect (HTTP 302)', 'framvísun (HTTP 302)'));
        Assert.AreEqual(1, CallCount, 'No retry and no follow-up call after a redirect answer.');
        MaventaSetup.Get('R1');
        Assert.AreEqual(0DT, MaventaSetup."Token Expires At", 'The redirect answer is not read or cached.');
    end;

    /// <summary>Edge/recovery: a read retries 503 and 429 (Retry-After) and then succeeds; at most 3 attempts.</summary>
    [Test]
    procedure M1a_AC2_RetryTransient()
    var
        MaventaToken: Codeunit "Maventa Token ori";
    begin
        SetPermissions('MAV Admin ori', '');
        CreateCustomer('R2');
        Enqueue(503, '', '');
        Enqueue(429, '', '1');
        Enqueue(200, TokenGlobalTok, '');
        Enqueue(200, CurrentTok, '');
        MaventaToken.TestConnection(false, 'R2');
        Assert.AreEqual(4, CallCount, 'Two retries, then the token and the account read.');
    end;

    /// <summary>Edge/recovery: retries stop after 3 attempts with an actionable error.</summary>
    [Test]
    procedure M1a_AC2_RetryBounded()
    var
        MaventaToken: Codeunit "Maventa Token ori";
    begin
        SetPermissions('MAV Admin ori', '');
        CreateCustomer('R3');
        Enqueue(500, '', '0');
        Enqueue(503, '', '0');
        Enqueue(503, '', '0');
        Enqueue(200, TokenGlobalTok, '');
        asserterror MaventaToken.GetToken(false, 'R3', 'global');
        Assert.ExpectedError(ExpectedErrorText('after 3 attempts', 'eftir 3 tilraunir'));
        Assert.AreEqual(3, CallCount, 'At most 3 attempts.');
    end;

    /// <summary>Secret boundary: a 400 is not retried and a key or token in the error body never reaches the error text.</summary>
    [Test]
    procedure M1a_AC2_ErrorBodySecretNotShown()
    var
        MaventaToken: Codeunit "Maventa Token ori";
    begin
        SetPermissions('MAV Admin ori', '');
        CreateCustomer('E1');
        Enqueue(400, ErrorWithTokenTok, '');
        asserterror MaventaToken.GetToken(false, 'E1', 'global');
        Assert.ExpectedError(ExpectedErrorText('HTTP 400, code invalid_client', 'HTTP 400, kóði invalid_client'));
        AssertNoSecret(GetLastErrorText());
        Assert.AreEqual(1, CallCount, '400 is not retried.');
    end;

    /// <summary>Secret boundary: a code field that carries a secret is replaced by "none".</summary>
    [Test]
    procedure M1a_AC2_SecretInCodeNotShown()
    var
        MaventaToken: Codeunit "Maventa Token ori";
    begin
        SetPermissions('MAV Admin ori', '');
        CreateCustomer('E2');
        Enqueue(401, CodeIsTokenTok, '');
        asserterror MaventaToken.GetToken(false, 'E2', 'global');
        Assert.ExpectedError(ExpectedErrorText('code none', 'kóði enginn'));
        AssertNoSecret(GetLastErrorText());
    end;

    /// <summary>Individual synthetic keys/tokens are suppressed in both error fields and on both token and account paths.</summary>
    [Test]
    procedure M1a_AC2_SingleCredentialEchoes()
    var
        MaventaToken: Codeunit "Maventa Token ori";
        Echo: Text;
        FieldName: Text;
        Echoes: List of [Text];
        Fields: List of [Text];
    begin
        SetPermissions('MAV Admin ori', 'MAV PtnrAdmin ori');
        CreateCustomer('XECHO');
        CreatePartner('XECHO');
        Echoes.Add(TokenTok);
        Echoes.Add(UserKeyTok);
        Echoes.Add(VendorKeyTok);
        Echoes.Add('00000000-0000-0000-0000-000000000003');
        Fields.Add('code');
        Fields.Add('error');
        foreach Echo in Echoes do begin
            Enqueue(200, '{"access_token":"x","token_type":"bearer","expires_in":3600,"scope":"global company:write ' + Echo + '"}', '');
            asserterror MaventaToken.GetToken(false, 'XECHO', 'global');
            Assert.ExpectedError(ExpectedErrorText('(company:write 1 unrecognized)', '(company:write 1 óþekkt)'));
            Assert.IsFalse(GetLastErrorText().Contains(Echo), 'An extra scope word does not echo the value.');
            foreach FieldName in Fields do begin
                Assert.AreEqual(ExpectedErrorText('none', 'enginn'), MaventaToken.SanitizedCode('{"' + FieldName + '":"' + Echo + '"}'), 'Single credential-shaped field is suppressed.');
                Enqueue(400, '{"' + FieldName + '":"' + Echo + '"}', '');
                asserterror MaventaToken.GetToken(false, 'XECHO', 'global');
                Assert.ExpectedError(ExpectedErrorText('code none', 'kóði enginn'));
                Assert.IsFalse(GetLastErrorText().Contains(Echo), 'Customer token failure does not echo the value.');
                MaventaToken.StoreKey(true, 'XECHO', false, SecretText.SecretStrSubstNo(UserKeyTok));
                Enqueue(200, TokenGlobalTok, '');
                Enqueue(400, '{"' + FieldName + '":"' + Echo + '"}', '');
                asserterror MaventaToken.TestConnection(true, 'XECHO');
                Assert.ExpectedError(ExpectedErrorText('code none', 'kóði enginn'));
                Assert.IsFalse(GetLastErrorText().Contains(Echo), 'Partner account failure does not echo the value.');
            end;
        end;
        Assert.AreEqual('invalid_client', MaventaToken.SanitizedCode('{"error":"invalid_client"}'), 'Recognized OAuth code is retained.');
        Assert.AreEqual(ExpectedErrorText('none', 'enginn'), MaventaToken.SanitizedCode('{"code":"provider_unknown_code"}'), 'Unknown provider codes are suppressed.');
        Assert.AreEqual(ExpectedErrorText('lookup 2 unrecognized', 'lookup 2 óþekkt'), MaventaToken.SafeScopeNames('lookup bift-a bift-b'), 'Only documented scope names are named.');
    end;

    /// <summary>No Content-Length: ASCII exact boundary is accepted; one byte beyond it is refused.</summary>
    [Test]
    procedure M1a_AC2_AsciiByteBoundary()
    var
        MaventaHTTP: Codeunit "Maventa HTTP ori";
    begin
        CheckResponseBytes(PadStr('', MaventaHTTP.MaxCallBytes(), 'a'), false, false);
        CheckResponseBytes(PadStr('', MaventaHTTP.MaxCallBytes() + 1, 'a'), true, false);
    end;

    /// <summary>No Content-Length: multibyte UTF-8 exact boundary is accepted and a single additional byte is refused.</summary>
    [Test]
    procedure M1a_AC2_Utf8ByteBoundary()
    var
        MaventaHTTP: Codeunit "Maventa HTTP ori";
        Body: Text;
    begin
        Body := PadStr('', MaventaHTTP.MaxCallBytes() div 2, 'á');
        CheckResponseBytes(Body, false, false);
        CheckResponseBytes(Body + 'a', true, false);
    end;

    /// <summary>A misleading small Content-Length and embedded zero bytes never bypass the raw byte cap.</summary>
    [Test]
    procedure M1a_AC2_ByteCapUntrustedHeader()
    var
        Zero: Char;
        Body: Text;
    begin
        Zero := 0;
        Body := PadStr('', 14000000, 'á');
        CheckResponseBytes(Format(Zero) + Body, true, true);
    end;

    local procedure CheckResponseBytes(Body: Text; TooLarge: Boolean; SmallHeader: Boolean)
    var
        MaventaHTTP: Codeunit "Maventa HTTP ori";
        Response: HttpResponseMessage;
        Headers: HttpHeaders;
        Result: Text;
    begin
        Response.Content.WriteFrom(Body);
        Response.Content.GetHeaders(Headers);
        if Headers.Contains('Content-Length') then
            Headers.Remove('Content-Length');
        if SmallHeader then
            Headers.Add('Content-Length', '1');
        if TooLarge then begin
            asserterror MaventaHTTP.ReadBody(Response, Result);
            Assert.ExpectedError(ExpectedErrorText('larger than the limit of 26214400 bytes', 'stærra en mörkin 26214400 bæti'));
            Assert.AreEqual('', Result, 'An oversized body is not returned.');
        end else begin
            MaventaHTTP.ReadBody(Response, Result);
            Assert.AreEqual(StrLen(Body), StrLen(Result), 'The exact-byte-boundary body is accepted.');
        end;
    end;

    /// <summary>Secret boundary: a success answer with a token is never returned by Test Connection.</summary>
    [Test]
    procedure M1a_AC2_SuccessBodyTokenNotReturned()
    var
        MaventaToken: Codeunit "Maventa Token ori";
        Result: Text;
    begin
        SetPermissions('MAV Admin ori', '');
        CreateCustomer('E3');
        Enqueue(200, TokenGlobalTok, '');
        Enqueue(200, CurrentTok.Replace('BIFT-EXAMPLE', TokenTok), '');
        Result := MaventaToken.TestConnection(false, 'E3');
        AssertNoSecret(Result);
        Assert.IsFalse(Result.Contains('BIFT-EXAMPLE'), 'No account identifier is returned.');
    end;

    /// <summary>AC2: the environment is read back as Test before HTTP; Production is refused with zero calls and cannot be enabled.</summary>
    [Test]
    procedure M1a_AC2_ProductionRefusedBeforeHttp()
    var
        MaventaSetup: Record "Maventa Setup ori";
        MaventaToken: Codeunit "Maventa Token ori";
    begin
        SetPermissions('MAV Admin ori', '');
        CreateCustomer('P0');
        MaventaSetup.Get('P0');
        MaventaSetup.Validate(Environment, MaventaSetup.Environment::Production);
        MaventaSetup.Modify(true);
        Commit();
        asserterror MaventaToken.TestConnection(false, 'P0');
        Assert.ExpectedError(ExpectedErrorText('is not in the Test environment', 'er ekki í Prófunarumhverfi'));
        Assert.AreEqual(0, CallCount, 'No HTTP outside Test.');
        MaventaSetup.Get('P0');
        asserterror MaventaSetup.Validate(Enabled, true);
        Assert.ExpectedError(ExpectedErrorText('Production environment is not available yet', 'Raunumhverfið er ekki í boði ennþá'));
    end;

    /// <summary>Limits ruling: 30,000 ms and 10,485,760 bytes are accepted; zero, negative and higher values are refused.</summary>
    [Test]
    procedure M1a_AC2_Limits()
    var
        MaventaSetup: Record "Maventa Setup ori";
        MaventaHttp: Codeunit "Maventa HTTP ori";
    begin
        SetPermissions('MAV Admin ori', '');
        CreateCustomer('L1');
        MaventaSetup.Get('L1');
        MaventaSetup.Validate("Timeout Milliseconds", 30000);
        MaventaSetup.Validate("Timeout Milliseconds", 1);
        asserterror MaventaSetup.Validate("Timeout Milliseconds", 0);
        Assert.ExpectedError(ExpectedErrorText('between 1 and 30000', 'á bilinu 1 til 30000'));
        asserterror MaventaSetup.Validate("Timeout Milliseconds", -1);
        Assert.ExpectedError(ExpectedErrorText('between 1 and 30000', 'á bilinu 1 til 30000'));
        asserterror MaventaSetup.Validate("Timeout Milliseconds", 30001);
        Assert.ExpectedError(ExpectedErrorText('between 1 and 30000', 'á bilinu 1 til 30000'));
        MaventaSetup.Validate("Max File Bytes", 10485760);
        asserterror MaventaSetup.Validate("Max File Bytes", 0);
        Assert.ExpectedError(ExpectedErrorText('between 1 and 10485760', 'á bilinu 1 til 10485760'));
        asserterror MaventaSetup.Validate("Max File Bytes", 10485761);
        Assert.ExpectedError(ExpectedErrorText('between 1 and 10485760', 'á bilinu 1 til 10485760'));
        Assert.AreEqual(26214400, MaventaHttp.MaxCallBytes(), 'Call limit 25 MiB.');
        Assert.IsTrue(MaventaHttp.IsAllowedUrl(Enum::"Maventa Environment ori"::Test, 'https://ax-stage.maventa.com/oauth2/token'), 'Fixed test host allowed.');
        Assert.IsFalse(MaventaHttp.IsAllowedUrl(Enum::"Maventa Environment ori"::Test, 'http://ax-stage.maventa.com/oauth2/token'), 'Plain HTTP refused.');
        Assert.IsFalse(MaventaHttp.IsAllowedUrl(Enum::"Maventa Environment ori"::Test, 'https://ax-stage.maventa.com.example.invalid/x'), 'Look-alike host refused.');
        Assert.IsFalse(MaventaHttp.IsAllowedUrl(Enum::"Maventa Environment ori"::Test, 'https://ax.maventa.com/oauth2/token'), 'Production host refused for Test.');
    end;

    /// <summary>AC1 recovery: enabling a connection without keys is refused with a next step.</summary>
    [Test]
    procedure M1a_AC1_EnableNeedsKeys()
    var
        MaventaSetup: Record "Maventa Setup ori";
    begin
        SetPermissions('MAV Admin ori', '');
        MaventaSetup.Init();
        MaventaSetup.Code := 'K1';
        MaventaSetup.Insert(true);
        MaventaSetup.Validate("Company Reference", CreateGuid());
        asserterror MaventaSetup.Validate(Enabled, true);
        Assert.ExpectedError(ExpectedErrorText('Set User Key', 'Skrá notandalykil'));
        asserterror MaventaSetup.Rename('K2');
        Assert.ExpectedError(ExpectedErrorText('cannot be renamed', 'Ekki er hægt að endurnefna'));
    end;

    // ---------------------------------------------------------------- AC1 / permission boundary

    /// <summary>AC1: a missing partner setup is an actionable not-configured result, English, with zero HTTP.</summary>
    [Test]
    procedure M1a_AC1_PartnerNotConfigured_1033()
    begin
        VerifyPartnerNotConfigured(1033, 'Open Maventa Partner Setup');
    end;

    /// <summary>AC1: a missing partner setup is an actionable not-configured result, Icelandic, with zero HTTP.</summary>
    [Test]
    procedure M1a_AC1_PartnerNotConfigured_1039()
    begin
        VerifyPartnerNotConfigured(1039, 'Opnaðu Uppsetningu Maventa-samstarfsaðila');
    end;

    /// <summary>Permission boundary: the customer set denies every partner operation with zero HTTP, English.</summary>
    [Test]
    procedure M1a_Perm_CustomerDeniesPartner_1033()
    begin
        VerifyCustomerDeniesPartner(1033, 'MAV PtnrAdmin ori to manage');
    end;

    /// <summary>Permission boundary: the customer set denies every partner operation with zero HTTP, Icelandic.</summary>
    [Test]
    procedure M1a_Perm_CustomerDeniesPartner_1039()
    begin
        VerifyCustomerDeniesPartner(1039, 'Þú þarft heimildasafnið MAV PtnrAdmin ori');
    end;

    /// <summary>Permission boundary: the partner set grants the partner Test Connection (P/ secrets) and denies customer connections.</summary>
    [Test]
    procedure M1a_Perm_PartnerHappyAndDeniesCustomer()
    var
        MaventaToken: Codeunit "Maventa Token ori";
        Result: Text;
    begin
        SetPermissions('MAV PtnrAdmin ori', '');
        CreatePartner('PA');
        Enqueue(200, TokenGlobalTok, '');
        Enqueue(200, CurrentTok, '');
        Result := MaventaToken.TestConnection(true, 'PA');
        Assert.AreEqual(2, CallCount, 'Two partner calls.');
        Assert.IsTrue(CallBodies.Get(1).Contains('scope=global'), 'The partner token request asks for global.');
        AssertNoSecret(Result);
        asserterror MaventaToken.TestConnection(false, 'PA');
        Assert.ExpectedError('MAV Admin ori');
        Assert.AreEqual(2, CallCount, 'No HTTP for a denied customer call.');
    end;

    /// <summary>Permission boundary: MAV Full includes the customer capability and never the partner capability.</summary>
    [Test]
    procedure M1a_Perm_FullRoleIsCustomerOnly()
    var
        MaventaToken: Codeunit "Maventa Token ori";
    begin
        SetPermissions('BIFROST MAVFull ori', '');
        Assert.IsTrue(MaventaToken.HasCustomerCapability(), 'MAV Full includes the customer capability.');
        Assert.IsFalse(MaventaToken.HasPartnerCapability(), 'MAV Full never includes the partner capability.');
        SetPermissions('BIFROST Full ori', '');
        Assert.IsFalse(MaventaToken.HasPartnerCapability(), 'The Foundation Full role never includes the partner capability.');
    end;

    /// <summary>Guard: generic data-record writes to the Maventa control tables are restricted, and secret-reference fields too.</summary>
    [Test]
    procedure M1a_Guard_DataRecordsWriteRestricted()
    var
        WritePolicy: Codeunit "Write Policy ori";
    begin
        Assert.IsTrue(WritePolicy.IsRecordsSetTableWriteRestricted(Database::"Maventa Setup ori"), 'Setup writes are restricted.');
        Assert.IsTrue(WritePolicy.IsRecordsSetTableWriteRestricted(Database::"Maventa Partner Setup ori"), 'Partner setup writes are restricted.');
        Assert.IsTrue(WritePolicy.IsRecordsSetTableWriteRestricted(Database::"Maventa Approval ori"), 'Approval writes are restricted.');
        Assert.IsTrue(WritePolicy.IsFieldWriteRestrictedForDataRecords(Database::"Maventa Approval ori", 10077811), 'Approval State writes are restricted.');
        Assert.IsTrue(WritePolicy.IsFieldWriteRestrictedForDataRecords(Database::"Maventa Setup ori", 10077809), 'Secret reference writes are restricted.');
    end;

    // ---------------------------------------------------------------- AC3: approvals

    /// <summary>AC3 happy: a pending approval binds the payload hash, credential revision and a 15-minute expiry; a person approves and it is consumed once.</summary>
    [Test]
    [HandlerFunctions('ConfirmHandler')]
    procedure M1a_AC3_ApproveAndConsume()
    var
        Approval: Record "Maventa Approval ori";
        ApprovalMgt: Codeunit "Maventa Approval Mgt ori";
        ApprovalId: Guid;
        RequestId: Guid;
    begin
        SetPermissions('MAV Admin ori', '');
        CreateCustomer('A1');
        RequestId := CreateGuid();
        ApprovalId := ApprovalMgt.CreatePending(false, 'A1', 'Maventa.Test.Write', RequestId, 'Synthetic test write', CanonicalTok);
        Commit();
        Approval.Get(ApprovalId);
        Assert.AreEqual(Approval.State::Pending, Approval.State, 'Created pending.');
        Assert.AreEqual(ApprovalMgt.PayloadHash(CanonicalTok), Approval."Payload SHA256", 'Payload hash stored.');
        Assert.AreEqual(64, StrLen(Approval."Payload SHA256"), 'SHA-256 hex.');
        Assert.IsTrue(Approval."Expires At" <= CurrentDateTime() + 900000, 'Expires within 15 minutes.');
        Assert.IsTrue(Approval."Expires At" > CurrentDateTime() + 890000, 'Expires after about 15 minutes.');
        asserterror ApprovalMgt.Consume(false, 'A1', 'Maventa.Test.Write', RequestId, CanonicalTok);
        Assert.ExpectedError(ExpectedErrorText('has no valid approval', 'hefur ekki gilda samþykkt'));
        ConfirmAnswer := true;
        ApprovalMgt.Approve(ApprovalId);
        Approval.Get(ApprovalId);
        Assert.AreEqual(Approval.State::Approved, Approval.State, 'Approved by a person.');
        Assert.AreEqual(UserSecurityId(), Approval."Approved By", 'Approved by the actual user.');
        ApprovalMgt.Consume(false, 'A1', 'Maventa.Test.Write', RequestId, CanonicalTok);
        Approval.Get(ApprovalId);
        Assert.AreEqual(Approval.State::Consumed, Approval.State, 'Consumed.');
        asserterror ApprovalMgt.Consume(false, 'A1', 'Maventa.Test.Write', RequestId, CanonicalTok);
        Assert.ExpectedError(ExpectedErrorText('has no valid approval', 'hefur ekki gilda samþykkt'));
    end;

    /// <summary>AC3 invalid: an approval needs a validated JSON request, an operation and a request id; nothing is created.</summary>
    [Test]
    procedure M1a_AC3_InvalidRequestRefused()
    var
        Approval: Record "Maventa Approval ori";
        ApprovalMgt: Codeunit "Maventa Approval Mgt ori";
    begin
        SetPermissions('MAV Admin ori', '');
        CreateCustomer('A2');
        asserterror ApprovalMgt.CreatePending(false, 'A2', 'Maventa.Test.Write', CreateGuid(), 'x', 'not json');
        Assert.ExpectedError(ExpectedErrorText('validated request as a JSON object', 'staðfesta beiðni sem JSON-hlut'));
        asserterror ApprovalMgt.CreatePending(false, 'A2', '', CreateGuid(), 'x', CanonicalTok);
        Assert.ExpectedError(ExpectedErrorText('needs an operation', 'Samþykkt þarf aðgerð'));
        asserterror ApprovalMgt.CreatePending(false, 'NOPE', 'Maventa.Test.Write', CreateGuid(), 'x', CanonicalTok);
        Assert.ExpectedError(ExpectedErrorText('No Maventa connection NOPE', 'Engin Maventa-tenging NOPE'));
        Approval.SetRange("Connection Code", 'A2');
        Assert.RecordIsEmpty(Approval);
    end;

    /// <summary>AC3 edge: the same request with the same payload returns the same approval; with a changed payload it is refused.</summary>
    [Test]
    procedure M1a_AC3_DuplicateRequest()
    var
        ApprovalMgt: Codeunit "Maventa Approval Mgt ori";
        FirstId: Guid;
        RequestId: Guid;
    begin
        SetPermissions('MAV Admin ori', '');
        CreateCustomer('A3');
        RequestId := CreateGuid();
        FirstId := ApprovalMgt.CreatePending(false, 'A3', 'Maventa.Test.Write', RequestId, 'x', CanonicalTok);
        Assert.AreEqual(FirstId, ApprovalMgt.CreatePending(false, 'A3', 'Maventa.Test.Write', RequestId, 'x', CanonicalTok), 'Same approval for a duplicate request.');
        asserterror ApprovalMgt.CreatePending(false, 'A3', 'Maventa.Test.Write', RequestId, 'x', ChangedCanonicalTok);
        Assert.ExpectedError(ExpectedErrorText('with a different payload', 'með öðrum gögnum'));
    end;

    /// <summary>Person confirmation: a changed payload and changed credentials refuse the approved request.</summary>
    [Test]
    [HandlerFunctions('ConfirmHandler')]
    procedure M1a_AC3_ChangedPayloadOrCredentialRefused()
    var
        ApprovalMgt: Codeunit "Maventa Approval Mgt ori";
        MaventaToken: Codeunit "Maventa Token ori";
        RequestId: Guid;
    begin
        SetPermissions('MAV Admin ori', '');
        CreateCustomer('A4');
        RequestId := CreateGuid();
        ConfirmAnswer := true;
        ApprovalMgt.Approve(ApprovalMgt.CreatePending(false, 'A4', 'Maventa.Test.Write', RequestId, 'x', CanonicalTok));
        Commit();
        asserterror ApprovalMgt.Consume(false, 'A4', 'Maventa.Test.Write', RequestId, ChangedCanonicalTok);
        Assert.ExpectedError(ExpectedErrorText('does not match the approved payload', 'passar ekki við samþykkt gögn'));
        MaventaToken.StoreKey(false, 'A4', true, SecretText.SecretStrSubstNo(VendorKeyTok + '-new'));
        asserterror ApprovalMgt.Consume(false, 'A4', 'Maventa.Test.Write', RequestId, CanonicalTok);
        Assert.ExpectedError(ExpectedErrorText('credentials of connection A4 changed', 'Auðkenni tengingarinnar A4 breyttust'));
    end;

    /// <summary>Person confirmation: a rejected confirmation dialog leaves the approval pending.</summary>
    [Test]
    [HandlerFunctions('ConfirmHandler')]
    procedure M1a_AC3_RejectedDialogRefuses()
    var
        Approval: Record "Maventa Approval ori";
        ApprovalMgt: Codeunit "Maventa Approval Mgt ori";
        ApprovalId: Guid;
    begin
        SetPermissions('MAV Admin ori', '');
        CreateCustomer('A5');
        ApprovalId := ApprovalMgt.CreatePending(false, 'A5', 'Maventa.Test.Write', CreateGuid(), 'x', CanonicalTok);
        Commit();
        ConfirmAnswer := false;
        asserterror ApprovalMgt.Approve(ApprovalId);
        Assert.ExpectedError(ExpectedErrorText('was not confirmed', 'var ekki staðfest'));
        Approval.Get(ApprovalId);
        Assert.AreEqual(Approval.State::Pending, Approval.State, 'Still pending.');
    end;

    /// <summary>Person confirmation: an expired approval cannot be approved (15-minute expiry).</summary>
    [Test]
    procedure M1a_AC3_ExpiredRefused()
    var
        Approval: Record "Maventa Approval ori";
        ApprovalMgt: Codeunit "Maventa Approval Mgt ori";
        ApprovalId: Guid;
    begin
        SetPermissions('MAV Admin ori', '');
        CreateCustomer('A6');
        ApprovalId := ApprovalMgt.CreatePending(false, 'A6', 'Maventa.Test.Write', CreateGuid(), 'x', CanonicalTok);
        LowerPermissions.SetOutsideO365Scope();
        Approval.Get(ApprovalId);
        Approval."Expires At" := CurrentDateTime() - 1000;
        Approval.Modify();
        Commit();
        SetPermissions('MAV Admin ori', '');
        asserterror ApprovalMgt.Approve(ApprovalId);
        Assert.ExpectedError(ExpectedErrorText('has expired', 'er útrunnin'));
    end;

    /// <summary>Generic write: the product set grants read only on approvals, so a direct state change is refused.</summary>
    [Test]
    procedure M1a_AC3_GenericWriteRefused()
    var
        Approval: Record "Maventa Approval ori";
        ApprovalMgt: Codeunit "Maventa Approval Mgt ori";
        ApprovalId: Guid;
    begin
        SetPermissions('MAV Admin ori', '');
        CreateCustomer('A7');
        ApprovalId := ApprovalMgt.CreatePending(false, 'A7', 'Maventa.Test.Write', CreateGuid(), 'x', CanonicalTok);
        Commit();
        Approval.Get(ApprovalId);
        Approval.State := Approval.State::Approved;
        asserterror Approval.Modify();
        Approval.Get(ApprovalId);
        Assert.AreEqual(Approval.State::Pending, Approval.State, 'A generic write cannot approve.');
    end;

    /// <summary>Permission boundary: a customer admin cannot decide a partner approval.</summary>
    [Test]
    procedure M1a_AC3_CustomerCannotDecidePartnerApproval()
    var
        ApprovalMgt: Codeunit "Maventa Approval Mgt ori";
        ApprovalId: Guid;
    begin
        SetPermissions('MAV PtnrAdmin ori', '');
        CreatePartner('PB');
        ApprovalId := ApprovalMgt.CreatePending(true, 'PB', 'Maventa.Test.Write', CreateGuid(), 'x', CanonicalTok);
        Commit();
        SetPermissions('MAV Admin ori', '');
        Assert.IsFalse(ApprovalMgt.CanDecide(ApprovalMgt.PartnerKind()), 'Customer admin cannot see partner approvals.');
        asserterror ApprovalMgt.Approve(ApprovalId);
        Assert.ExpectedError('MAV PtnrAdmin ori');
    end;

    // ---------------------------------------------------------------- AC5: registration

    /// <summary>AC5: the app registers Maventa Setup ori as its setup page with Foundation.</summary>
    [Test]
    procedure M1a_AC5_SetupPageRegistered()
    var
        TempApps: Record "Registered App ori" temporary;
        AppRegistry: Codeunit "App Registry ori";
    begin
        AppRegistry.GetApps(TempApps);
        TempApps.SetRange("Setup Page Id", Page::"Maventa Setup ori");
        Assert.AreEqual(1, TempApps.Count(), 'Maventa Setup ori is registered once as a setup page.');
    end;

    // Keep the same semantic substring check in each session language.
    local procedure ExpectedErrorText(EnglishText: Text; IcelandicText: Text): Text
    begin
        if GlobalLanguage() = 1039 then
            exit(IcelandicText);
        exit(EnglishText);
    end;

    // ---------------------------------------------------------------- helpers

    local procedure VerifyPartnerNotConfigured(Lcid: Integer; Expected: Text)
    var
        MaventaToken: Codeunit "Maventa Token ori";
        PreviousLanguage: Integer;
    begin
        SetPermissions('MAV PtnrAdmin ori', '');
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(Lcid);
        asserterror MaventaToken.TestConnection(true, 'NOPE');
        GlobalLanguage(PreviousLanguage);
        Assert.ExpectedError(Expected);
        Assert.AreEqual(0, CallCount, 'No HTTP for a missing partner setup.');
    end;

    local procedure VerifyCustomerDeniesPartner(Lcid: Integer; Expected: Text)
    var
        MaventaToken: Codeunit "Maventa Token ori";
        PartnerSetupPage: TestPage "Maventa Partner Setup ori";
        PreviousLanguage: Integer;
        ConnectionCode: Code[20];
    begin
        ConnectionCode := CopyStr('PD' + Format(Lcid), 1, 20);
        SetPermissions('MAV PtnrAdmin ori', '');
        CreatePartner(ConnectionCode);
        SetPermissions('MAV Admin ori', '');
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(Lcid);
        asserterror MaventaToken.TestConnection(true, ConnectionCode);
        GlobalLanguage(PreviousLanguage);
        Assert.ExpectedError(Expected);
        asserterror MaventaToken.GetToken(true, ConnectionCode, 'global');
        asserterror MaventaToken.StoreKey(true, ConnectionCode, false, SecretText.SecretStrSubstNo(UserKeyTok));
        asserterror PartnerSetupPage.OpenView();
        Assert.AreEqual(0, CallCount, 'Denied partner calls make zero HTTP.');
    end;

    local procedure CreateCustomer(ConnectionCode: Code[20])
    var
        MaventaSetup: Record "Maventa Setup ori";
        MaventaToken: Codeunit "Maventa Token ori";
    begin
        MaventaSetup.Init();
        MaventaSetup.Code := ConnectionCode;
        MaventaSetup.Insert(true);
        MaventaSetup.Validate("Company Reference", CreateGuid());
        MaventaSetup.Modify(true);
        MaventaToken.StoreKey(false, ConnectionCode, false, SecretText.SecretStrSubstNo(UserKeyTok));
        MaventaToken.StoreKey(false, ConnectionCode, true, SecretText.SecretStrSubstNo(VendorKeyTok));
        Commit(); // asserterror rolls back; the test data must survive it (isolation per codeunit removes it afterwards)
    end;

    local procedure CreatePartner(ConnectionCode: Code[20])
    var
        PartnerSetup: Record "Maventa Partner Setup ori";
        MaventaToken: Codeunit "Maventa Token ori";
    begin
        PartnerSetup.Init();
        PartnerSetup.Code := ConnectionCode;
        PartnerSetup.Insert(true);
        PartnerSetup.Validate("Partner Company Reference", CreateGuid());
        PartnerSetup.Modify(true);
        MaventaToken.StoreKey(true, ConnectionCode, false, SecretText.SecretStrSubstNo(UserKeyTok));
        MaventaToken.StoreKey(true, ConnectionCode, true, SecretText.SecretStrSubstNo(VendorKeyTok));
        Commit(); // asserterror rolls back; the test data must survive it (isolation per codeunit removes it afterwards)
    end;

    local procedure SetPermissions(FirstSet: Code[20]; SecondSet: Code[20])
    begin
        if not Bound then
            Bound := BindSubscription(this);
        Clear(MockStatus);
        Clear(MockBody);
        Clear(MockRetryAfter);
        Clear(CallPaths);
        Clear(CallMethods);
        Clear(CallBodies);
        CallCount := 0;
        Assert.IsTrue(PermissionsMock.IsStarted(), 'The test runner must enable permission mocking.');
        LowerPermissions.SetExactPermissionSet(FirstSet);
        if SecondSet <> '' then
            LowerPermissions.AddPermissionSet(SecondSet);
        LowerPermissions.AddPermissionSet('Maventa Test ori');
    end;

    local procedure Enqueue(StatusCode: Integer; Body: Text; RetryAfter: Text)
    begin
        MockStatus.Add(StatusCode);
        MockBody.Add(Body);
        MockRetryAfter.Add(RetryAfter);
    end;

    local procedure AssertNoSecret(Value: Text)
    begin
        Assert.IsFalse(Value.Contains(TokenTok), 'No token in the text.');
        Assert.IsFalse(Value.Contains(UserKeyTok), 'No user key in the text.');
        Assert.IsFalse(Value.Contains(VendorKeyTok), 'No vendor key in the text.');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa HTTP ori", OnBeforeSendRequest, '', false, false)]
    local procedure MockSend(Method: Text; Url: Text; PublicBodyPart: Text; HasToken: Boolean; var Sent: Boolean; var StatusCode: Integer; var Body: Text; var RetryAfter: Text; var Handled: Boolean)
    begin
        CallCount += 1;
        CallPaths.Add(Url);
        CallMethods.Add(Method);
        CallBodies.Add(PublicBodyPart);
        Assert.IsTrue(CallCount <= MockStatus.Count(), 'Unexpected provider call ' + Format(CallCount) + ': ' + Url);
        Sent := MockStatus.Get(CallCount) <> 0;
        StatusCode := MockStatus.Get(CallCount);
        Body := MockBody.Get(CallCount);
        RetryAfter := MockRetryAfter.Get(CallCount);
        Handled := true;
    end;

    [ConfirmHandler]
    procedure ConfirmHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := ConfirmAnswer;
    end;
}
