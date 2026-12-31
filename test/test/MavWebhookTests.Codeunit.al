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
        ProviderErrorBody: Text;
        TokenScope: Text;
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
            Assert.AreEqual(0, Calls, 'Preparing never calls Maventa.');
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
            ApprovalId := Prepare(1);
            ApproveOnPage(ApprovalId);
            Result := Success(1, BuildRequest(1, ApprovalId));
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
            Assert.AreEqual(0, Calls, 'Delete preparation makes no calls.');
            ApproveOnPage(ApprovalId);
            Result := Success(3, BuildRequest(3, ApprovalId));
            Assert.IsTrue(Result.GetBoolean('deleted'), 'Provider confirmed removal.');
            Assert.AreEqual(1, Gets, 'Read company list before delete.');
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
        Address: Text;
        Input: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            foreach Address in InvalidAddresses() do begin
                Input.ReadFrom(BuildRequest(1, EmptyGuid()));
                Input.Replace('address', Address);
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
            Assert.AreEqual(0, Calls, 'Preparation calls no provider.');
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
            Result := Success(3, BuildRequest(3, EmptyGuid()));
            Assert.IsTrue(Result.GetBoolean('approvalRequired'), 'One-character connection for Delete.');
            Result := Success(2, BuildRequest(2, EmptyGuid()));
            Assert.AreEqual(0, Result.GetArray('webhooks').Count(), 'One-character connection for List.');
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
                Assert.AreEqual(0, Calls, 'Events preparation uses no HTTP.');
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
            Assert.AreEqual(0, Calls, 'Changed digest cannot use approval.');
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
                Assert.IsFalse(ResponseText.Contains('reflected'), 'Provider prose entirely omitted.');
                AssertSafeApproval(ApprovalId);
                AssertSafeQueuedRequest();
                Assert.AreEqual(1, Posts, '400 not retried.');
                Cleanup();
            end;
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
                SubscriptionExists := Exists;
                DeleteStatus := 404;
                ApprovalId := Prepare(3);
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
                    ApprovalId := Prepare(Operation);
                    ApproveOnPage(ApprovalId);
                    MalformedList := Malformed;
                    if not Malformed then
                        ListStatus := 403;
                    ErrorResponse(Operation, BuildRequest(Operation, ApprovalId));
                    Assert.AreEqual(0, Posts + Deletes, 'Unreadable list prevents every write.');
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
                ErrorResponse(Operation, BuildRequest(Operation, ApprovalId));
                Assert.AreEqual(1, Posts + Deletes, 'No retry or replay of uncertain write.');
                AssertSafeApproval(ApprovalId);
                Cleanup();
            end;
    end;

    /// <summary>AC1/6: a reader cannot prepare either write; pending approvals cannot send; refused sign-in cannot write.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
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
                ApprovalId := Prepare(Operation);
                ErrorResponse(Operation, BuildRequest(Operation, ApprovalId));
                Assert.AreEqual(0, Calls, 'Pending approval cannot call.');
                ApproveOnPage(ApprovalId);
                TokenStatus := 401;
                ErrorResponse(Operation, BuildRequest(Operation, ApprovalId));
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
                Assert.IsTrue(Notes.Contains('job queue category'), 'Concurrent receive guidance.');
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
        MalformedList := false;
        SubscriptionExists := false;
        UseExternal := false;
        TransportFailure := false;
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
            Input.Add('address', AddressTok);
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

    local procedure ErrorResponse(Operation: Integer; Input: Text)
    var
        Response: JsonObject;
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
        Assert.IsFalse(Value.Contains('X-OTHER-SECRET'), 'No changed webhook key.');
        Assert.IsFalse(Value.Contains('X-MOCK-TOKEN'), 'No bearer token.');
        Assert.IsFalse(Value.Contains('X-MOCK-USER-KEY'), 'No user key.');
        Assert.IsFalse(Value.Contains('X-MOCK-VENDOR-KEY'), 'No vendor key.');
        Assert.IsFalse(Value.Contains('X%2DSECRET'), 'No encoded key.');
    end;

    local procedure AssertSafeQueuedRequest()
    var
        TempBlob: Codeunit "Temp Blob";
        Message: RecordRef;
        RequestField: FieldRef;
        Stream: InStream;
        StoredText: Text;
    begin
        // Read our synthetic message through AL record metadata: Foundation keeps the typed table internal.
        SetRole('SUPER'); // Observe only our own synthetic queue row; operation dispatches remain restricted.
        Message.Open(10077897);
        Message.Field(1).SetRange(LastMessageId);
        Assert.IsTrue(Message.FindFirst(), 'Our queued message exists.');
        RequestField := Message.Field(8);
        RequestField.CalcField();
        TempBlob.FromFieldRef(RequestField);
        TempBlob.CreateInStream(Stream, TextEncoding::UTF8);
        Stream.Read(StoredText);
        AssertNoSecret(StoredText);
        Assert.IsFalse(StoredText.Contains('https://'), 'Complete request address redacted.');
        Message.Close();
        SetRole('MAV Admin ori');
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
            Assert.AreEqual(ApprovalMgt.PayloadHash(AddressTok), Canonical.GetText('addressSha256'), 'Exact address digest.');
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
        Values.Add('null');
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
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa Webhook Mgt ori", OnInspectWebhookBody, '', false, false)]
    local procedure InspectActualBody(Payload: JsonObject)
    begin
        BodyChecks += 1;
        Assert.AreEqual('WEBHOOK', Payload.GetText('destination_type'), 'Actual destination type.');
        Assert.AreEqual(AddressTok, Payload.GetText('destination'), 'Actual address sent.');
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
                    Row.Add('destination', AddressTok);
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
            Assert.AreEqual(1, Gets, 'Membership read precedes DELETE.');
            Deletes += 1;
            StatusCode := DeleteStatus;
            SubscriptionExists := false;
            Body := '';
        end;
        if StatusCode >= 400 then
            Body := ProviderErrorBody;
        if TransportFailure then begin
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
