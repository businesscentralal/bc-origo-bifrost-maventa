namespace Origo.Bifrost.Maventa.Test;

using Origo.Bifrost;
using Origo.Bifrost.Maventa;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;
using System.Utilities;

/// <summary>Issue 59: dispatcher, person approval and company webhook transport contracts, mocked in both locales.</summary>
codeunit 99628 "Mav Webhook Tests ori"
{
    Subtype = Test;
    TestPermissions = Restrictive;
    TestHttpRequestPolicy = BlockOutboundRequests;
    EventSubscriberInstance = Manual;

    var
        Assert: Codeunit "Library Assert";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        PermissionsMock: Codeunit "Permissions Mock";
        TokenMgt: Codeunit "Maventa Token ori";
        ApprovalMgt: Codeunit "Maventa Approval Mgt ori";
        ConnectionCode: Code[20];
        Lcid: Integer;
        Calls: Integer;
        Posts: Integer;
        Deletes: Integer;
        Gets: Integer;
        BodyChecks: Integer;
        ListStatus: Integer;
        PostStatus: Integer;
        DeleteStatus: Integer;
        TokenStatus: Integer;
        Bound: Boolean;
        MalformedList: Boolean;
        UseExternal: Boolean;
        TransportFailure: Boolean;
        SubscriptionExists: Boolean;
        UnusualEvents: Boolean;
        BlockWrite: Boolean;
        RedirectWrite: Boolean;
        MissingCreatedId: Boolean;
        ProviderErrorBody: Text;
        TokenScope: Text;
        TokenErrorBody: Text;
        WebhookAddress: Text;
        LastMessageId: Guid;
        AddressTok: Label 'https://example.invalid/hook/X-SECRET?key=X-SECRET', Locked = true;
        IdTok: Label '00000000-0000-0000-0000-000000000059', Locked = true;
        TokenTok: Label '{"access_token":"X-MOCK-TOKEN","token_type":"bearer","expires_in":3600}', Locked = true;

    /// <summary>AC1/2: person approval precedes exact JSON POST; the next registration finds the same ID without POST.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure AC1_AC2_RegisterAndRepeat()
    var
        Result: JsonObject;
        ApprovalId: Guid;
    begin
        // Assumption: the mock returns the company subscription created by this test.
        foreach Lcid in Languages() do begin
            Initialize();
            ApprovalId := Prepare(1);
            Assert.AreEqual(1, Gets, 'Preparation reads the company list.');
            AssertSafeApproval(ApprovalId);
            ApproveOnPage(ApprovalId);
            Result := Success(1, BuildRequest(1, ApprovalId));
            Assert.AreEqual(IdTok, Result.GetText('webhookId'), 'Created ID.');
            Assert.IsFalse(Result.GetBoolean('alreadyRegistered'), 'First registration creates.');
            Assert.AreEqual(1, Posts, 'Exactly one POST.');
            Assert.AreEqual(1, BodyChecks, 'Actual outgoing JSON inspected once.');
            Assert.AreEqual('grant_type=client_credentials&scope=company:read+company:write', TokenScope, 'Exact customer write scopes.');
            AssertSafeQueuedRequest();
            Result := Success(1, BuildRequest(1, ApprovalId));
            Assert.IsTrue(Result.GetBoolean('alreadyProcessed'), 'Same approval replays.');
            Assert.AreEqual(1, Posts, 'Approval replay makes no POST.');
            Result := Success(1, BuildRequest(1, EmptyGuid()));
            Assert.IsFalse(Result.Contains('approvalRequired'), 'Existing subscription needs no approval.');
            Assert.IsTrue(Result.GetBoolean('alreadyRegistered'), 'Same address/events reused.');
            Assert.AreEqual(IdTok, Result.GetText('webhookId'), 'Existing ID returned.');
            Assert.AreEqual(1, Posts, 'Repeated registration creates one subscription.');
            Cleanup();
        end;
    end;

    /// <summary>AC1/4: a restricted reader receives only the host, ID and events, including an external user:password address.</summary>
    [Test]
    procedure AC1_AC4_ListHostOnly()
    var
        Result: JsonObject;
        TextResult: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            SetRole('BIFROST MAVRead ori');
            Result := Success(2, BuildRequest(2, EmptyGuid()));
            Assert.AreEqual(0, Result.GetArray('webhooks').Count(), 'Empty company list.');
            SubscriptionExists := true;
            UseExternal := true;
            Result := Success(2, BuildRequest(2, EmptyGuid()));
            Result.WriteTo(TextResult);
            Assert.IsTrue(TextResult.Contains('"host":"example.invalid"'), 'Host returned.');
            Assert.IsFalse(TextResult.Contains('external-user'), 'No external username.');
            Assert.IsFalse(TextResult.Contains('external-password'), 'No external password.');
            Assert.IsFalse(TextResult.Contains('/hook/'), 'No path.');
            Assert.IsFalse(TextResult.Contains('key='), 'No query.');
            Assert.AreEqual('grant_type=client_credentials&scope=company:read', TokenScope, 'Only company:read.');
            SetRole('MAV Admin ori');
            Cleanup();
        end;
    end;

    /// <summary>AC1/5: company membership is read before one approved DELETE; duplicates never repeat it.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure AC1_AC5_DeleteOwned()
    var
        ApprovalId: Guid;
        Result: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            SubscriptionExists := true;
            ApprovalId := Prepare(3);
            Assert.AreEqual(1, Gets, 'Delete preparation reads membership.');
            ApproveOnPage(ApprovalId);
            Result := Success(3, BuildRequest(3, ApprovalId));
            Assert.IsTrue(Result.GetBoolean('deleted'), 'Provider confirmed removal.');
            Assert.AreEqual(2, Gets, 'Read list at preparation and before delete.');
            Assert.AreEqual(1, Deletes, 'Only one DELETE.');
            Result := Success(3, BuildRequest(3, ApprovalId));
            Assert.IsTrue(Result.GetBoolean('alreadyProcessed'), 'Completed deletion replay.');
            Assert.AreEqual(1, Deletes, 'No repeated DELETE.');
            Cleanup();
        end;
    end;

    /// <summary>AC3: empty/http/userinfo/invalid addresses are rejected before any provider call and redacted.</summary>
    [Test]
    procedure AC3_InvalidAddresses()
    var
        InvalidAddress: Text;
        Input: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            foreach InvalidAddress in InvalidAddresses() do begin
                Input.ReadFrom(BuildRequest(1, EmptyGuid()));
                Input.Replace('address', InvalidAddress);
                ErrorResponse(1, JsonText(Input));
                Assert.AreEqual(0, Calls, 'Invalid address makes no call.');
                AssertSafeQueuedRequest();
            end;
            Cleanup();
        end;
    end;

    /// <summary>AC3: an at sign in a path or query is not user information and remains a valid HTTPS address.</summary>
    [Test]
    procedure AC3_AtSignOutsideAuthority()
    var
        Input: JsonObject;
        Result: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Input.ReadFrom(BuildRequest(1, EmptyGuid()));
            Input.Replace('address', 'https://example.invalid/hook@route?key=X-SECRET');
            Result := Success(1, JsonText(Input));
            Assert.IsTrue(Result.GetBoolean('approvalRequired'), 'At sign outside authority is allowed.');
            Assert.AreEqual(1, Gets, 'Preparation reads provider list.');
            AssertSafeQueuedRequest();
            Cleanup();
        end;
    end;

    /// <summary>AC3/6: the minimum connection length is accepted by all three types; the ordinary fixture covers length 20.</summary>
    [Test]
    procedure AC3_ConnectionLengthOne()
    var
        Result: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            InitializeConnection('X');
            Result := Success(1, BuildRequest(1, EmptyGuid()));
            Assert.IsTrue(Result.GetBoolean('approvalRequired'), 'One-character connection for Register.');
            SubscriptionExists := true;
            Result := Success(3, BuildRequest(3, EmptyGuid()));
            Assert.IsTrue(Result.GetBoolean('approvalRequired'), 'One-character connection for Delete.');
            Result := Success(2, BuildRequest(2, EmptyGuid()));
            Assert.AreEqual(1, Result.GetArray('webhooks').Count(), 'One-character connection for List.');
            Cleanup();
        end;
    end;

    /// <summary>AC4: non-object and malformed requests are refused without retaining their address, also on resubmission.</summary>
    [Test]
    procedure AC4_InvalidShapeRedacted()
    var
        Input: JsonObject;
        Response: JsonObject;
        Inputs: List of [Text];
        Value: Text;
        Attempt: Integer;
    begin
        // Story #59, AC4 | Time: no date dependency | Risk: Foundation parsing must follow durable redaction.
        foreach Lcid in Languages() do begin
            Initialize();
            for Attempt := 1 to 2 do begin
                Input.ReadFrom(BuildRequest(1, EmptyGuid()));
                if Attempt = 2 then
                    Input.Add('approvalId', Format(CreateGuid(), 0, 4));
                Clear(Inputs);
                Inputs.Add('[' + JsonText(Input) + ']');
                Inputs.Add('[[' + JsonText(Input) + ']]');
                Inputs.Add('"' + WebhookAddress + '"');
                Inputs.Add('true');
                Inputs.Add('59');
                Inputs.Add('null');
                Inputs.Add('[' + JsonText(Input));
                foreach Value in Inputs do begin
                    Response := ErrorResponse(1, Value);
                    Assert.AreEqual('InvalidParameter', Response.GetText('code'), 'Unsupported shapes have a structured parameter refusal.');
                    AssertSafeQueuedRequest();
                end;
            end;
            Assert.AreEqual(0, Calls, 'Invalid shapes never reach token or provider HTTP.');
            AssertNoApproval();
            Cleanup();
        end;
    end;

    /// <summary>AC4: capability rejection cannot roll back the redacted request.</summary>
    [Test]
    procedure AC4_PermissionRefusalRedacted()
    var
        Response: JsonObject;
    begin
        // Story #59, AC4 | Time: no date dependency | Risk: restricted calls must keep their persisted redaction.
        foreach Lcid in Languages() do begin
            Initialize();
            SetRole('BIFROST MAVRead ori');
            Response := ErrorResponse(1, BuildRequest(1, EmptyGuid()));
            Assert.AreEqual('PermissionDenied', Response.GetText('code'), 'A valid object reaches the capability check.');
            AssertSafeQueuedRequest();
            Assert.AreEqual(0, Calls, 'Capability refusal sends no HTTP.');
            AssertNoApproval();
            Cleanup();
        end;
    end;

    /// <summary>AC3/6: invalid fields, types, UUIDs and connection lengths fail before HTTP in both languages.</summary>
    [Test]
    procedure AC3_InvalidRequestBoundaries()
    var
        Input: JsonObject;
        FieldValue: JsonToken;
        Name: Text;
        Operation: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            foreach Operation in Operations() do begin
                Input.ReadFrom(BuildRequest(Operation, EmptyGuid()));
                Input.Remove('connectionCode');
                ErrorResponse(Operation, JsonText(Input));
                foreach Name in InvalidConnectionCodes() do begin
                    Input.ReadFrom(BuildRequest(Operation, EmptyGuid()));
                    Input.Replace('connectionCode', Name);
                    ErrorResponse(Operation, JsonText(Input));
                end;
                Input.ReadFrom(BuildRequest(Operation, EmptyGuid()));
                Input.Add('unknown', true);
                ErrorResponse(Operation, JsonText(Input));
                if Operation = 1 then
                    AssertSafeQueuedRequest();
                if Operation = 1 then begin
                    Input.ReadFrom(BuildRequest(Operation, EmptyGuid()));
                    Input.Remove('address');
                    ErrorResponse(Operation, JsonText(Input));
                    Input.Add('address', ReadToken('null'));
                    ErrorResponse(Operation, JsonText(Input));
                end;
                if Operation <> 2 then begin
                    Input.ReadFrom(BuildRequest(Operation, EmptyGuid()));
                    Input.Add('approvalId', '');
                    ErrorResponse(Operation, JsonText(Input));
                    Input.Replace('approvalId', '00000000-0000-0000-0000-000000000000');
                    ErrorResponse(Operation, JsonText(Input));
                end;
                Input.ReadFrom(BuildRequest(Operation, EmptyGuid()));
                FieldValue.ReadFrom('null');
                Input.Replace('connectionCode', FieldValue);
                ErrorResponse(Operation, JsonText(Input));
            end;
            Input.ReadFrom(BuildRequest(3, EmptyGuid()));
            Input.Replace('webhookId', 'not-an-id');
            ErrorResponse(3, JsonText(Input));
            Input.Replace('webhookId', '');
            ErrorResponse(3, JsonText(Input));
            Assert.AreEqual(0, Calls, 'Invalid request makes no HTTP call.');
            Cleanup();
        end;
    end;

    /// <summary>AC2/6: events are unique/sorted, defaults apply to empty arrays, and single-part names are accepted.</summary>
    [Test]
    procedure AC2_EventsContract()
    var
        Input: JsonObject;
        Events: JsonArray;
        ApprovalId: Guid;
        Result: JsonObject;
        Variant: Text;
        Canonical: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            foreach Variant in EventVariants() do begin
                Input.ReadFrom(BuildRequest(1, EmptyGuid()));
                Events.ReadFrom(Variant);
                Input.Add('events', Events);
                Result := Success(1, JsonText(Input));
                Evaluate(ApprovalId, Result.GetText('approvalId'));
                Canonical := ApprovalText(ApprovalId);
                if Variant = '[]' then
                    Assert.IsTrue(Canonical.Contains('DOCUMENTS.*.RECEIVED'), 'Empty events default.')
                else begin
                    Assert.IsTrue(Canonical.Contains('UNACKNOWLEDGED_WEBHOOKS'), 'Single part accepted.');
                    if Variant.Contains('DOCUMENTS') then
                        Assert.IsTrue(Canonical.Contains('"events":["DOCUMENTS.*.RECEIVED","UNACKNOWLEDGED_WEBHOOKS"]'), 'Events sorted and duplicates removed.');
                end;
                Assert.IsTrue(Gets > 0, 'Events preparation reads the list.');
            end;
            foreach Variant in InvalidEvents() do begin
                Input.ReadFrom(BuildRequest(1, EmptyGuid()));
                Input.Add('events', ReadToken(Variant));
                ErrorResponse(1, JsonText(Input));
            end;
            Cleanup();
        end;
    end;

    /// <summary>AC1/4: approval binds the exact secret URL even when its host stays the same.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure AC4_ChangedAddressIsRefused()
    var
        ApprovalId: Guid;
        Input: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            ApprovalId := Prepare(1);
            ApproveOnPage(ApprovalId);
            Input.ReadFrom(BuildRequest(1, ApprovalId));
            Input.Replace('address', 'https://example.invalid/hook/X-OTHER-SECRET');
            ErrorResponse(1, JsonText(Input));
            Assert.AreEqual(1, Gets, 'Changed digest makes no further call.');
            AssertSafeQueuedRequest();
            Cleanup();
        end;
    end;

    /// <summary>AC4: raw and encoded provider echoes never escape through response, approval or telemetry projection.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure AC4_ProviderEchoSuppressed()
    var
        ApprovalId: Guid;
        ErrorBody: Text;
        ResponseText: Text;
    begin
        foreach Lcid in Languages() do
            foreach ErrorBody in EchoBodies() do begin
                Initialize();
                ApprovalId := Prepare(1);
                ApproveOnPage(ApprovalId);
                PostStatus := 400;
                ProviderErrorBody := ErrorBody;
                ResponseText := Dispatch(1, BuildRequest(1, ApprovalId));
                Assert.IsTrue(ResponseText.Contains('"Error"'), 'Provider refusal.');
                Assert.IsTrue(ResponseText.Contains('400'), 'HTTP preserved.');
                AssertNoSecret(ResponseText);
                if ErrorBody.Contains('invalid_parameters') then
                    Assert.IsTrue(ResponseText.Contains('invalid_parameters'), 'Code retained even when prose is omitted.');
                Assert.IsFalse(ResponseText.Contains('reflected'), 'Provider prose entirely omitted.');
                AssertSafeApproval(ApprovalId);
                AssertSafeQueuedRequest();
                Assert.AreEqual(1, Posts, '400 not retried.');
                Cleanup();
            end;
    end;

    /// <summary>AC4: JSON decoding cannot expose short address parts in provider messages or details.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure AC4_JsonEscapedEchoSuppressed()
    var
        ApprovalId: Guid;
        AddressKey: Text;
        ErrorBody: Text;
        ResponseText: Text;
    begin
        foreach Lcid in Languages() do
            foreach AddressKey in JsonEscapedAddressKeys() do
                foreach ErrorBody in JsonEscapedEchoBodies(AddressKey) do begin
                    Initialize();
                    WebhookAddress := 'https://example.invalid/' + AddressKey;
                    ApprovalId := Prepare(1);
                    ApproveOnPage(ApprovalId);
                    PostStatus := 400;
                    ProviderErrorBody := ErrorBody;
                    ResponseText := Dispatch(1, BuildRequest(1, ApprovalId));
                    Assert.IsTrue(ResponseText.Contains('"Error"'), 'Provider refusal.');
                    Assert.IsTrue(ResponseText.Contains('400'), 'HTTP status retained.');
                    Assert.IsTrue(ResponseText.Contains('invalid_parameters'), 'Safe provider code retained.');
                    Assert.IsFalse(LowerCase(ResponseText).Contains('ab+cd'), 'No decoded key fragment survives masking or truncation.');
                    Assert.IsFalse(LowerCase(ResponseText).Contains('abcd+'), 'No decoded key fragment survives digit masking.');
                    Assert.IsFalse(LowerCase(ResponseText).Contains('zz9+cd'), 'No decoded fragment of an unrelated key prefix survives.');
                    Assert.IsFalse(LowerCase(ResponseText).Contains('%2b'), 'URL-encoded key omitted.');
                    Assert.IsFalse(ResponseText.Contains('reflected'), 'All provider prose omitted.');
                    AssertSafeApproval(ApprovalId);
                    AssertSafeQueuedRequest();
                    Assert.AreEqual(1, Posts, 'Refused POST is not retried.');
                    Cleanup();
                end;
    end;

    local procedure JsonEscapedAddressKeys() Values: List of [Text]
    begin
        Values.Add('ab+cd9');
        Values.Add('ab+cd1234');
        Values.Add('AbCd+12345');
        Values.Add('ab+cdxyz');
        Values.Add('zz9+cdxyz');
    end;

    /// <summary>AC4: a double-encoded leading character cannot hide a full address echo at any decoding level.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure AC4_DoubleEncodedEchoSuppressed()
    var
        UriHelper: Codeunit "Uri";
        ApprovalId: Guid;
        AddressKey: Text;
        AddressKeys: List of [Text];
        Echo: Text;
        ErrorBody: JsonObject;
        ResponseText: Text;
        DecodeLevel: Integer;
    begin
        AddressKeys.Add('%252Bsecret');
        AddressKeys.Add('%2525secret');
        AddressKeys.Add('%2541secret');
        foreach Lcid in Languages() do
            foreach AddressKey in AddressKeys do
                for DecodeLevel := 0 to 2 do begin
                    Initialize();
                    WebhookAddress := 'https://example.invalid/' + AddressKey;
                    ApprovalId := Prepare(1);
                    ApproveOnPage(ApprovalId);
                    Echo := WebhookAddress;
                    if DecodeLevel >= 1 then
                        Echo := UriHelper.UnescapeDataString(Echo);
                    if DecodeLevel >= 2 then
                        Echo := UriHelper.UnescapeDataString(Echo);
                    Clear(ErrorBody);
                    ErrorBody.Add('code', 'invalid_parameters');
                    ErrorBody.Add('message', 'reflected ' + Echo);
                    PostStatus := 400;
                    ProviderErrorBody := JsonText(ErrorBody);
                    ResponseText := Dispatch(1, BuildRequest(1, ApprovalId));
                    Assert.IsTrue(ResponseText.Contains('"Error"'), 'Provider refusal.');
                    Assert.IsTrue(ResponseText.Contains('400'), 'HTTP status retained.');
                    Assert.IsTrue(ResponseText.Contains('invalid_parameters'), 'Safe provider code retained.');
                    Assert.IsFalse(LowerCase(ResponseText).Contains('secret'), 'No key at any encoding level.');
                    Assert.IsFalse(ResponseText.Contains('example.invalid'), 'No reflected address.');
                    Assert.IsFalse(ResponseText.Contains('reflected'), 'All provider prose omitted.');
                    AssertSafeApproval(ApprovalId);
                    AssertSafeQueuedRequest();
                    Assert.AreEqual(1, Posts, 'Refused POST is not retried.');
                    Cleanup();
                end;
    end;

    local procedure JsonEscapedEchoBodies(AddressKey: Text) Values: List of [Text]
    var
        EscapedKey: Text;
    begin
        EscapedKey := AddressKey.Replace('+', '\u002B');
        Values.Add('{"code":"invalid_parameters","message":"reflected ' + EscapedKey + '"}');
        Values.Add('{"code":"invalid_parameters","error_description":"reflected ' + EscapedKey + '"}');
        Values.Add('{"code":"invalid_parameters","error":"reflected ' + EscapedKey + '"}');
        Values.Add('{"code":"invalid_parameters","message":"reflected safe prose","details":["reflected ' + EscapedKey + '"]}');
        Values.Add('{"code":"invalid_parameters","message":"reflected ' + AddressKey.Replace('+', '\u00252B') + '"}');
        Values.Add('{"code":"invalid_parameters","message":"' + PadStr('reflected ', 225, 'x') + ' ' + EscapedKey + '"}');
        Values.Add('{"code":"invalid_parameters","message":"reflected safe prose","details":["' + PadStr('reflected ', 225, 'x') + ' ' + EscapedKey + '"]}');
    end;

    /// <summary>AC5: missing membership and provider DELETE 404 both refuse without retry.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure AC5_UnknownAndRacingDelete()
    var
        ApprovalId: Guid;
        Exists: Boolean;
    begin
        foreach Lcid in Languages() do
            foreach Exists in Booleans() do begin
                Initialize();
                SubscriptionExists := true;
                DeleteStatus := 404;
                ApprovalId := Prepare(3);
                SubscriptionExists := Exists;
                ApproveOnPage(ApprovalId);
                ErrorResponse(3, BuildRequest(3, ApprovalId));
                if Exists then
                    Assert.AreEqual(1, Deletes, 'Racing 404 makes one DELETE.')
                else
                    Assert.AreEqual(0, Deletes, 'Unknown ID sends no DELETE.');
                Cleanup();
            end;
    end;

    /// <summary>AC1/5: refused or malformed company lists never lead to a POST or DELETE.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure AC5_UnreadableList()
    var
        ApprovalId: Guid;
        Operation: Integer;
        Malformed: Boolean;
    begin
        foreach Lcid in Languages() do
            foreach Operation in WriteOperations() do
                foreach Malformed in Booleans() do begin
                    Initialize();
                    SubscriptionExists := Operation = 3;
                    ApprovalId := Prepare(Operation);
                    ApproveOnPage(ApprovalId);
                    MalformedList := Malformed;
                    if not Malformed then
                        ListStatus := 403;
                    ErrorResponse(Operation, BuildRequest(Operation, ApprovalId));
                    Assert.AreEqual(0, Posts + Deletes, 'Unreadable list prevents every write.');
                    AssertApprovalState(ApprovalId, Enum::"Maventa Approval State ori"::Failed);
                    Cleanup();
                end;
    end;

    /// <summary>AC1/4: timeout is uncertain and the same approval never repeats its write.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure AC1_UncertainWriteNoRetry()
    var
        ApprovalId: Guid;
        Operation: Integer;
    begin
        foreach Lcid in Languages() do
            foreach Operation in WriteOperations() do begin
                Initialize();
                SubscriptionExists := Operation = 3;
                ApprovalId := Prepare(Operation);
                ApproveOnPage(ApprovalId);
                TransportFailure := true;
                ErrorResponse(Operation, BuildRequest(Operation, ApprovalId));
                TransportFailure := false;
                AssertReconciled(Operation, ApprovalId);
                Assert.AreEqual(1, Posts + Deletes, 'No retry or replay of uncertain write.');
                AssertSafeApproval(ApprovalId);
                Cleanup();
            end;
    end;

    /// <summary>AC1: unlisted write responses retain Unknown and reconcile current membership without repeating a write.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure AC1_UncertainStatusNoRetry()
    var
        ApprovalId: Guid;
        Operation: Integer;
        HttpStatus: Integer;
        ResponseText: Text;
    begin
        foreach Lcid in Languages() do
            foreach Operation in WriteOperations() do
                foreach HttpStatus in UncertainWriteStatuses(Operation) do begin
                    Initialize();
                    SubscriptionExists := Operation = 3;
                    ApprovalId := Prepare(Operation);
                    ApproveOnPage(ApprovalId);
                    PostStatus := HttpStatus;
                    DeleteStatus := HttpStatus;
                    ResponseText := Dispatch(Operation, BuildRequest(Operation, ApprovalId));
                    Assert.IsTrue(ResponseText.Contains('"Error"'), 'Uncertain response is not reported as success.');
                    Assert.IsTrue(ResponseText.Contains('Maventa.Webhooks.List'), 'Uncertain guidance directs the caller to reconcile.');
                    AssertNoSecret(ResponseText);
                    AssertApprovalState(ApprovalId, Enum::"Maventa Approval State ori"::Unknown);
                    // The provider carried out the write despite its unreliable response.
                    SubscriptionExists := Operation = 1;
                    AssertReconciled(Operation, ApprovalId);
                    AssertApprovalState(ApprovalId, Enum::"Maventa Approval State ori"::Unknown);
                    Assert.AreEqual(1, Posts + Deletes, 'Uncertain status never retries or replays its write.');
                    AssertSafeApproval(ApprovalId);
                    Cleanup();
                end;
    end;

    /// <summary>AC1/5: definite refusals remain Failed; repeating their approval makes no provider call.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure AC1_DefiniteWriteRefusals()
    var
        ApprovalId: Guid;
        Operation: Integer;
        HttpStatus: Integer;
        PriorCalls: Integer;
    begin
        foreach Lcid in Languages() do
            foreach Operation in WriteOperations() do
                foreach HttpStatus in DefiniteWriteStatuses() do begin
                    Initialize();
                    SubscriptionExists := Operation = 3;
                    ApprovalId := Prepare(Operation);
                    ApproveOnPage(ApprovalId);
                    PostStatus := HttpStatus;
                    DeleteStatus := HttpStatus;
                    ErrorResponse(Operation, BuildRequest(Operation, ApprovalId));
                    AssertApprovalState(ApprovalId, Enum::"Maventa Approval State ori"::Failed);
                    PriorCalls := Calls;
                    ErrorResponse(Operation, BuildRequest(Operation, ApprovalId));
                    Assert.AreEqual(PriorCalls, Calls, 'A definite refusal is final without another provider call.');
                    Assert.AreEqual(1, Posts + Deletes, 'Definite refusals never retry or replay a write.');
                    Cleanup();
                end;
    end;

    /// <summary>AC1/6: a reader cannot prepare either write; pending approvals cannot send; refused sign-in cannot write.</summary>
    [Test]
    procedure AC1_CapabilitiesAndSignIn()
    var
        ApprovalId: Guid;
        Operation: Integer;
    begin
        foreach Lcid in Languages() do
            foreach Operation in WriteOperations() do begin
                Initialize();
                SetRole('BIFROST MAVRead ori');
                ErrorResponse(Operation, BuildRequest(Operation, EmptyGuid()));
                Assert.AreEqual(0, Calls, 'Reader denied before HTTP.');
                SetRole('MAV Admin ori');
                SubscriptionExists := Operation = 3;
                ApprovalId := Prepare(Operation);
                Calls := 0;
                ErrorResponse(Operation, BuildRequest(Operation, ApprovalId));
                Assert.AreEqual(0, Calls, 'Pending approval cannot call.');
                Cleanup();
                Initialize();
                TokenStatus := 401;
                AssertRightsRefusal(Operation, BuildRequest(Operation, EmptyGuid()));
                Assert.AreEqual(0, Posts + Deletes, 'Failed sign-in sends no write.');
                Cleanup();
            end;
    end;

    /// <summary>AC6: public contract chapters stay English and expose every request field in both locales.</summary>
    [Test]
    procedure AC6_HelpAndCatalogue()
    var
        Contract: Interface "Msg Contract ori";
        Discovery: Interface "Msg Discovery ori";
        MessageType: Enum "Message Type ori";
        Parameters: JsonArray;
        Errors: JsonArray;
        ErrorsText: Text;
        Chapter: JsonObject;
        Notes: Text;
        Overview: Text;
        Description: Text;
        Operation: Integer;
        OriginalLanguage: Integer;
    begin
        OriginalLanguage := GlobalLanguage();
        foreach Lcid in Languages() do begin
            GlobalLanguage(Lcid);
            foreach Operation in Operations() do begin
                MessageType := TypeFor(Operation);
                Contract := MessageType;
                Discovery := MessageType;
                Clear(Parameters);
                Assert.IsTrue(Contract.GetParameters(Parameters), 'Parameters chapter.');
                Assert.IsTrue(Contract.GetEffect(Chapter), 'Effect chapter.');
                Assert.IsTrue(Contract.GetOverview(Overview), 'Overview chapter.');
                Assert.IsTrue(Contract.GetNotes(Notes), 'Notes chapter.');
                Assert.IsTrue(Contract.GetWorkflow(Chapter), 'Workflow chapter.');
                if Operation = 2 then
                    Assert.IsFalse(JsonText(Chapter).Contains('approvalId'), 'List workflow never asks for approvalId.')
                else
                    Assert.IsTrue(JsonText(Chapter).Contains('approvalId'), 'Write workflow repeats an approval.');
                Assert.IsTrue(Notes.Contains('job queue category'), 'Concurrent receive guidance.');
                if Operation = 1 then begin
                    Assert.IsTrue(Contract.GetErrors(Errors), 'Errors chapter.');
                    Errors.WriteTo(ErrorsText);
                    Assert.IsTrue(ErrorsText.Contains('InvalidParameter'), 'Non-object data refusal is documented.');
                    Assert.IsTrue(Notes.Contains('keeps its own copy'), 'Caller storage warning.');
                    Assert.IsTrue(Notes.Contains('Maventa does not check event names'), 'Provider validation warning.');
                    Assert.IsTrue(Notes.Contains('same event twice'), 'Overlapping subscriptions warning.');
                end else
                    Assert.IsFalse(Notes.Contains('Supply the address again'), 'Only Register takes an address.');
                Assert.IsTrue(Notes.Contains('30 days'), 'Provider expiry.');
                Assert.IsTrue(Notes.Contains('couple of times a day'), 'Safety fetch.');
                Assert.IsTrue(Overview.Contains('company'), 'English overview in both locales.');
                Description := Discovery.GetSelectionDescription();
                if Lcid = 1039 then
                    Assert.IsTrue(Description.Contains('fyrirtækis'), 'Icelandic catalogue description.')
                else
                    Assert.IsTrue(Description.Contains('company'), 'English catalogue description.');
                case Operation of
                    1:
                        Assert.AreEqual(4, Parameters.Count(), 'connectionCode/address/events/approvalId.');
                    2:
                        Assert.AreEqual(1, Parameters.Count(), 'connectionCode only.');
                    3:
                        Assert.AreEqual(3, Parameters.Count(), 'connectionCode/webhookId/approvalId.');
                end;
            end;
        end;
        GlobalLanguage(OriginalLanguage);
    end;

    local procedure UncertainWriteStatuses(Operation: Integer) Values: List of [Integer]
    begin
        if Operation = 1 then
            Values.Add(200);
        Values.Add(202);
        Values.Add(418);
        Values.Add(429);
        Values.Add(500);
        Values.Add(502);
        Values.Add(503);
        Values.Add(504);
    end;

    local procedure DefiniteWriteStatuses() Values: List of [Integer]
    begin
        Values.Add(400);
        Values.Add(401);
        Values.Add(403);
        Values.Add(404);
        Values.Add(409);
        Values.Add(422);
    end;

    local procedure ProviderRefusalStatuses() Values: List of [Integer]
    begin
        Values.Add(400);
        Values.Add(401);
        Values.Add(403);
    end;

    local procedure AssertApprovalState(ApprovalId: Guid; ExpectedState: Enum "Maventa Approval State ori")
    var
        Approval: Record "Maventa Approval ori";
    begin
        Approval.Get(ApprovalId);
        Assert.AreEqual(ExpectedState, Approval.State, 'Durable approval outcome.');
    end;

    local procedure AssertReconciled(Operation: Integer; ApprovalId: Guid)
    var
        Result: JsonObject;
        PriorGets: Integer;
    begin
        PriorGets := Gets;
        Result := Success(Operation, BuildRequest(Operation, ApprovalId));
        Assert.IsTrue(Result.GetBoolean('reconciled'), 'Unknown approval reconciles with read.');
        Assert.IsTrue(Result.GetBoolean('writeOutcomeUnknown'), 'Read does not prove original write.');
        Assert.AreEqual(Operation = 1, Result.GetBoolean('subscriptionExists'), 'Provider current state reported.');
        Assert.AreEqual(PriorGets + 1, Gets, 'Repeat reads company list.');
    end;

    local procedure AssertRightsRefusal(Operation: Integer; Request: Text) ResponseText: Text
    begin
        ResponseText := Dispatch(Operation, Request);
        Assert.IsTrue(ResponseText.Contains('company:read'), 'Rights named at sign-in.');
        Assert.IsTrue(ResponseText.Contains('company:write'), 'Write rights named at sign-in.');
        if Lcid = 1039 then
            Assert.IsTrue(ResponseText.Contains('fyrirtækisstillingum'), 'Icelandic rights guidance.')
        else
            Assert.IsTrue(ResponseText.Contains('company settings'), 'English rights guidance.');
        AssertNoSecret(ResponseText);
    end;

    /// <summary>AC2/5: the initial read avoids unnecessary approvals and compares only scheme/host without case.</summary>
    [Test]
    procedure AC2_AC5_FirstReadAndCase()
    var
        Approval: Record "Maventa Approval ori";
        Input: JsonObject;
        Result: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            ErrorResponse(3, BuildRequest(3, EmptyGuid()));
            Approval.SetRange("Connection Code", ConnectionCode);
            Assert.IsTrue(Approval.IsEmpty(), 'Unknown Delete creates no approval.');
            SubscriptionExists := true;
            Input.ReadFrom(BuildRequest(1, EmptyGuid()));
            Input.Replace('address', 'HTTPS://EXAMPLE.invalid/hook/X-SECRET?key=X-SECRET');
            Input.Add('events', ReadToken('null'));
            Result := Success(1, JsonText(Input));
            Assert.IsTrue(Result.GetBoolean('alreadyRegistered'), 'Scheme/host case and null default match existing.');
            Assert.AreEqual(IdTok, Result.GetText('webhookId'), 'Existing ID.');
            Assert.IsFalse(Result.Contains('approvalRequired'), 'No needless approval.');
            Input.Replace('address', 'https://example.invalid/HOOK/X-SECRET?key=X-SECRET');
            Result := Success(1, JsonText(Input));
            Assert.IsTrue(Result.GetBoolean('approvalRequired'), 'Path case remains significant.');
            Assert.AreEqual(0, Posts + Deletes, 'First calls only read.');
            Cleanup();
        end;
    end;

    /// <summary>AC1/2/4: provider event names are projected as returned and do not prevent new registration.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure AC2_UnusualProviderEvents()
    var
        Result: JsonObject;
        ApprovalId: Guid;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            SubscriptionExists := true;
            UnusualEvents := true;
            Result := Success(2, BuildRequest(2, EmptyGuid()));
            Assert.IsTrue(JsonText(Result).Contains('documents.invoice.received'), 'Unusual provider spelling preserved.');
            ApprovalId := Prepare(1);
            ApproveOnPage(ApprovalId);
            Result := Success(1, BuildRequest(1, ApprovalId));
            Assert.AreEqual(1, Posts, 'Unusual unrelated provider event does not block Register.');
            Cleanup();
        end;
    end;

    /// <summary>AC4/6: safe provider codes and ordinary public-address prose survive, address echoes do not.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure AC4_OrdinaryProviderError()
    var
        ApprovalId: Guid;
        ResponseText: Text;
        HttpStatus: Integer;
    begin
        foreach Lcid in Languages() do
            foreach HttpStatus in ProviderRefusalStatuses() do begin
            Initialize();
            ApprovalId := Prepare(1);
            ApproveOnPage(ApprovalId);
            PostStatus := HttpStatus;
            ProviderErrorBody := '{"code":"invalid_parameters","message":"Destination must be publicly reachable"}';
            ResponseText := Dispatch(1, BuildRequest(1, ApprovalId));
            Assert.IsTrue(ResponseText.Contains('invalid_parameters'), 'Provider webhook code retained.');
            Assert.IsTrue(ResponseText.Contains('Destination must be publicly reachable'), 'Safe ordinary prose retained.');
            Assert.IsTrue(ResponseText.Contains(Format(HttpStatus)), 'HTTP status retained.');
            AssertNoSecret(ResponseText);
            Cleanup();
        end;
    end;

    /// <summary>AC1/4: transport errors retain BC guidance; blocked writes fail, redirect outcomes remain unknown.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure AC1_AdapterFailureOutcomes()
    var
        ApprovalId: Guid;
        ResponseText: Text;
        Blocked: Boolean;
    begin
        foreach Lcid in Languages() do
            foreach Blocked in Booleans() do begin
                Initialize();
                ApprovalId := Prepare(1);
                ApproveOnPage(ApprovalId);
                BlockWrite := Blocked;
                RedirectWrite := not Blocked;
                ResponseText := Dispatch(1, BuildRequest(1, ApprovalId));
                Assert.IsTrue(ResponseText.Contains('"Error"'), 'Adapter refused.');
                if Blocked then begin
                    AssertApprovalState(ApprovalId, Enum::"Maventa Approval State ori"::Failed);
                    if Lcid = 1039 then
                        Assert.IsTrue(ResponseText.Contains('Viðbótastjórnun'), 'BC setting guidance retained.')
                    else
                        Assert.IsTrue(ResponseText.Contains('Extension Management'), 'BC setting guidance retained.');
                end else begin
                    AssertApprovalState(ApprovalId, Enum::"Maventa Approval State ori"::Unknown);
                    Assert.IsTrue(ResponseText.Contains('302'), 'Redirect status retained.');
                end;
                Assert.AreEqual(1, Posts, 'Write never retried.');
                Cleanup();
            end;
    end;

    /// <summary>AC1: a created subscription with an unusable response ID directs the caller to List, without a second write.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure AC1_CreatedWithoutId()
    var
        ApprovalId: Guid;
        ResponseText: Text;
        Result: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            ApprovalId := Prepare(1);
            ApproveOnPage(ApprovalId);
            MissingCreatedId := true;
            ResponseText := Dispatch(1, BuildRequest(1, ApprovalId));
            Assert.IsTrue(ResponseText.Contains('Maventa.Webhooks.List'), 'Created response points to List.');
            AssertApprovalState(ApprovalId, Enum::"Maventa Approval State ori"::Completed);
            Result := Success(1, BuildRequest(1, ApprovalId));
            Assert.IsTrue(Result.GetBoolean('alreadyProcessed'), 'Created operation stays completed.');
            Assert.AreEqual(1, Posts, 'Never creates again.');
            Cleanup();
        end;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa HTTP ori", OnTransportFailure, '', false, false)]
    local procedure MockTransport(TimeoutMs: Integer; ElapsedMs: BigInteger; var HttpAllowed: Boolean; var Handled: Boolean)
    begin
        Handled := true;
        HttpAllowed := not BlockWrite;
    end;

    /// <summary>AC1/6: sign-in can fail after an approved claim; no write is sent and the durable outcome is Failed.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure AC1_SignInAfterClaimFails()
    var
        Setup: Record "Maventa Setup ori";
        ApprovalId: Guid;
        Operation: Integer;
    begin
        foreach Lcid in Languages() do
            foreach Operation in WriteOperations() do begin
                Initialize();
                SubscriptionExists := Operation = 3;
                ApprovalId := Prepare(Operation);
                ApproveOnPage(ApprovalId);
                Setup.Get(ConnectionCode);
                Setup.ClearTokenCache();
                Setup."Token Expires At" := 0DT;
                Setup.Modify(true);
                Commit();
                TokenStatus := 403;
                AssertRightsRefusal(Operation, BuildRequest(Operation, ApprovalId));
                AssertApprovalState(ApprovalId, Enum::"Maventa Approval State ori"::Failed);
                Assert.AreEqual(0, Posts + Deletes, 'Sign-in refusal sends nothing.');
                Cleanup();
            end;
    end;

    /// <summary>AC6: all three types explain rights and company/key causes at sign-in in both languages.</summary>
    [Test]
    procedure AC6_AllSignInRefusals()
    var
        Operation: Integer;
        Status: Integer;
        ErrorCode: Text;
        ResponseText: Text;
    begin
        foreach Lcid in Languages() do
            foreach Operation in Operations() do
                foreach Status in SignInStatuses() do
                    foreach ErrorCode in SignInErrors() do begin
                        Initialize();
                        TokenStatus := Status;
                        TokenErrorBody := '{"error":"' + ErrorCode + '"}';
                        ResponseText := AssertRightsRefusal(Operation, BuildRequest(Operation, EmptyGuid()));
                        Assert.IsTrue(ResponseText.Contains(Format(Status, 0, 9)), 'HTTP status retained.');
                        Assert.IsTrue(ResponseText.Contains(ErrorCode), 'Safe OAuth code retained.');
                        if Lcid = 1039 then begin
                            Assert.IsTrue(ResponseText.Contains('fyrirtækisauðkenni'), 'Company ID cause named in Icelandic.');
                            Assert.IsTrue(ResponseText.Contains('API-lykla'), 'API key cause named in Icelandic.');
                        end else begin
                            Assert.IsTrue(ResponseText.Contains('company ID'), 'Company ID cause named in English.');
                            Assert.IsTrue(ResponseText.Contains('API keys'), 'API key cause named in English.');
                        end;
                        Assert.AreEqual(0, Gets + Posts + Deletes, 'Sign-in refusal prevents every company call.');
                        AssertNoApproval();
                        Cleanup();
                    end;
    end;

    local procedure SignInStatuses() Values: List of [Integer]
    begin
        Values.Add(400);
        Values.Add(401);
        Values.Add(403);
    end;

    local procedure SignInErrors() Values: List of [Text]
    begin
        Values.Add('invalid_scope');
        Values.Add('invalid_grant');
    end;

    local procedure Initialize()
    begin
        InitializeConnection('');
    end;

    local procedure InitializeConnection(RequestedCode: Code[20])
    var
        Setup: Record "Maventa Setup ori";
    begin
        if not Bound then
            Bound := BindSubscription(this);
        SetRole('MAV Admin ori');
        Calls := 0;
        Posts := 0;
        Deletes := 0;
        Gets := 0;
        BodyChecks := 0;
        ListStatus := 200;
        PostStatus := 201;
        DeleteStatus := 204;
        TokenStatus := 200;
        TokenErrorBody := '';
        WebhookAddress := AddressTok;
        MalformedList := false;
        SubscriptionExists := false;
        UseExternal := false;
        TransportFailure := false;
        UnusualEvents := false;
        BlockWrite := false;
        RedirectWrite := false;
        MissingCreatedId := false;
        ProviderErrorBody := '{"code":"invalid_parameters","message":"reflected"}';
        TokenScope := '';
        ConnectionCode := RequestedCode;
        if ConnectionCode = '' then
            ConnectionCode := CopyStr('X' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 20);
        Setup.Init();
        Setup.Code := ConnectionCode;
        Setup.Insert(true);
        Setup.Validate("Company Reference", CreateGuid());
        Setup.Modify(true);
        TokenMgt.StoreKey(false, ConnectionCode, false, SecretText.SecretStrSubstNo('X-MOCK-USER-KEY'));
        TokenMgt.StoreKey(false, ConnectionCode, true, SecretText.SecretStrSubstNo('X-MOCK-VENDOR-KEY'));
        Setup.Get(ConnectionCode);
        Setup.Validate(Enabled, true);
        Setup.Modify(true);
        Commit();
    end;

    local procedure Cleanup()
    var
        Approval: Record "Maventa Approval ori";
        Setup: Record "Maventa Setup ori";
    begin
        SetRole('MAV Admin ori');
        if Setup.Get(ConnectionCode) then
            Setup.Delete(true);
        SetRole('SUPER');
        Approval.SetRange("Connection Code", ConnectionCode);
        Approval.DeleteAll();
        SetRole('MAV Admin ori');
        Commit();
    end;

    local procedure SetRole(Role: Code[20])
    begin
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Permission mocking active.');
        LowerPermissions.SetExactPermissionSet(Role);
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('Maventa Test ori');
    end;

    local procedure BuildRequest(Operation: Integer; ApprovalId: Guid) Output: Text
    var
        Input: JsonObject;
    begin
        Input.Add('connectionCode', ConnectionCode);
        if Operation = 1 then
            Input.Add('address', WebhookAddress);
        if Operation = 3 then
            Input.Add('webhookId', IdTok);
        if not IsNullGuid(ApprovalId) then
            Input.Add('approvalId', LowerCase(Format(ApprovalId, 0, 4)));
        Input.WriteTo(Output);
    end;

    local procedure Prepare(Operation: Integer) ApprovalId: Guid
    var
        Result: JsonObject;
    begin
        Result := Success(Operation, BuildRequest(Operation, EmptyGuid()));
        Assert.IsTrue(Result.GetBoolean('approvalRequired'), 'Person approval required.');
        Assert.IsTrue(Result.GetText('pageReference').Contains('page=10075937'), 'Approval page link returned.');
        Evaluate(ApprovalId, Result.GetText('approvalId'));
    end;

    local procedure ApproveOnPage(ApprovalId: Guid)
    var
        Approval: Record "Maventa Approval ori";
        Approvals: TestPage "Maventa Approvals ori";
    begin
        Approval.Get(ApprovalId);
        Approvals.OpenView();
        Approvals.GoToRecord(Approval);
        Approvals.Approve.Invoke();
        Approvals.Close();
        Commit();
    end;

    local procedure Success(Operation: Integer; Input: Text): JsonObject
    var
        Response: JsonObject;
        TextResponse: Text;
    begin
        TextResponse := Dispatch(Operation, Input);
        Assert.IsTrue(Response.ReadFrom(TextResponse), 'JSON response.');
        Assert.AreEqual('Success', Response.GetText('status'), 'Success response: ' + TextResponse);
        exit(Response.GetObject('result'));
    end;

    local procedure ErrorResponse(Operation: Integer; Input: Text) Response: JsonObject
    var
        TextResponse: Text;
    begin
        TextResponse := Dispatch(Operation, Input);
        Assert.IsTrue(Response.ReadFrom(TextResponse), 'JSON error response.');
        Assert.AreEqual('Error', Response.GetText('status'), 'Expected refusal: ' + TextResponse);
        AssertNoSecret(TextResponse);
    end;

    local procedure Dispatch(Operation: Integer; Input: Text) ResponseText: Text
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContent: BigText;
        EmptyTask: Guid;
        ContentType: Text[100];
        ResponseTime: Duration;
    begin
        RequestContent.AddText(Input);
        Dispatcher.EnqueueAndProcess(TypeFor(Operation), Enum::"Message Version ori"::"1.0", '', 'X-WEBHOOK-59', 'text/json', RequestContent, EmptyTask, Lcid, LastMessageId, ResponseContent, ContentType, ResponseTime);
        ResponseContent.GetSubText(ResponseText, 1);
        AssertNoSecret(ResponseText);
    end;

    local procedure TypeFor(Operation: Integer): Enum "Message Type ori"
    begin
        case Operation of
            1:
                exit(Enum::"Message Type ori"::"Maventa.Webhook.Register");
            2:
                exit(Enum::"Message Type ori"::"Maventa.Webhooks.List");
            3:
                exit(Enum::"Message Type ori"::"Maventa.Webhook.Delete");
        end;
    end;

    local procedure AssertNoSecret(Value: Text)
    begin
        Assert.IsFalse(Value.Contains('X-SECRET'), 'No webhook key.');
        Assert.IsFalse(Value.Contains('ab+cd9'), 'No short webhook key.');
        Assert.IsFalse(Value.Contains('ab%2Bcd9'), 'No encoded short webhook key.');
        Assert.IsFalse(Value.Contains('X-OTHER-SECRET'), 'No changed webhook key.');
        Assert.IsFalse(Value.Contains('X-MOCK-TOKEN'), 'No bearer token.');
        Assert.IsFalse(Value.Contains('X-MOCK-USER-KEY'), 'No user key.');
        Assert.IsFalse(Value.Contains('X-MOCK-VENDOR-KEY'), 'No vendor key.');
        Assert.IsFalse(Value.Contains('X%2DSECRET'), 'No encoded key.');
    end;

    local procedure AssertSafeQueuedRequest()
    var
        Messages: TestPage "Messages ori";
        StoredText: Text;
    begin
        // Inspect the persisted request through Foundation's public Messages page and request factbox.
        SetRole('BIFROST Full ori');
        Messages.OpenView();
        Messages.Filter.SetFilter(Id, Format(LastMessageId, 0, 4));
        Assert.IsTrue(Messages.First(), 'Our queued message is visible on the public page.');
        StoredText := Messages.RequestData."Request Data".Value;
        Assert.IsTrue(StoredText.Contains('"redacted"'), 'The public factbox displays the persisted redaction placeholder.');
        AssertNoSecret(StoredText);
        Assert.IsFalse(StoredText.Contains('https://'), 'Complete request address redacted.');
        Messages.Close();
        SetRole('MAV Admin ori');
    end;

    local procedure AssertNoApproval()
    var
        Approval: Record "Maventa Approval ori";
    begin
        Approval.SetRange("Connection Code", ConnectionCode);
        Assert.IsTrue(Approval.IsEmpty(), 'Invalid requests create no approval.');
    end;

    local procedure ApprovalText(ApprovalId: Guid) Canonical: Text
    var
        Approval: Record "Maventa Approval ori";
        Stream: InStream;
    begin
        Approval.Get(ApprovalId);
        Approval.CalcFields("Canonical Request");
        Approval."Canonical Request".CreateInStream(Stream, TextEncoding::UTF8);
        Stream.ReadText(Canonical);
    end;

    local procedure AssertSafeApproval(ApprovalId: Guid)
    var
        Canonical: JsonObject;
        TextValue: Text;
    begin
        TextValue := ApprovalText(ApprovalId);
        AssertNoSecret(TextValue);
        Assert.IsFalse(TextValue.Contains('https://'), 'No address in approval.');
        Assert.IsTrue(Canonical.ReadFrom(TextValue), 'Canonical JSON.');
        if Canonical.Contains('host') then begin
            Assert.AreEqual('example.invalid', Canonical.GetText('host'), 'Host only.');
            Assert.AreEqual(ApprovalMgt.PayloadHash(WebhookAddress), Canonical.GetText('addressSha256'), 'Exact address digest.');
        end;
    end;

    local procedure ReadToken(Value: Text) Token: JsonToken
    begin
        Token.ReadFrom(Value);
    end;

    local procedure JsonText(Value: JsonObject) TextValue: Text
    begin
        Value.WriteTo(TextValue);
    end;

    local procedure EmptyGuid() Value: Guid
    begin
        Clear(Value);
    end;

    local procedure Languages() Values: List of [Integer]
    begin
        Values.Add(1033);
        Values.Add(1039);
    end;

    local procedure Operations() Values: List of [Integer]
    begin
        Values.Add(1);
        Values.Add(2);
        Values.Add(3);
    end;

    local procedure WriteOperations() Values: List of [Integer]
    begin
        Values.Add(1);
        Values.Add(3);
    end;

    local procedure Booleans() Values: List of [Boolean]
    begin
        Values.Add(false);
        Values.Add(true);
    end;

    local procedure InvalidAddresses() Values: List of [Text]
    begin
        Values.Add('');
        Values.Add('http://example.invalid/hook/X-SECRET');
        Values.Add('https://user:password@example.invalid/hook/X-SECRET');
        Values.Add('https://example.invalid/hook/X-SECRET#fragment');
        Values.Add('https://example.invalid/hook with space/X-SECRET');
        Values.Add('https:///X-SECRET');
    end;

    local procedure InvalidConnectionCodes() Values: List of [Text]
    begin
        Values.Add('');
        Values.Add(' ');
        Values.Add('X12345678901234567890');
        Values.Add(' XBAD');
    end;

    local procedure EventVariants() Values: List of [Text]
    begin
        Values.Add('[]');
        Values.Add('["UNACKNOWLEDGED_WEBHOOKS"]');
        Values.Add('["UNACKNOWLEDGED_WEBHOOKS","DOCUMENTS.*.RECEIVED","UNACKNOWLEDGED_WEBHOOKS"]');
    end;

    local procedure InvalidEvents() Values: List of [Text]
    begin
        Values.Add('"DOCUMENTS.*.RECEIVED"');
        Values.Add('[""]');
        Values.Add('[1]');
        Values.Add('["documents.*.received"]');
        Values.Add('["DOCUMENTS..RECEIVED"]');
        Values.Add('["DOCUMENTS.INV*.RECEIVED"]');
    end;

    local procedure EchoBodies() Values: List of [Text]
    begin
        Values.Add('{"code":"invalid_parameters","message":"reflected /hook/X-SECRET?key=X-SECRET"}');
        Values.Add('{"code":"invalid_parameters","message":"reflected %2Fhook%2FX%2DSECRET%3Fkey%3DX%2DSECRET"}');
        Values.Add('{"code":"invalid_parameters","details":["reflected key=X-SECRET"]}');
        Values.Add('{"code":"X-SECRET","message":"reflected secret as code"}');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa Webhook Mgt ori", OnInspectWebhookBody, '', false, false)]
    local procedure InspectActualBody(Payload: JsonObject)
    begin
        BodyChecks += 1;
        Assert.AreEqual('WEBHOOK', Payload.GetText('destination_type'), 'Actual destination type.');
        Assert.AreEqual(WebhookAddress, Payload.GetText('destination'), 'Actual address sent.');
        Assert.AreEqual('DOCUMENTS.*.RECEIVED', Payload.GetArray('events').GetText(0), 'Default event sent.');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa HTTP ori", OnBeforeSendRequest, '', false, false)]
    local procedure MockHttp(Method: Text; Url: Text; PublicBodyPart: Text; HasToken: Boolean; var Sent: Boolean; var StatusCode: Integer; var Body: Text; var RetryAfter: Text; var Handled: Boolean)
    var
        Row: JsonObject;
        Rows: JsonArray;
        Events: JsonArray;
    begin
        Calls += 1;
        Handled := true;
        Sent := true;
        RetryAfter := '0';
        AssertNoSecret(PublicBodyPart);
        if Url.EndsWith('/oauth2/token') then begin
            Assert.AreEqual('POST', Method, 'OAuth method.');
            TokenScope := PublicBodyPart;
            StatusCode := TokenStatus;
            Body := TokenTok;
            if TokenStatus <> 200 then
                Body := TokenErrorBody;
            exit;
        end;
        Assert.IsTrue(HasToken, 'Every company call carries bearer token.');
        Assert.IsTrue(Url.StartsWith('https://ax-stage.maventa.com/v1/company/notifications'), 'Company endpoint only.');
        if Method = 'GET' then begin
            Assert.IsTrue(Url.EndsWith('/v1/company/notifications'), 'Exact list path.');
            Gets += 1;
            StatusCode := ListStatus;
            if MalformedList then begin
                Body := '{"unexpected":true}';
                exit;
            end;
            if SubscriptionExists then begin
                Row.Add('id', IdTok);
                Row.Add('destination_type', 'WEBHOOK');
                if UseExternal then
                    Row.Add('destination', 'https://external-user:external-password@example.invalid/hook/X-SECRET?key=X-SECRET')
                else
                    Row.Add('destination', WebhookAddress);
                if UnusualEvents then
                    Events.Add('documents.invoice.received')
                else
                    Events.Add('DOCUMENTS.*.RECEIVED');
                Row.Add('events', Events);
                Rows.Add(Row);
            end;
            Rows.WriteTo(Body);
            exit;
        end;
        if Method = 'POST' then begin
            Assert.IsTrue(Url.EndsWith('/v1/company/notifications'), 'Exact registration path.');
            Assert.IsTrue(PublicBodyPart.Contains('[redacted]'), 'Transport projection masks destination.');
            Posts += 1;
            StatusCode := PostStatus;
            Body := '{"id":"00000000-0000-0000-0000-000000000059"}';
            if StatusCode = 201 then
                SubscriptionExists := true;
        end else begin
            Assert.AreEqual('DELETE', Method, 'Delete method.');
            Assert.IsTrue(Url.EndsWith('/v1/company/notifications/' + IdTok), 'Exact delete path.');
            Assert.AreEqual(2, Gets, 'Two membership reads precede DELETE.');
            Deletes += 1;
            StatusCode := DeleteStatus;
            SubscriptionExists := false;
            Body := '';
        end;
        if MissingCreatedId and (Method = 'POST') then
            Body := '{}';
        if RedirectWrite then
            StatusCode := 302;
        if StatusCode >= 400 then
            Body := ProviderErrorBody;
        if TransportFailure or BlockWrite then begin
            Sent := false;
            StatusCode := 0;
        end;
    end;

    /// <summary>Simulates a person explicitly accepting the real page confirmation.</summary>
    [ConfirmHandler]
    procedure ConfirmPerson(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;
}
