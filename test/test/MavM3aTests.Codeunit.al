namespace Origo.Bifrost.Maventa.Test;

using Microsoft.Sales.History;
using Origo.Bifrost;
using Origo.Bifrost.Maventa;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;
using System.Text;
using System.Utilities;

/// <summary>M3a issue #20: public dispatch, person approval, immutable binary sends and recovery in both supported languages.</summary>
codeunit 99620 "Mav M3a Tests ori"
{
    Subtype = Test;
    TestPermissions = Restrictive;
    TestHttpRequestPolicy = BlockOutboundRequests;
    EventSubscriberInstance = Manual;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        Assert: Codeunit "Library Assert";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        PermissionsMock: Codeunit "Permissions Mock";
        Tokens: Codeunit "Maventa Token ori";
        SourceId: RecordId;
        Request: JsonObject;
        ConnectionCode: Code[20];
        StagingId: Guid;
        InvoiceId: Guid;
        Lcid: Integer;
        Calls: Integer;
        Writes: Integer;
        Reads: Integer;
        RefusalBody: Text;
        PostStatus: Integer;
        ReadStatus: Integer;
        ActionsStatus: Integer;
        ClockOffset: Integer;
        Bound: Boolean;
        UiFixture: Boolean;
        ConfirmAnswer: Boolean;
        UnexpectedCall: Boolean;
        MalformedAnswer: Boolean;
        OriginalBody: Text;
        LastBody: Text;
        XmlText: Text;
        Paths: List of [Text];

    /// <summary>AC01/02: invoice and credit memo approval each sends once and replay uses the same UUID without HTTP.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC01_AC02_ApprovedDocuments_SendOnce()
    var
        Kind: Integer;
        Response: JsonObject;
        Before: Integer;
        Reordered: JsonObject;
        Value: JsonToken;
        Keys: List of [Text];
        KeyIndex: Integer;
    begin
        // Story #20 AC01/02 | Time: current clock for approval expiry | Risk: Foundation public dispatch and staging.
        foreach Lcid in Languages() do
            for Kind := 1 to 2 do begin
                Initialize(Kind = 2);
                PrepareAndApprove();
                Response := Dispatch(Request, false);
                AssertState(Response, 'Sent');
                Assert.AreEqual(1, Writes, 'One invoice POST.');
                Assert.AreEqual(2, Calls, 'Token plus one POST.');
                Before := Calls;
                Response := Dispatch(Request, false);
                AssertState(Response, 'Sent');
                Assert.IsTrue(Response.GetObject('result').GetBoolean('duplicate'), 'Replay is marked duplicate.');
                Assert.AreEqual(Before, Calls, 'Sent replay makes no HTTP call.');
                Clear(Reordered);
                Keys := Request.Keys();
                for KeyIndex := Keys.Count() downto 1 do begin
                    Request.Get(Keys.Get(KeyIndex), Value);
                    Reordered.Add(Keys.Get(KeyIndex), Value);
                end;
                Response := Dispatch(Reordered, false);
                AssertState(Response, 'Sent');
                Assert.AreEqual(Before, Calls, 'JSON property ordering does not change the intent.');
                Assert.IsTrue(LastBody.Contains('filename="invoice.xml"'), 'Multipart filename.');
                Assert.IsTrue(LastBody.Contains(XmlText), 'The original XML bytes are present without XML serialization.');
                Assert.IsTrue(LastBody.Contains('name="disabled_routes[]"'), 'Explicit disabled fallback routes.');
                Cleanup();
            end;
    end;

    /// <summary>AC01: preparation and an unapproved completion make no provider call.</summary>
    [Test]
    procedure Scenario_AC01_PendingApproval_NoHttp()
    var
        Response: JsonObject;
    begin
        // Story #20 AC01 | Time: none | Risk: None.
        foreach Lcid in Languages() do begin
            Initialize(false);
            Response := Dispatch(Request, false);
            AssertState(Response, 'Prepared');
            Request.Add('approvalId', Response.GetObject('result').GetText('approvalId'));
            AssertRefused(Request);
            Assert.AreEqual(0, Calls, 'Pending approval cannot send or acquire a token.');
            Cleanup();
        end;
    end;

    /// <summary>Issue 45: an unsent invoice of a deleted connection does not hand out its unusable approval id to the new connection.</summary>
    [Test]
    procedure Issue45_RecreatedConnection_PrepareAgainRefused()
    var
        Setup: Record "Maventa Setup ori";
        NewSetup: Record "Maventa Setup ori";
        Response: JsonObject;
        ResponseText: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize(false);
            AssertState(Dispatch(Request, false), 'Prepared');
            AssertState(Dispatch(Request, false), 'Prepared'); // The same connection still returns its intent.
            PermissionsMock.Stop(); // Replaces the synthetic connection for the same company.
            Setup.Get(ConnectionCode);
            Setup.Delete(true);
            Clear(NewSetup);
            NewSetup.Code := ConnectionCode;
            NewSetup.Insert(true);
            NewSetup.Validate("Company Reference", Setup."Company Reference");
            NewSetup.Modify(true);
            Tokens.StoreKey(false, ConnectionCode, false, SecretText.SecretStrSubstNo('bift-m3a-user-key'));
            Tokens.StoreKey(false, ConnectionCode, true, SecretText.SecretStrSubstNo('bift-m3a-vendor-key'));
            NewSetup.Get(ConnectionCode);
            NewSetup.Validate(Enabled, true);
            NewSetup.Modify(true);
            Commit();
            PermissionsMock.Start();
            SetRole('MAV Send ori');
            Response := Dispatch(Request, false);
            Response.WriteTo(ResponseText);
            Assert.AreEqual('Error', Response.GetText('status'), ResponseText);
            if Lcid = 1039 then
                Assert.IsTrue(ResponseText.Contains('Tengingunni ' + ConnectionCode + ' var eytt'), ResponseText)
            else
                Assert.IsTrue(ResponseText.Contains('Connection ' + ConnectionCode + ' was deleted and created again'), ResponseText);
            Assert.AreEqual(0, Calls, 'No provider call.');
            Cleanup();
        end;
    end;

    /// <summary>AC01: every required input and unknown input refuse before HTTP or intent creation.</summary>
    [Test]
    procedure Scenario_AC01_MissingUnknownInvalidFields_NoEffects()
    var
        Exchange: Record "Maventa Exchange Entry ori";
        Candidate: JsonObject;
        Name: Text;
        Value: JsonToken;
    begin
        // Story #20 AC01 | Time: none | Risk: None.
        foreach Lcid in Languages() do begin
            Initialize(false);
            foreach Name in Request.Keys() do begin
                Candidate := Request.Clone().AsObject();
                Candidate.Remove(Name);
                AssertRefused(Candidate);
                Candidate := Request.Clone().AsObject();
                Candidate.Replace(Name, '');
                AssertRefused(Candidate);
                Candidate.Replace(Name, false);
                AssertRefused(Candidate);
                Value.ReadFrom('null');
                Candidate.Replace(Name, Value);
                AssertRefused(Candidate);
            end;
            Candidate := Request.Clone().AsObject();
            Candidate.Add('unexpected', 'no');
            AssertRefused(Candidate);
            Candidate := Request.Clone().AsObject();
            Candidate.Add('approvalId', Format(CreateGuid(), 0, 4));
            AssertRefused(Candidate);
            Candidate.Replace('approvalId', '');
            AssertRefused(Candidate);
            Candidate.Replace('approvalId', '00000000-0000-0000-0000-000000000000');
            AssertRefused(Candidate);
            Exchange.SetRange("Connection Code", ConnectionCode);
            Assert.IsTrue(Exchange.IsEmpty(), 'Invalid requests create no intent.');
            Assert.AreEqual(0, Calls, 'All input refusals occur before HTTP.');
            Cleanup();
        end;
    end;

    /// <summary>AC01: unknown, duplicate, empty and unsafe routes, changed kind and missing source refuse.</summary>
    [Test]
    procedure Scenario_AC01_RouteAndSourceBoundaries_Refuse()
    var
        Candidate: JsonObject;
        Routes: JsonArray;
        TextValue: Text;
        Cases: List of [Text];
        LongText: Text;
    begin
        // Story #20 AC01 | Time: none | Risk: None.
        Cases.Add('["email","print","email"]');
        Cases.Add('["email","print","einvoice","other"]');
        Cases.Add('["consumer"]');
        Cases.Add('[null]');
        foreach Lcid in Languages() do begin
            Initialize(false);
            foreach TextValue in Cases do begin
                Candidate := Request.Clone().AsObject();
                Routes.ReadFrom(TextValue);
                Candidate.Replace('disabledRoutes', Routes);
                AssertRefused(Candidate);
            end;
            Candidate := Request.Clone().AsObject();
            Candidate.Replace('sourceRecordId', '18: X-MISSING');
            AssertRefused(Candidate);
            Candidate := Request.Clone().AsObject();
            Candidate.Replace('format', 'PEPPOLBIS20');
            AssertRefused(Candidate);
            Candidate := Request.Clone().AsObject();
            Candidate.Replace('fileName', '../invoice.xml');
            AssertRefused(Candidate);
            LongText := PadStr('X', 251, 'X');
            Candidate := Request.Clone().AsObject();
            Candidate.Replace('recipientAddress', LongText);
            AssertRefused(Candidate);
            Candidate := Request.Clone().AsObject();
            Candidate.Replace('recipientOperator', LongText);
            AssertRefused(Candidate);
            Assert.AreEqual(0, Calls, 'Boundary refusals make no HTTP calls.');
            Cleanup();
        end;
    end;

    /// <summary>AC01/02: payload-bound approval rejects changed route and credential revision before a token request.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC01_AC02_ChangedApproval_Refuses()
    var
        Candidate: JsonObject;
    begin
        // Story #20 AC01/02 | Time: current approval clock | Risk: None.
        foreach Lcid in Languages() do begin
            Initialize(false);
            PrepareAndApprove();
            Candidate := Request.Clone().AsObject();
            Candidate.Replace('recipientAddress', 'X-OTHER');
            AssertRefused(Candidate);
            Candidate := Request.Clone().AsObject();
            Candidate.Replace('approvalId', Format(CreateGuid(), 0, 4));
            AssertRefused(Candidate);
            PermissionsMock.Stop();
            Tokens.StoreKey(false, ConnectionCode, false, SecretText.SecretStrSubstNo('bift-m3a-changed-key'));
            Commit();
            PermissionsMock.Start();
            SetRole('MAV Send ori');
            AssertRefused(Request);
            Assert.AreEqual(0, Calls, 'Changed approved request makes zero HTTP calls.');
            Cleanup();
        end;
    end;

    /// <summary>AC01: expiry and a person refusing confirmation cannot authorize a write.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC01_ExpiredApproval_Refuses()
    begin
        // Story #20 AC01 | Time: deterministic +16 minutes on approval clock | Risk: None.
        foreach Lcid in Languages() do begin
            Initialize(false);
            PrepareAndApprove();
            ClockOffset := 16 * 60 * 1000;
            AssertRefused(Request);
            Assert.AreEqual(0, Calls, 'Expired approval refuses before HTTP.');
            Cleanup();
        end;
    end;

    /// <summary>AC03: an accepted timeout is resolved by two reads, never a second POST.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC03_TimeoutAccepted_ReconcilesWithoutPost()
    var
        Response: JsonObject;
    begin
        // Story #20 AC03 | Time: no elapsed wait; transport status zero is a synthetic timeout | Risk: None.
        foreach Lcid in Languages() do begin
            Initialize(false);
            PrepareAndApprove();
            PostStatus := 0;
            Response := Dispatch(Request, false);
            AssertState(Response, 'Unknown');
            Assert.AreEqual(1, Writes, 'One uncertain POST.');
            Response := Dispatch(Request, false);
            AssertState(Response, 'Sent');
            Assert.AreEqual(1, Writes, 'Accepted timeout never resends.');
            Assert.AreEqual(2, Reads, 'Invoice and actions are both read.');
            Cleanup();
        end;
    end;

    /// <summary>AC03: confirmed absence retries only the exact persisted UUID, multipart bytes and route.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC03_ConfirmedAbsent_RetriesFrozenBytes()
    var
        Response: JsonObject;
    begin
        // Story #20 AC03 | Time: none | Risk: mock-only retry, never live acceptance.
        foreach Lcid in Languages() do begin
            Initialize(false);
            PrepareAndApprove();
            PostStatus := 503;
            Response := Dispatch(Request, false);
            AssertState(Response, 'Unknown');
            OriginalBody := LastBody;
            Clear(RefusalBody);
        PostStatus := 201;
            ReadStatus := 404;
            ActionsStatus := 404;
            Response := Dispatch(Request, false);
            AssertState(Response, 'Sent');
            Assert.AreEqual(2, Writes, 'Only confirmed absence permits one recovery POST.');
            Assert.AreEqual(2, Reads, 'Both absence reads precede recovery.');
            Assert.AreEqual(OriginalBody, LastBody, 'Retry multipart bytes, UUID, file and route remain identical.');
            Cleanup();
        end;
    end;

    /// <summary>AC03: one absent read and one refused read cannot authorize retry.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC03_UnconfirmedAbsence_NoRetry()
    var
        Response: JsonObject;
    begin
        // Story #20 AC03 | Time: none | Risk: None.
        foreach Lcid in Languages() do begin
            Initialize(false);
            PrepareAndApprove();
            PostStatus := 500;
            Response := Dispatch(Request, false);
            AssertState(Response, 'Unknown');
            ReadStatus := 404;
            ActionsStatus := 403;
            Response := Dispatch(Request, false);
            AssertState(Response, 'Unknown');
            Assert.AreEqual(1, Writes, 'No retry without confirmed absence from both reads.');
            Assert.AreEqual(2, Reads, '400/404/403 reads do not retry.');
            Cleanup();
        end;
    end;

    /// <summary>AC04: terminal refusal retains recovery bytes and never exposes the provider body.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC04_ProviderRefusal_PreservesIntent()
    var
        Exchange: Record "Maventa Exchange Entry ori";
        Response: JsonObject;
        Before: Integer;
    begin
        // Story #20 AC04 | Time: none | Risk: None.
        foreach Lcid in Languages() do begin
            Initialize(false);
            PrepareAndApprove();
            PostStatus := 400;
            Response := Dispatch(Request, false);
            AssertState(Response, 'Failed');
            Exchange.SetRange("Connection Code", ConnectionCode);
            Exchange.FindFirst();
            Exchange.CalcFields(Payload);
            Assert.IsTrue(Exchange.Payload.HasValue(), 'Failure retains immutable recovery bytes.');
            Before := Calls;
            Response := Dispatch(Request, false);
            AssertState(Response, 'Failed');
            Assert.AreEqual(Before, Calls, 'Terminal failure replay makes no HTTP.');
            Cleanup();
        end;
    end;

    /// <summary>AC04: Omit Commit refuses before consuming staging, making an intent or calling HTTP.</summary>
    [Test]
    procedure Scenario_AC04_OmitCommit_NoEffects()
    var
        Exchange: Record "Maventa Exchange Entry ori";
        Staging: Codeunit "Blob Staging ori";
        Response: JsonObject;
    begin
        // Story #20 AC04 | Time: none | Risk: Foundation direct public dispatch.
        foreach Lcid in Languages() do begin
            Initialize(false);
            Response := Dispatch(Request, true);
            Assert.AreEqual('Error', Response.GetText('status'), 'Omit Commit is refused.');
            Assert.IsTrue(Staging.Exists(StagingId), 'Staging remains untouched.');
            Exchange.SetRange("Connection Code", ConnectionCode);
            Assert.IsTrue(Exchange.IsEmpty(), 'No durable intent is prepared.');
            Assert.AreEqual(0, Calls, 'No HTTP call.');
            Cleanup();
        end;
    end;

    /// <summary>AC01: read, customer admin and partner admin capabilities cannot send.</summary>
    [Test]
    procedure Scenario_AC01_WithoutSendCapability_Denied()
    var
        Role: Code[20];
        Roles: List of [Code[20]];
    begin
        // Story #20 AC01 | Time: none | Risk: actual restricted permission sets, no SUPER dispatch.
        Roles.Add('BIFROST MAVRead ori');
        Roles.Add('MAV Admin ori');
        Roles.Add('MAV PtnrAdmin ori');
        foreach Lcid in Languages() do begin
            Initialize(false);
            foreach Role in Roles do begin
                SetRole(Role);
                AssertRefused(Request);
            end;
            Assert.AreEqual(0, Calls, 'Denied roles make no HTTP calls.');
            Cleanup();
        end;
    end;

    /// <summary>AC01: empty, single and combined provider route selections are accepted and frozen.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC01_ValidRouteBoundaries_Send()
    var
        Routes: JsonArray;
        Cases: List of [Text];
        Value: Text;
        Response: JsonObject;
    begin
        // Story #20 AC01 | Time: none | Risk: provider routing remains mocked.
        Cases.Add('[]');
        Cases.Add('["email"]');
        Cases.Add('["email","print","einvoice"]');
        foreach Lcid in Languages() do
            foreach Value in Cases do begin
                Initialize(false);
                Routes.ReadFrom(Value);
                Request.Replace('disabledRoutes', Routes);
                PrepareAndApprove();
                Response := Dispatch(Request, false);
                AssertState(Response, 'Sent');
                Assert.AreEqual(1, Writes, 'One POST for each approved route selection.');
                Cleanup();
            end;
    end;

    /// <summary>AC01: malformed, empty, mismatched and oversized staged files cannot prepare an intent.</summary>
    [Test]
    procedure Scenario_AC01_InvalidStaging_NoEffects()
    var
        Setup: Record "Maventa Setup ori";
        Staging: Codeunit "Blob Staging ori";
        Blob: Codeunit "Temp Blob";
        OutStr: OutStream;
        InStr: InStream;
        Values: List of [Text];
        Value: Text;
        Candidate: JsonObject;
    begin
        // Story #20 AC01 | Time: none | Risk: owned staging consumed only during fixture cleanup.
        Values.Add('');
        Values.Add('<broken>');
        Values.Add('<Invoice/>');
        foreach Lcid in Languages() do begin
            Initialize(false);
            Candidate := Request.Clone().AsObject();
            Candidate.Replace('stagingId', Format(CreateGuid(), 0, 4));
            AssertRefused(Candidate);
            foreach Value in Values do begin
                Staging.Take(StagingId, Blob);
                Clear(Blob);
                Blob.CreateOutStream(OutStr, TextEncoding::UTF8);
                OutStr.WriteText(Value);
                Blob.CreateInStream(InStr);
                StagingId := Staging.Create(InStr, 'invoice.xml', 'application/xml', 'X-M3A-TEST');
                Request.Replace('stagingId', Format(StagingId, 0, 4));
                Commit();
                AssertRefused(Request);
            end;
            Staging.Take(StagingId, Blob);
            Clear(Blob);
            Blob.CreateOutStream(OutStr, TextEncoding::UTF8);
            OutStr.WriteText(XmlText.Replace(ConnectionCode, 'X-WRONG-DOCUMENT'));
            Blob.CreateInStream(InStr);
            StagingId := Staging.Create(InStr, 'invoice.xml', 'application/xml', 'X-M3A-TEST');
            Request.Replace('stagingId', Format(StagingId, 0, 4));
            Commit();
            AssertRefused(Request);
            PermissionsMock.Stop();
            Setup.Get(ConnectionCode);
            Setup."Max File Bytes" := 1;
            Setup.Modify();
            Commit();
            PermissionsMock.Start();
            SetRole('MAV Send ori');
            AssertRefused(Request);
            Assert.AreEqual(0, Calls, 'Invalid files cause no token or invoice call.');
            Cleanup();
        end;
    end;

    /// <summary>AC01: refused file metadata rolls back Take and leaves no exchange entry or provider call.</summary>
    [Test]
    procedure Scenario_AC01_RefusedFile_RestoresStaging()
    var
        Exchange: Record "Maventa Exchange Entry ori";
        TempArgument: Record "Message Argument ori" temporary;
        Staging: Codeunit "Blob Staging ori";
        SendMgt: Codeunit "Maventa Send Mgt ori";
        OriginalLanguage: Integer;
    begin
        // Story #20 AC01 | Time: none | Risk: Take must roll back before the intent commit.
        OriginalLanguage := GlobalLanguage();
        foreach Lcid in Languages() do begin
            // [GIVEN] A committed owned file whose staged name differs from the requested name.
            Initialize(false);
            GlobalLanguage(Lcid);
            Request.Replace('fileName', 'different.xml');
            TempArgument.SetRequestJson(Request);
            Commit();

            // [WHEN] File validation errors after taking the staged bytes.
            asserterror SendMgt.Execute(TempArgument);

            // [THEN] The transaction restores the file; public dispatch has the same refusal behavior.
            Assert.IsTrue(Staging.Exists(StagingId), 'Refused file metadata restores staging.');
            AssertRefused(Request);
            Assert.IsTrue(Staging.Exists(StagingId), 'Public dispatch preserves staging after refusal.');
            Exchange.SetRange("Connection Code", ConnectionCode);
            Assert.IsTrue(Exchange.IsEmpty(), 'Refused file metadata creates no exchange entry.');
            Assert.AreEqual(0, Calls, 'Refused file metadata makes no provider call.');
            Cleanup();
        end;
        GlobalLanguage(OriginalLanguage);
    end;

    /// <summary>AC03: an active claimed operation cannot send again, and bounded failed reads cannot authorize retry.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC03_ActiveClaimAndReadRetries_NoResend()
    var
        Exchange: Record "Maventa Exchange Entry ori";
        Response: JsonObject;
    begin
        // Story #20 AC03 | Time: current claim timestamp; synthetic concurrent request | Risk: None.
        foreach Lcid in Languages() do begin
            Initialize(false);
            PrepareAndApprove();
            PostStatus := 503;
            Response := Dispatch(Request, false);
            AssertState(Response, 'Unknown');
            PermissionsMock.Stop();
            Exchange.SetRange("Connection Code", ConnectionCode);
            Exchange.FindFirst();
            Exchange.State := Exchange.State::Sending;
            Exchange."Attempted At" := CurrentDateTime();
            Exchange.Modify();
            Commit();
            PermissionsMock.Start();
            SetRole('MAV Send ori');
            Response := Dispatch(Request, false);
            AssertState(Response, 'Sending');
            Assert.AreEqual(1, Writes, 'Active concurrent claim cannot send.');
            Assert.AreEqual(0, Reads, 'Active claim does not reconcile prematurely.');
            PermissionsMock.Stop();
            Exchange.Get(Exchange."Entry Id");
            Exchange.State := Exchange.State::Unknown;
            Exchange.Modify();
            Commit();
            PermissionsMock.Start();
            SetRole('MAV Send ori');
            ReadStatus := 503;
            ActionsStatus := 403;
            Response := Dispatch(Request, false);
            AssertState(Response, 'Unknown');
            Assert.AreEqual(1, Writes, 'Uncertain reconciliation does not send.');
            Assert.AreEqual(3, Reads, 'Three bounded invoice reads stop reconciliation before actions.');
            Cleanup();
        end;
    end;

    /// <summary>AC04: a malformed success answer is uncertain and never leaks provider text.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC04_InvalidProviderSuccess_StaysUnknown()
    var
        Response: JsonObject;
    begin
        // Story #20 AC04 | Time: none | Risk: None.
        foreach Lcid in Languages() do begin
            Initialize(false);
            PrepareAndApprove();
            MalformedAnswer := true;
            Response := Dispatch(Request, false);
            AssertState(Response, 'Unknown');
            Assert.AreEqual(1, Writes, 'Malformed success does not retry automatically.');
            Cleanup();
        end;
    end;

    /// <summary>Creates one synthetic pending intent for UI and no-HTTP MCP preparation checks; use isolation Disabled for a persistent fixture.</summary>
    [Test]
    procedure UI_SeedFixture()
    var
        Response: JsonObject;
    begin
        UI_CleanupFixture();
        UiFixture := true;
        Lcid := 1033;
        Initialize(false);
        Response := Dispatch(Request, false);
        AssertState(Response, 'Prepared');
        Assert.AreEqual(0, Calls, 'UI fixture makes zero provider calls.');
        UiFixture := false;
    end;

    /// <summary>AC02: public help dispatch accepts the contract and returns English chapters and a localized catalogue without provider calls.</summary>
    [Test]
    procedure Scenario_AC02_PublicHelp_ContractEnglishCatalogueLocalized()
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContent: BigText;
        Response: JsonObject;
        Details: JsonObject;
        Chapter: JsonObject;
        Entries: JsonArray;
        Entry: JsonToken;
        ContentType: Text[100];
        ResponseText: Text;
        OriginalLanguage: Integer;
        MessageId: Guid;
        EmptyTask: Guid;
        ResponseTime: Duration;
    begin
        // Story #20 AC02 | Time: none | Risk: runtime contract validation must run through public help dispatch.
        OriginalLanguage := GlobalLanguage();
        foreach Lcid in Languages() do begin
            // [GIVEN] A caller with the send capability and a full-help request.
            Initialize(false);
            GlobalLanguage(Lcid);
            Clear(RequestContent);
            Clear(ResponseContent);
            RequestContent.AddText('{"detail":"full"}');

            // [WHEN] Foundation validates and renders this type's complete contract.
            Dispatcher.EnqueueAndProcess(Enum::"Message Type ori"::"Help.Implementation.Get", Enum::"Message Version ori"::"1.0",
                'Maventa.Invoice.Send', 'X-M3A-TEST', 'text/json', RequestContent, EmptyTask, Lcid, MessageId, ResponseContent, ContentType, ResponseTime);
            ResponseContent.GetSubText(ResponseText, 1);
            Response.ReadFrom(ResponseText);

            // [THEN] The help succeeds, uses valid protocol metadata, and keeps contract chapters in English for both locales.
            Assert.AreEqual('Success', Response.GetText('status'), 'Public help accepts the send contract.');
            Entries := Response.GetArray('result');
            Entries.Get(0, Entry);
            Details := Entry.AsObject();
            Entries := Details.GetArray('errors');
            Entries.Get(0, Entry);
            Assert.AreEqual('BusinessCentralError', Entry.AsObject().GetText('code'), 'Validation failures use the Foundation error code.');
            Chapter := Details.GetObject('effect');
            Assert.AreEqual('write', Chapter.GetText('effect'), 'The send contract declares a write.');
            Entries := Details.GetArray('parameters');
            Entries.Get(0, Entry);
            Chapter := Entry.AsObject();
            Assert.AreEqual('Send an already exported PEPPOL BIS 3.0 posted sales invoice or credit memo with a payload-bound person approval. No serializer or accounting posting.', Details.GetText('overview'), 'Overview stays English in both locales.');
            Assert.AreEqual('Refused approved calls return reason and httpStatus. The reason is sanitized external text and never changes the next step. Preparation makes no HTTP call. Staging is owned by the caller and current company, XML kind and document number must match the posted record. Preserve the original request including stagingId for replay. 400/401/403/404/422 write refusals are terminal; 429/500/503/timeouts stay Unknown until reconciliation. Reads retry only 429/500/503/timeouts, bounded to three. No raw provider body or credentials are returned. Licence-path checks are not part of per-PR verification.', Details.GetText('notes'), 'Notes stay English in both locales.');
            Assert.AreEqual('Customer connection, 1-20 characters.', Chapter.GetText('description'), 'Parameter help stays English in both locales.');

            Clear(RequestContent);
            Clear(ResponseContent);
            RequestContent.AddText('{}');
            Dispatcher.EnqueueAndProcess(Enum::"Message Type ori"::"Help.MessageTypes.Get", Enum::"Message Version ori"::"1.0",
                'Maventa.Invoice.Send', 'X-M3A-TEST', 'text/json', RequestContent, EmptyTask, Lcid, MessageId, ResponseContent, ContentType, ResponseTime);
            ResponseContent.GetSubText(ResponseText, 1);
            Response.ReadFrom(ResponseText);
            Assert.AreEqual('Success', Response.GetText('status'), 'Public catalogue succeeds.');
            Entries := Response.GetArray('result');
            Assert.AreEqual(1, Entries.Count(), 'The catalogue contains only the requested send type.');
            Entries.Get(0, Entry);
            if Lcid = 1033 then
                Assert.AreEqual('Send an exported posted invoice or credit memo after person approval; reconcile uncertain sends by the saved UUID.', Entry.AsObject().GetText('description'), 'English catalogue description.')
            else
                Assert.AreEqual('Senda útfluttan bókaðan reikning eða kreditreikning eftir samþykki einstaklings; samræma óvissar sendingar með vistuðu auðkenni.', Entry.AsObject().GetText('description'), 'Icelandic catalogue description.');
            Assert.AreEqual(0, Calls, 'Help makes no provider call.');
            Cleanup();
        end;
        GlobalLanguage(OriginalLanguage);
    end;

    /// <summary>Removes only the synthetic UI fixture and its local setup, approval and source record.</summary>
    [Test]
    procedure UI_CleanupFixture()
    var
        Invoice: Record "Sales Invoice Header";
    begin
        ConnectionCode := 'X-M3A-UI';
        Invoice."No." := ConnectionCode;
        SourceId := Invoice.RecordId();
        Clear(StagingId);
        UnexpectedCall := false;
        Cleanup();
    end;

    /// <summary>Creates only local synthetic source records and disabled Test connections for separately authorized stage verification.</summary>
    [Test]
    procedure LIVE_SeedSources()
    var
        Setup: Record "Maventa Setup ori";
        Invoice: Record "Sales Invoice Header";
        Credit: Record "Sales Cr.Memo Header";
    begin
        LIVE_CleanupSources();
        PermissionsMock.Stop();
        Setup.Code := 'X-M3A-LIVE';
        Setup.Insert(true);
        Setup.Init();
        Setup.Code := 'X-M3A-RECV';
        Setup.Insert(true);
        Invoice."No." := 'XM3A-INVOICE';
        Invoice."Currency Code" := 'EUR';
        Invoice."Posting Date" := Today();
        Invoice.Insert();
        Credit."No." := 'XM3A-CREDIT';
        Credit."Currency Code" := 'EUR';
        Credit."Posting Date" := Today();
        Credit.Insert();
        Commit();
        PermissionsMock.Start();
    end;

    /// <summary>Removes only local run-created stage source/setup/intent records; never makes a provider call.</summary>
    [Test]
    procedure LIVE_CleanupSources()
    var
        Setup: Record "Maventa Setup ori";
        Invoice: Record "Sales Invoice Header";
        Credit: Record "Sales Cr.Memo Header";
        Exchange: Record "Maventa Exchange Entry ori";
        Approval: Record "Maventa Approval ori";
    begin
        PermissionsMock.Stop();
        Exchange.SetRange("Connection Code", 'X-M3A-LIVE');
        Exchange.DeleteAll();
        Approval.SetRange("Connection Code", 'X-M3A-LIVE');
        Approval.DeleteAll();
        if Setup.Get('X-M3A-LIVE') then
            Setup.Delete(true);
        if Setup.Get('X-M3A-RECV') then
            Setup.Delete(true);
        if Invoice.Get('XM3A-INVOICE') then
            Invoice.Delete();
        if Credit.Get('XM3A-CREDIT') then
            Credit.Delete();
        Commit();
        PermissionsMock.Start();
    end;

    local procedure Languages() Values: List of [Integer]
    begin
        Values.Add(1033);
        Values.Add(1039);
    end;

    /// <summary>Issue 37 AC1/2: public send retains sanitized reasons, including Unknown 409, in both languages.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Refusal_StatusReasonReplay()
    var
        Approval: Record "Maventa Approval ori";
        Exchange: Record "Maventa Exchange Entry ori";
        Response: JsonObject;
        Result: JsonObject;
        Status: Integer;
    begin
        foreach Lcid in Languages() do
            foreach Status in RefusalStatuses() do begin
                Initialize(false);
                PrepareAndApprove();
                PostStatus := Status;
                RefusalBody := '{"code":"invalid_request","message":"invoice invalid X-RECIPIENT X-OPERATOR invoice.xml ' + ConnectionCode + ' bift-m3a-user-key 00000000-0000-0000-0000-000000000111","details":["file invoice.xml is wrong for X-RECIPIENT","recipient_operator is missing for ' + ConnectionCode + ' 410101-2345 bift-m3a-user-key"]}';
                Response := Dispatch(Request, false);
                Result := Response.GetObject('result');
                Assert.AreEqual(Status, Result.GetInteger('httpStatus'), 'Status retained.');
                Assert.IsTrue(Result.GetText('reason').Contains('invoice invalid'), 'Readable reason.');
                Assert.IsFalse(Result.GetText('reason').Contains('X-RECIPIENT') or Result.GetText('reason').Contains('invoice.xml') or Result.GetText('reason').Contains(ConnectionCode) or Result.GetText('reason').Contains('bift-m3a-user-key'), 'No submitted values or keys.');
                Assert.IsTrue(Result.GetText('reason').Contains('; file *** is wrong for ***; recipient_operator is missing for *** ******'), 'Both details texts, cleaned: ' + Result.GetText('reason'));
                Assert.IsFalse(Result.GetText('reason').Contains('410101'), 'No registration number.');
                Exchange.SetRange("Connection Code", ConnectionCode);
                Exchange.FindFirst();
                Approval.Get(Exchange."Approval Id");
                Assert.AreEqual(Result.GetText('reason'), Approval."Refusal Reason", 'Persisted sanitized reason.');
                if Status = 409 then begin
                    AssertState(Response, 'Unknown');
                    Response := Dispatch(Request, false);
                    Approval.Get(Exchange."Approval Id");
                    Assert.AreEqual('', Approval."Refusal Reason", 'Later accepted read clears stale reason.');
                    Assert.AreEqual(200, Approval."Outcome HTTP Status", 'Later status changes with reason.');
                end else begin
                    Response := Dispatch(Request, false);
                    Assert.AreEqual(Approval."Refusal Reason", Response.GetObject('result').GetText('reason'), 'Terminal replay.');
                end;
                Cleanup();
            end;
    end;

    local procedure RefusalStatuses() Values: List of [Integer]
    begin
        Values.Add(400);
        Values.Add(401);
        Values.Add(403);
        Values.Add(409);
        Values.Add(422);
    end;

    local procedure Initialize(CreditMemo: Boolean)
    var
        Setup: Record "Maventa Setup ori";
        Invoice: Record "Sales Invoice Header";
        Credit: Record "Sales Cr.Memo Header";
        Staging: Codeunit "Blob Staging ori";
        Blob: Codeunit "Temp Blob";
        InStr: InStream;
        OutStr: OutStream;
        Kind: Text;
        Routes: JsonArray;
    begin
        if not Bound then
            Bound := BindSubscription(this);
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Permission mocking must be active.');
        PermissionsMock.Stop(); // Synthetic fixtures only; all public operations use the real send role.
        if UiFixture then
            ConnectionCode := 'X-M3A-UI'
        else
            ConnectionCode := CopyStr('X' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 20);
        Setup.Code := ConnectionCode;
        Setup.Insert(true);
        Setup.Validate("Company Reference", CreateGuid());
        Setup.Modify(true);
        Tokens.StoreKey(false, ConnectionCode, false, SecretText.SecretStrSubstNo('bift-m3a-user-key'));
        Tokens.StoreKey(false, ConnectionCode, true, SecretText.SecretStrSubstNo('bift-m3a-vendor-key'));
        Setup.Get(ConnectionCode);
        Setup.Validate(Enabled, true);
        Setup.Modify(true);
        if CreditMemo then begin
            Credit."No." := ConnectionCode;
            Credit."Currency Code" := 'EUR';
            Credit.Insert();
            SourceId := Credit.RecordId();
            Kind := 'CreditNote';
        end else begin
            Invoice."No." := ConnectionCode;
            Invoice."Currency Code" := 'EUR';
            Invoice.Insert();
            SourceId := Invoice.RecordId();
            Kind := 'Invoice';
        end;
        XmlText := '<?xml version="1.0" encoding="UTF-8"?><' + Kind + ' xmlns="urn:oasis:names:specification:ubl:schema:xsd:' + Kind + '-2" xmlns:cbc="urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2">' +
            '<cbc:CustomizationID>urn:cen.eu:en16931:2017#compliant#urn:fdc:peppol.eu:2017:poacc:billing:3.0</cbc:CustomizationID>' +
            '<cbc:ID>' + ConnectionCode + '</cbc:ID><cbc:DocumentCurrencyCode>EUR</cbc:DocumentCurrencyCode><cbc:Note>Ár prófun</cbc:Note></' + Kind + '>';
        Blob.CreateOutStream(OutStr, TextEncoding::UTF8);
        OutStr.WriteText(XmlText);
        Blob.CreateInStream(InStr);
        StagingId := Staging.Create(InStr, 'invoice.xml', 'application/xml', 'X-M3A-TEST');
        Clear(Request);
        Request.Add('connectionCode', ConnectionCode);
        Request.Add('sourceRecordId', Format(SourceId, 0, 9));
        Request.Add('stagingId', Format(StagingId, 0, 4));
        Request.Add('fileName', 'invoice.xml');
        Request.Add('format', 'PEPPOLBIS30');
        Request.Add('recipientAddress', 'X-RECIPIENT');
        Request.Add('recipientOperator', 'X-OPERATOR');
        Routes.Add('email');
        Routes.Add('print');
        Request.Add('disabledRoutes', Routes);
        Commit();
        PermissionsMock.Start();
        SetRole('MAV Send ori');
        Calls := 0;
        Writes := 0;
        Reads := 0;
        ClockOffset := 0;
        Clear(RefusalBody);
        PostStatus := 201;
        ReadStatus := 200;
        ActionsStatus := 200;
        ConfirmAnswer := true;
        UnexpectedCall := false;
        MalformedAnswer := false;
        Clear(Paths);
        Clear(LastBody);
        Clear(OriginalBody);
    end;

    local procedure SetRole(Role: Code[20])
    begin
        LowerPermissions.SetExactPermissionSet(Role);
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('Maventa Test ori');
    end;

    local procedure Cleanup()
    var
        Exchange: Record "Maventa Exchange Entry ori";
        Approval: Record "Maventa Approval ori";
        Setup: Record "Maventa Setup ori";
        Staging: Codeunit "Blob Staging ori";
        Blob: Codeunit "Temp Blob";
        Source: RecordRef;
    begin
        Assert.IsFalse(UnexpectedCall, 'Every HTTP method, path and scope must match the planned contract.');
        PermissionsMock.Stop();
        Exchange.SetRange("Connection Code", ConnectionCode);
        Exchange.DeleteAll();
        Approval.SetRange("Connection Code", ConnectionCode);
        Approval.DeleteAll();
        if Setup.Get(ConnectionCode) then
            Setup.Delete(true);
        Source.Open(SourceId.TableNo());
        if Source.Get(SourceId) then
            Source.Delete();
        Source.Close();
        Staging.Take(StagingId, Blob);
        Commit();
        PermissionsMock.Start();
    end;

    local procedure PrepareAndApprove()
    var
        Approval: Record "Maventa Approval ori";
        Approvals: TestPage "Maventa Approvals ori";
        Response: JsonObject;
        ApprovalId: Guid;
    begin
        Response := Dispatch(Request, false);
        AssertState(Response, 'Prepared');
        Assert.AreEqual(0, Calls, 'Preparation makes zero HTTP calls.');
        Evaluate(ApprovalId, Response.GetObject('result').GetText('approvalId'));
        Evaluate(InvoiceId, Response.GetObject('result').GetText('invoiceId'));
        Approval.Get(ApprovalId);
        Approvals.OpenView();
        Approvals.GoToRecord(Approval);
        Approvals.Approve.Invoke();
        Approvals.Close();
        Commit();
        Request.Add('approvalId', Format(ApprovalId, 0, 4));
    end;

    local procedure Dispatch(Input: JsonObject; OmitCommit: Boolean) Response: JsonObject
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContent: BigText;
        InputText: Text;
        ResponseText: Text;
        ContentType: Text[100];
        MessageId: Guid;
        EmptyTask: Guid;
        ResponseTime: Duration;
    begin
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Public entry point must run with restricted permissions.');
        Input.WriteTo(InputText);
        RequestContent.AddText(InputText);
        if OmitCommit then
            Dispatcher.Execute(Enum::"Message Type ori"::"Maventa.Invoice.Send", Enum::"Message Version ori"::"1.0", '', 'X-M3A-TEST', 'text/json', RequestContent, ResponseContent, ContentType, true)
        else
            Dispatcher.EnqueueAndProcess(Enum::"Message Type ori"::"Maventa.Invoice.Send", Enum::"Message Version ori"::"1.0", '', 'X-M3A-TEST', 'text/json', RequestContent, EmptyTask, Lcid, MessageId, ResponseContent, ContentType, ResponseTime);
        ResponseContent.GetSubText(ResponseText, 1);
        Assert.IsFalse(ResponseText.Contains('bift-m3a-token') or ResponseText.Contains('bift-m3a-user-key') or ResponseText.Contains('bift-m3a-vendor-key'), 'Provider secret never enters response.');
        Assert.IsTrue(Response.ReadFrom(ResponseText), 'Structured response.');
    end;

    local procedure AssertRefused(Input: JsonObject)
    var
        Response: JsonObject;
        Before: Integer;
    begin
        Before := Calls;
        Response := Dispatch(Input, false);
        Assert.AreEqual('Error', Response.GetText('status'), 'Structured refusal.');
        Assert.AreEqual(Before, Calls, 'Local refusal before any HTTP.');
    end;

    local procedure AssertState(Response: JsonObject; Expected: Text)
    var
        TextValue: Text;
    begin
        Response.WriteTo(TextValue);
        Assert.AreEqual('Success', Response.GetText('status'), TextValue);
        Assert.AreEqual(Expected, Response.GetObject('result').GetText('state'), TextValue);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa HTTP ori", OnBeforeSendRequest, '', false, false)]
    local procedure MockSend(Method: Text; Url: Text; PublicBodyPart: Text; HasToken: Boolean; var Sent: Boolean; var StatusCode: Integer; var Body: Text; var RetryAfter: Text; var Handled: Boolean)
    begin
        Calls += 1;
        Paths.Add(Method + ' ' + Url);
        Handled := true;
        Sent := true;
        StatusCode := 200;
        Body := '{"id":"' + Format(InvoiceId, 0, 4) + '","status":"PENDING","message":"bift-m3a-user-key"}';
        if Url.EndsWith('/oauth2/token') then begin
            UnexpectedCall := UnexpectedCall or (Method <> 'POST') or not PublicBodyPart.Contains('scope=invoice:send');
            Body := '{"access_token":"bift-m3a-token","token_type":"bearer","expires_in":3600}';
            exit;
        end;
        if (Method = 'POST') and Url.EndsWith('/v1/invoices') then begin
            Writes += 1;
            StatusCode := PostStatus;
            Sent := PostStatus <> 0;
            if RefusalBody <> '' then
                Body := RefusalBody;
            if MalformedAnswer then
                Body := '{"id":"invalid","message":"bift-m3a-token"}';
            exit;
        end;
        if (Method = 'GET') and Url.Contains('/v1/invoices/' + LowerCase(Format(InvoiceId, 0, 4))) then begin
            Reads += 1;
            StatusCode := ReadStatus;
            if Url.EndsWith('/actions') then begin
                StatusCode := ActionsStatus;
                Body := '[]';
            end;
            exit;
        end;
        UnexpectedCall := true;
        StatusCode := 403;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa HTTP ori", OnBeforeInvoiceSend, '', false, false)]
    local procedure CaptureMultipart(var Multipart: Codeunit "Temp Blob"; Boundary: Text)
    var
        Content: BigText;
        InStr: InStream;
    begin
        Multipart.CreateInStream(InStr, TextEncoding::UTF8);
        Content.Read(InStr);
        Content.GetSubText(LastBody, 1);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa Approval Mgt ori", OnReadApprovalClock, '', false, false)]
    local procedure ApprovalClock(var Now: DateTime)
    begin
        Now += ClockOffset;
    end;

    /// <summary>The person confirmation answer is controlled by each test.</summary>
    [ConfirmHandler]
    procedure ConfirmPerson(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := ConfirmAnswer;
    end;
}
