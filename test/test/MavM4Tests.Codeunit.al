namespace Origo.Bifrost.Maventa.Test;

using Microsoft.eServices.EDocument;
using Origo.Bifrost;
using Origo.Bifrost.Maventa;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>Issue #21 M4: windowed receive, durable claim, atomic Incoming Document import and optional HANDLED acknowledgment.</summary>
codeunit 99609 "Mav M4 Tests ori"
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
        ConnectionCode: Code[20];
        InvoiceId: Guid;
        Lcid: Integer;
        Calls: Integer;
        Patches: Integer;
        PatchStatus: Integer;
        ListRows: Integer;
        ListPages: Integer;
        NoFiles: Boolean;
        NoReceivedAt: Boolean;
        FileGets: Integer;
        SecondCode: Code[20];
        HandledAction: Boolean;
        Unexpected: Boolean;
        Bound: Boolean;
        ConfirmAnswer: Boolean;
        Request: JsonObject;

    /// <summary>AC1: the owner defaults Disabled; Disabled and OtherIntegration refuse with zero HTTP.</summary>
    [Test]
    procedure Scenario_AC01_OwnerRefusals()
    var
        Owner: Enum "Maventa Receive Owner ori";
    begin
        foreach Lcid in Languages() do
            foreach Owner in Enum::"Maventa Receive Owner ori".Ordinals() do
                if Owner <> Owner::Maventa then begin
                    Initialize(Owner, false);
                    Refused(Request);
                    Assert.AreEqual(0, Calls, 'Owner refusal makes zero HTTP.');
                    Assert.AreEqual(0, Documents(), 'No local effect.');
                    Cleanup();
                end;
    end;

    /// <summary>AC4: first window needs an explicit from; later windows start 60 seconds before the completed point and the cursor moves only after all pages.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC04_WindowOverlapAndCursor()
    var
        Cursor: Record "Maventa Poll Cursor ori";
        Response: JsonObject;
        Expected: DateTime;
    begin
        foreach Lcid in Languages() do begin
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa, false);
            Request.Remove('from');
            Request.Remove('to');
            Refused(Request);
            Assert.AreEqual(0, Calls, 'Missing from refuses before HTTP.');
            Window();
            Response := RunApproved();
            Assert.AreEqual(1, Response.GetArray('imported').Count(), 'One imported.');
            Cursor.Get(ConnectionCode, 'WINDOW');
            Evaluate(Expected, '2026-12-02T00:00:00Z', 9);
            Assert.AreEqual(Expected, Cursor."Completed Through", 'Cursor at window end.');
            Calls := 0;
            Clear(Request);
            Request.Add('connectionCode', ConnectionCode);
            Response := Dispatch(Request);
            Success(Response);
            Assert.AreEqual('Pending', Response.GetText('state'), 'Prepared only.');
            Evaluate(Expected, '2026-12-01T23:59:00Z', 9);
            Assert.AreEqual(Format(Expected, 0, 9), Response.GetText('from'), 'Sixty second overlap.');
            Assert.AreEqual(0, Calls, 'Preparation reads nothing.');
            Cleanup();
        end;
    end;

    /// <summary>AC2: the same provider document through two overlapping windows and an id run gives exactly one Incoming Document and one attachment.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC02_ExactlyOneDocument()
    var
        Attachment: Record "Incoming Document Attachment";
        IncomingDocument: Record "Incoming Document";
        Response: JsonObject;
        Ids: JsonArray;
    begin
        foreach Lcid in Languages() do begin
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa, false);
            Window();
            Response := RunApproved();
            Assert.AreEqual(1, Response.GetArray('imported').Count(), 'First import.');
            Assert.AreEqual(0, Patches, 'Acknowledgment disabled: no PATCH.');
            Assert.AreEqual(1, Documents(), 'One document.');
            IncomingDocument.SetRange("Maventa Document Id ori", InvoiceId);
            IncomingDocument.FindFirst();
            Attachment.SetRange("Incoming Document Entry No.", IncomingDocument."Entry No.");
            Assert.AreEqual(1, Attachment.Count(), 'One attachment.');
            Window();
            Response := RunApproved();
            Assert.AreEqual(0, Response.GetArray('imported').Count(), 'Overlap imports nothing new.');
            Assert.AreEqual(1, Response.GetArray('duplicates').Count(), 'Overlap is a duplicate.');
            Clear(Request);
            Request.Add('connectionCode', ConnectionCode);
            Clear(Ids);
            Ids.Add(LowerCase(Format(InvoiceId, 0, 4)));
            Request.Add('invoiceIds', Ids);
            Response := RunApproved();
            Assert.AreEqual(1, Response.GetArray('duplicates').Count(), 'Id run is a duplicate.');
            Assert.AreEqual(1, Documents(), 'Still one document.');
            Assert.AreEqual(1, Attachment.Count(), 'Still one attachment.');
            Assert.AreEqual(0, Patches, 'No acknowledgment ever sent.');
            Cleanup();
        end;
    end;

    /// <summary>AC1/AC4: pages are walked without a whole-workload cap; a page-boundary duplicate creates no second record.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC04_PagingAndBoundaryDuplicate()
    var
        Response: JsonObject;
    begin
        Initialize(Enum::"Maventa Receive Owner ori"::Maventa, false);
        ListRows := 100;
        Window();
        Response := RunApproved();
        Assert.AreEqual(2, ListPages, 'Two pages requested.');
        Assert.AreEqual(1, Response.GetArray('imported').Count(), 'One document.');
        Assert.AreEqual(100, Response.GetArray('duplicates').Count(), 'Boundary duplicates recognized.');
        Assert.AreEqual(1, Documents(), 'One record.');
        Cleanup();
    end;

    /// <summary>AC3/AC5: one HANDLED after the committed import; an acknowledged replay sends no second PATCH.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC03_AckOnceAndReplay()
    var
        Exchange: Record "Maventa Exchange Entry ori";
        Response: JsonObject;
        Ids: JsonArray;
    begin
        foreach Lcid in Languages() do begin
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa, true);
            Window();
            Response := RunApproved();
            Assert.AreEqual(1, Patches, 'Exactly one acknowledgment.');
            Assert.AreEqual(0, Response.GetInteger('pendingAcknowledgments'), 'Nothing pending.');
            Exchange.SetRange("Connection Code", ConnectionCode);
            Exchange.FindFirst();
            Assert.AreEqual(Exchange.State::Handled, Exchange.State, 'Handled.');
            Assert.IsTrue(Exchange.Acknowledged, 'Acknowledged.');
            Clear(Request);
            Request.Add('connectionCode', ConnectionCode);
            Clear(Ids);
            Ids.Add(LowerCase(Format(InvoiceId, 0, 4)));
            Request.Add('invoiceIds', Ids);
            Response := RunApproved();
            Assert.AreEqual(1, Patches, 'Zero repeat PATCH on an acknowledged replay.');
            Assert.AreEqual(1, Response.GetArray('duplicates').Count(), 'Replay is a duplicate.');
            Cleanup();
        end;
    end;

    /// <summary>AC3: a failed or unclear acknowledgment keeps the local document, is reconciled before retry and never repeats the import.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC03_AckFailureReconcileAndRetry()
    var
        Exchange: Record "Maventa Exchange Entry ori";
        Response: JsonObject;
        Ids: JsonArray;
    begin
        Initialize(Enum::"Maventa Receive Owner ori"::Maventa, true);
        PatchStatus := 503;
        Window();
        Response := RunApproved();
        Assert.AreEqual(1, Response.GetArray('imported').Count(), 'Local import committed.');
        Assert.AreEqual(1, Response.GetInteger('pendingAcknowledgments'), 'Acknowledgment pending.');
        Assert.AreEqual(1, Patches, 'One attempt.');
        Exchange.SetRange("Connection Code", ConnectionCode);
        Exchange.FindFirst();
        Assert.AreEqual(Exchange.State::AckPending, Exchange.State, 'AckPending.');
        Assert.AreEqual(1, Documents(), 'Document stays.');
        PatchStatus := 204;
        HandledAction := true;
        Clear(Request);
        Request.Add('connectionCode', ConnectionCode);
        Ids.Add(LowerCase(Format(InvoiceId, 0, 4)));
        Request.Add('invoiceIds', Ids);
        Response := RunApproved();
        Assert.AreEqual(1, Patches, 'Reconciled as handled: no new PATCH.');
        Exchange.Get(Exchange."Entry Id");
        Assert.AreEqual(Exchange.State::Handled, Exchange.State, 'Handled after reconcile.');
        Assert.AreEqual(1, Documents(), 'Import never repeated.');
        Cleanup();
        Initialize(Enum::"Maventa Receive Owner ori"::Maventa, true);
        PatchStatus := 503;
        Window();
        RunApproved();
        PatchStatus := 204;
        Clear(Request);
        Clear(Ids);
        Request.Add('connectionCode', ConnectionCode);
        Ids.Add(LowerCase(Format(InvoiceId, 0, 4)));
        Request.Add('invoiceIds', Ids);
        Response := RunApproved();
        Assert.AreEqual(2, Patches, 'Not handled at provider: one retry.');
        Assert.AreEqual(0, Response.GetInteger('pendingAcknowledgments'), 'Retry succeeded.');
        Assert.AreEqual(1, Documents(), 'Import never repeated.');
        Cleanup();
    end;

    /// <summary>AC3: an acknowledgment attempt that may still be in flight (another connection) is neither reconciled nor repeated; an abandoned one is reconciled.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC03_InFlightAttemptNotRepeated()
    var
        Exchange: Record "Maventa Exchange Entry ori";
        Response: JsonObject;
        Ids: JsonArray;
    begin
        Initialize(Enum::"Maventa Receive Owner ori"::Maventa, true);
        PatchStatus := 503;
        Window();
        RunApproved();
        Assert.AreEqual(1, Patches, 'One attempt.');
        Exchange.SetRange("Connection Code", ConnectionCode);
        Exchange.FindFirst();
        Exchange."Attempted At" := CurrentDateTime();
        Exchange.Modify();
        Commit();
        PatchStatus := 204;
        Clear(Request);
        Request.Add('connectionCode', ConnectionCode);
        Ids.Add(LowerCase(Format(InvoiceId, 0, 4)));
        Request.Add('invoiceIds', Ids);
        Response := RunApproved();
        Assert.AreEqual(1, Patches, 'An attempt in flight is never sent beside.');
        Assert.AreEqual(1, Response.GetInteger('pendingAcknowledgments'), 'Still pending.');
        Exchange.Get(Exchange."Entry Id");
        Assert.AreEqual(Exchange.State::AckPending, Exchange.State, 'Untouched while in flight.');
        Exchange."Attempted At" := CurrentDateTime() - 3600000;
        Exchange.Modify();
        Commit();
        Clear(Request);
        Clear(Ids);
        Request.Add('connectionCode', ConnectionCode);
        Ids.Add(LowerCase(Format(InvoiceId, 0, 4)));
        Request.Add('invoiceIds', Ids);
        Response := RunApproved();
        Assert.AreEqual(2, Patches, 'An abandoned attempt is reconciled and sent once.');
        Assert.AreEqual(0, Response.GetInteger('pendingAcknowledgments'), 'Handled.');
        Assert.AreEqual(1, Documents(), 'Import never repeated.');
        Cleanup();
    end;

    /// <summary>The poll cursor controls the receive window: generic record writes are restricted even with force.</summary>
    [Test]
    procedure Scenario_PollCursor_GenericWriteRestricted()
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        Assert.IsTrue(TempArgument.IsTableWriteRestrictedForDataRecords(Database::"Maventa Poll Cursor ori", true), 'Force never bypasses the cursor write restriction.');
    end;

    /// <summary>AC3: a local failure (no files) makes no HANDLED call, no record and does not move the cursor.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC03_LocalFailureNoAck()
    var
        Cursor: Record "Maventa Poll Cursor ori";
    begin
        Initialize(Enum::"Maventa Receive Owner ori"::Maventa, true);
        NoFiles := true;
        Window();
        PrepareAndApprove();
        Refused(Request);
        Assert.AreEqual(0, Patches, 'No acknowledgment after a local failure.');
        Assert.AreEqual(0, Documents(), 'No record.');
        if Cursor.Get(ConnectionCode, 'WINDOW') then
            Assert.AreEqual(0DT, Cursor."Completed Through", 'Cursor stays.');
        Cleanup();
    end;

    /// <summary>Finding 1 (ruling 7911588467): two connection codes for one Environment + Company Reference give one Incoming Document; the second import is a duplicate.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC02_TwoConnectionsOneCompanyOneDocument()
    var
        Response: JsonObject;
        Ids: JsonArray;
    begin
        foreach Lcid in Languages() do begin
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa, false);
            AddSecondConnection();
            Window();
            Response := RunApproved();
            Assert.AreEqual(1, Response.GetArray('imported').Count(), 'First connection imports.');
            Assert.AreEqual(1, Documents(), 'One document.');
            Clear(Request);
            Request.Add('connectionCode', SecondCode);
            Ids.Add(LowerCase(Format(InvoiceId, 0, 4)));
            Request.Add('invoiceIds', Ids);
            Response := RunApproved();
            Assert.AreEqual(0, Response.GetArray('imported').Count(), 'Second connection imports nothing.');
            Assert.AreEqual(1, Response.GetArray('duplicates').Count(), 'Second connection sees a duplicate.');
            Assert.AreEqual(1, Documents(), 'Exactly one Incoming Document for the provider document.');
            Assert.AreEqual(1, Claims(), 'Exactly one claim for the provider document.');
            Clear(Ids);
            Cleanup();
        end;
    end;

    /// <summary>Finding 2 (ruling 7911588467): an explicit id whose provider answer has no received time (a sent invoice without a local SENT row) is refused before staging.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC02_SentInvoiceWithoutReceivedAtRefused()
    var
        Ids: JsonArray;
    begin
        foreach Lcid in Languages() do begin
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa, true);
            NoReceivedAt := true;
            Clear(Request);
            Request.Add('connectionCode', ConnectionCode);
            Clear(Ids);
            Ids.Add(LowerCase(Format(InvoiceId, 0, 4)));
            Request.Add('invoiceIds', Ids);
            PrepareAndApprove();
            Refused(Request);
            Assert.IsTrue(Calls >= 2, 'The provider invoice detail was read before the refusal.');
            Assert.AreEqual(0, FileGets, 'No file is fetched or staged.');
            Assert.AreEqual(0, Documents(), 'No Incoming Document.');
            Assert.AreEqual(0, Claims(), 'No claim.');
            Assert.AreEqual(0, Patches, 'No acknowledgment PATCH.');
            Cleanup();
        end;
    end;

    /// <summary>Finding 3 (ruling 7911588467): more than 100 ids are accepted and bound to the approval; a different list is refused without HTTP.</summary>
    [Test]
    procedure Scenario_AC04_MoreThan100IdsAcceptedAndBound()
    var
        Response: JsonObject;
        Ids: JsonArray;
        Shorter: JsonArray;
        Index: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa, false);
            for Index := 1 to 150 do begin
                Ids.Add(LowerCase(Format(CreateGuid(), 0, 4)));
                if Index < 150 then
                    Shorter.Add(LowerCase(Format(CreateGuid(), 0, 4)));
            end;
            Clear(Request);
            Request.Add('connectionCode', ConnectionCode);
            Request.Add('invoiceIds', Ids);
            Response := Dispatch(Request);
            Success(Response);
            Assert.AreEqual('Pending', Response.GetText('state'), '150 ids are accepted for approval.');
            Assert.AreEqual(150, StoredIdCount(Response.GetText('approvalId')), 'The approval binds all 150 ids.');
            Request.Replace('invoiceIds', Shorter);
            Request.Add('approvalId', Response.GetText('approvalId'));
            Refused(Request);
            Assert.AreEqual(0, Calls, 'Accepting and binding make zero HTTP.');
            Assert.AreEqual(0, Documents(), 'No local effect.');
            Clear(Ids);
            Clear(Shorter);
            Cleanup();
        end;
    end;

    /// <summary>Invalid input is refused before any HTTP with no local effect.</summary>
    [Test]
    procedure Scenario_AllHandlers_InvalidInput()
    begin
        foreach Lcid in Languages() do begin
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa, false);
            RefusedWith('{"unknown":1}');
            RefusedWith('{"from":"2026-12-01","to":"2026-12-02T00:00:00Z"}');
            RefusedWith('{"from":"2026-12-02T00:00:00Z","to":"2026-12-01T00:00:00Z"}');
            RefusedWith('{"from":"2026-12-01T00:00:00Z","to":"2999-01-01T00:00:00Z"}');
            RefusedWith('{"approvalId":"not-a-guid"}');
            RefusedWith('{"approvalId":"00000000-0000-0000-0000-000000000000"}');
            RefusedWith('{"invoiceIds":[]}');
            RefusedWith('{"invoiceIds":["x"]}');
            RefusedWith('{"invoiceIds":["00000000-0000-0000-0000-000000000001","00000000-0000-0000-0000-000000000001"]}');
            RefusedWith('{"invoiceIds":["00000000-0000-0000-0000-000000000001"],"from":"2026-12-01T00:00:00Z"}');
            Assert.AreEqual(0, Calls, 'All refusals make zero HTTP.');
            Assert.AreEqual(0, Documents(), 'No local effect.');
            Cleanup();
        end;
    end;

    /// <summary>A receive approval covers exactly its window; another window, unapproved or unknown approval refuses without HTTP.</summary>
    [Test]
    procedure Scenario_Approval_BindingAndMissing()
    var
        Response: JsonObject;
        ApprovalId: Text;
    begin
        Initialize(Enum::"Maventa Receive Owner ori"::Maventa, false);
        Window();
        Response := Dispatch(Request);
        ApprovalId := Response.GetText('approvalId');
        Request.Add('approvalId', ApprovalId);
        Refused(Request); // pending, not approved
        Request.Replace('to', '2026-12-03T00:00:00Z');
        Refused(Request); // other window
        Request.Remove('approvalId');
        Request.Add('approvalId', Format(CreateGuid(), 0, 4));
        Refused(Request); // unknown approval
        Assert.AreEqual(0, Calls, 'No HTTP.');
        Assert.AreEqual(0, Documents(), 'No record.');
        Cleanup();
    end;

    /// <summary>Only the real receive capability grants the handler; the read role makes zero HTTP.</summary>
    [Test]
    procedure Scenario_AllHandlers_PermissionBoundary()
    begin
        Initialize(Enum::"Maventa Receive Owner ori"::Maventa, false);
        SetRole('BIFROST MAVRead ori');
        Window();
        Refused(Request);
        Assert.AreEqual(0, Calls, 'Denied call makes zero HTTP.');
        Cleanup();
    end;

    /// <summary>The public help of the receive type is English in both languages.</summary>
    [Test]
    procedure Scenario_Help_English_Both()
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContent: BigText;
        Serialized: Text;
        ContentType: Text[100];
        MessageId: Guid;
        EmptyTask: Guid;
        ResponseTime: Duration;
        Response: JsonObject;
        Entry: JsonToken;
        OriginalLanguage: Integer;
    begin
        OriginalLanguage := GlobalLanguage();
        foreach Lcid in Languages() do begin
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa, false);
            GlobalLanguage(Lcid);
            Clear(RequestContent);
            Clear(ResponseContent);
            RequestContent.AddText('{"detail":"full"}');
            Dispatcher.EnqueueAndProcess(Enum::"Message Type ori"::"Help.Implementation.Get", Enum::"Message Version ori"::"1.0",
                'Maventa.Invoice.Receive', 'X-M4-HELP', 'text/json', RequestContent, EmptyTask, Lcid, MessageId, ResponseContent, ContentType, ResponseTime);
            ResponseContent.GetSubText(Serialized, 1);
            Response.ReadFrom(Serialized);
            Success(Response);
            Response.GetArray('result').Get(0, Entry);
            Entry.AsObject().GetArray('parameters').Get(0, Entry);
            Assert.AreEqual('Enabled current-company customer connection whose receiving owner is Maventa, 1-20 characters.', Entry.AsObject().GetText('description'), 'English chapter.');
            Assert.AreEqual(0, Calls, 'Help has no provider calls.');
            Cleanup();
        end;
        GlobalLanguage(OriginalLanguage);
    end;

    local procedure Languages() Values: List of [Integer]
    begin
        Values.Add(1033);
        Values.Add(1039);
    end;

    local procedure Initialize(Owner: Enum "Maventa Receive Owner ori"; Acknowledge: Boolean)
    var
        Setup: Record "Maventa Setup ori";
    begin
        if not Bound then
            Bound := BindSubscription(this);
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Permission mocking must be active.');
        PermissionsMock.Stop();
        ConnectionCode := CopyStr('X' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 20);
        InvoiceId := CreateGuid();
        Setup.Code := ConnectionCode;
        Setup.Insert(true);
        Setup.Validate("Company Reference", CreateGuid());
        Setup.Modify(true);
        Tokens.StoreKey(false, ConnectionCode, false, SecretText.SecretStrSubstNo('bift-m4-user-key'));
        Tokens.StoreKey(false, ConnectionCode, true, SecretText.SecretStrSubstNo('bift-m4-vendor-key'));
        Setup.Get(ConnectionCode);
        Setup.Validate(Enabled, true);
        Setup."Receiving Owner" := Owner;
        Setup."Acknowledge Enabled" := Acknowledge;
        Setup.Modify(true);
        Commit();
        PermissionsMock.Start();
        SetRole('MAV Receive ori');
        Clear(Request);
        Request.Add('connectionCode', ConnectionCode);
        Window();
        Calls := 0;
        Patches := 0;
        PatchStatus := 204;
        ListRows := 1;
        ListPages := 0;
        NoFiles := false;
        NoReceivedAt := false;
        FileGets := 0;
        SecondCode := '';
        HandledAction := false;
        Unexpected := false;
        ConfirmAnswer := true;
    end;

    local procedure Window()
    begin
        Request.Remove('from');
        Request.Remove('to');
        Request.Add('from', '2026-12-01T00:00:00Z');
        Request.Add('to', '2026-12-02T00:00:00Z');
    end;

    local procedure SetRole(Role: Code[20])
    begin
        LowerPermissions.SetExactPermissionSet(Role);
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('Maventa Test ori');
    end;

    local procedure AddSecondConnection()
    var
        First: Record "Maventa Setup ori";
        Setup: Record "Maventa Setup ori";
    begin
        PermissionsMock.Stop();
        First.Get(ConnectionCode);
        SecondCode := CopyStr('Y' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 20);
        Setup.Code := SecondCode;
        Setup.Insert(true);
        Setup.Validate("Company Reference", First."Company Reference");
        Setup.Modify(true);
        Tokens.StoreKey(false, SecondCode, false, SecretText.SecretStrSubstNo('bift-m4-user-key'));
        Tokens.StoreKey(false, SecondCode, true, SecretText.SecretStrSubstNo('bift-m4-vendor-key'));
        Setup.Get(SecondCode);
        Setup.Validate(Enabled, true);
        Setup."Receiving Owner" := First."Receiving Owner";
        Setup."Acknowledge Enabled" := First."Acknowledge Enabled";
        Setup.Modify(true);
        Commit();
        PermissionsMock.Start();
    end;

    local procedure Claims(): Integer
    var
        Exchange: Record "Maventa Exchange Entry ori";
    begin
        Exchange.SetRange("Provider Document Id", InvoiceId);
        Exchange.SetRange(Direction, 'RECEIVED');
        exit(Exchange.Count());
    end;

    local procedure StoredIdCount(ApprovalText: Text): Integer
    var
        Approval: Record "Maventa Approval ori";
        Canonical: JsonObject;
        InStr: InStream;
        Id: Guid;
        CanonicalText: Text;
    begin
        Evaluate(Id, ApprovalText);
        Approval.Get(Id);
        Approval.CalcFields("Canonical Request");
        Approval."Canonical Request".CreateInStream(InStr, TextEncoding::UTF8);
        InStr.ReadText(CanonicalText);
        Canonical.ReadFrom(CanonicalText);
        exit(Canonical.GetArray('invoiceIds').Count());
    end;

    local procedure Documents(): Integer
    var
        IncomingDocument: Record "Incoming Document";
    begin
        IncomingDocument.SetRange("Maventa Document Id ori", InvoiceId);
        exit(IncomingDocument.Count());
    end;

    local procedure PrepareAndApprove()
    var
        Approval: Record "Maventa Approval ori";
        Approvals: TestPage "Maventa Approvals ori";
        Response: JsonObject;
        Id: Guid;
    begin
        Request.Remove('approvalId');
        Response := Dispatch(Request);
        Success(Response);
        Assert.AreEqual('Pending', Response.GetText('state'), 'Person approval required.');
        Evaluate(Id, Response.GetText('approvalId'));
        Approval.Get(Id);
        Approvals.OpenView();
        Approvals.GoToRecord(Approval);
        Approvals.Approve.Invoke();
        Approvals.Close();
        Commit();
        Request.Add('approvalId', Format(Id, 0, 4));
    end;

    local procedure RunApproved() Response: JsonObject
    begin
        PrepareAndApprove();
        Response := Dispatch(Request);
        Success(Response);
        Assert.AreEqual('Completed', Response.GetText('state'), 'Completed.');
        Request.Remove('approvalId');
    end;

    local procedure Cleanup()
    var
        Setup: Record "Maventa Setup ori";
        Approval: Record "Maventa Approval ori";
        Exchange: Record "Maventa Exchange Entry ori";
        Cursor: Record "Maventa Poll Cursor ori";
        IncomingDocument: Record "Incoming Document";
        Attachment: Record "Incoming Document Attachment";
    begin
        Assert.IsFalse(Unexpected, 'Exact provider method, path, scope and order are required.');
        PermissionsMock.Stop();
        Approval.SetRange("Connection Code", ConnectionCode);
        Approval.DeleteAll();
        Exchange.SetRange("Connection Code", ConnectionCode);
        Exchange.DeleteAll();
        Cursor.SetRange("Connection Code", ConnectionCode);
        Cursor.DeleteAll();
        IncomingDocument.SetRange("Maventa Document Id ori", InvoiceId);
        if IncomingDocument.FindSet() then
            repeat
                Attachment.SetRange("Incoming Document Entry No.", IncomingDocument."Entry No.");
                Attachment.DeleteAll();
            until IncomingDocument.Next() = 0;
        IncomingDocument.DeleteAll();
        if Setup.Get(ConnectionCode) then
            Setup.Delete(true);
        if SecondCode <> '' then begin
            Approval.SetRange("Connection Code", SecondCode);
            Approval.DeleteAll();
            Exchange.SetRange("Connection Code", SecondCode);
            Exchange.DeleteAll();
            Cursor.SetRange("Connection Code", SecondCode);
            Cursor.DeleteAll();
            if Setup.Get(SecondCode) then
                Setup.Delete(true);
            SecondCode := '';
        end;
        Commit();
        PermissionsMock.Start();
    end;

    local procedure Dispatch(Input: JsonObject) Response: JsonObject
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
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Restricted public entry point.');
        Input.WriteTo(InputText);
        RequestContent.AddText(InputText);
        Dispatcher.EnqueueAndProcess(Enum::"Message Type ori"::"Maventa.Invoice.Receive", Enum::"Message Version ori"::"1.0", '', 'X-M4-TEST', 'text/json', RequestContent, EmptyTask, Lcid, MessageId, ResponseContent, ContentType, ResponseTime);
        ResponseContent.GetSubText(ResponseText, 1);
        Assert.IsFalse(ResponseText.Contains('bift-m4-token') or ResponseText.Contains('bift-m4-user-key') or ResponseText.Contains('bift-m4-vendor-key'), 'No secret in the response.');
        Assert.IsTrue(Response.ReadFrom(ResponseText), 'Structured public response.');
    end;

    local procedure Success(Response: JsonObject)
    var
        Serialized: Text;
    begin
        Response.WriteTo(Serialized);
        Assert.AreEqual('Success', Response.GetText('status'), Serialized);
    end;

    local procedure Refused(Input: JsonObject)
    var
        Response: JsonObject;
    begin
        Response := Dispatch(Input);
        Assert.AreEqual('Error', Response.GetText('status'), 'Structured refusal.');
    end;

    local procedure RefusedWith(Extra: Text)
    var
        Input: JsonObject;
        Fields: JsonObject;
        FieldName: Text;
        Value: JsonToken;
    begin
        Fields.ReadFrom(Extra);
        Input.Add('connectionCode', ConnectionCode);
        foreach FieldName in Fields.Keys() do begin
            Fields.Get(FieldName, Value);
            Input.Add(FieldName, Value);
        end;
        Refused(Input);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa HTTP ori", OnBeforeSendRequest, '', false, false)]
    local procedure MockSend(Method: Text; Url: Text; PublicBodyPart: Text; HasToken: Boolean; var Sent: Boolean; var StatusCode: Integer; var Body: Text; var RetryAfter: Text; var Handled: Boolean)
    var
        Invoice: JsonObject;
        Rows: JsonArray;
        Index: Integer;
        Page: Integer;
        Tail: Text;
    begin
        Calls += 1;
        Handled := true;
        Sent := true;
        StatusCode := 200;
        RetryAfter := '0';
        if Url.EndsWith('/oauth2/token') then begin
            Unexpected := Unexpected or (Method <> 'POST') or not PublicBodyPart.Contains('scope=invoice:receive+invoice:send');
            Body := '{"access_token":"bift-m4-token","token_type":"bearer","expires_in":3600}';
            exit;
        end;
        Unexpected := Unexpected or not Url.StartsWith('https://ax-stage.maventa.com/v1/invoices') or not HasToken;
        if Method = 'PATCH' then begin
            Patches += 1;
            Unexpected := Unexpected or not Url.EndsWith('/v1/invoices/' + LowerCase(Format(InvoiceId, 0, 4)) + '/invoice_events');
            StatusCode := PatchStatus;
            Body := '';
            exit;
        end;
        Unexpected := Unexpected or (Method <> 'GET');
        if Url.Contains('/actions?') then begin
            Body := '[{"type":"RECEIVED","channel":"EINVOICE","key":"action_incoming_receive","happened_at":"2026-12-01T00:00:00Z"}]';
            if HandledAction then
                Body := '[{"type":"INFO","channel":"EINVOICE","key":"action_marked_as_handled","happened_at":"2026-12-02T00:00:00Z"},{"type":"RECEIVED","channel":"EINVOICE","key":"action_incoming_receive","happened_at":"2026-12-01T00:00:00Z"}]';
            exit;
        end;
        if Url.Contains('/files/') then begin
            FileGets += 1;
            Unexpected := Unexpected or not Url.EndsWith('/files/X-FILE');
            Body := '<Invoice><ID>X-M4</ID><Note>Ár prófun</Note></Invoice>';
            exit;
        end;
        Invoice.ReadFrom('{"number":"X-M4","status":"PENDING","received_at":"2026-12-01T00:00:00Z","created_at":"2026-12-01T00:00:00Z","date":"2026-12-01","date_due":"2026-12-31","sum":123.45,"sum_tax":23.45,"currency":"EUR","files":[{"id":"X-FILE","filename":"invoice.xml","mimetype":"application/xml","type":"ORIGINAL","href":"https://untrusted.invalid/secret"}]}');
        if NoFiles then
            Invoice.Replace('files', Rows);
        if NoReceivedAt then
            Invoice.Remove('received_at');
        Invoice.Add('id', LowerCase(Format(InvoiceId, 0, 4)));
        if Url.Contains('/v1/invoices?') then begin
            ListPages += 1;
            Tail := CopyStr(Url, StrPos(Url, '&page=') + 6);
            Evaluate(Page, CopyStr(Tail, 1, StrPos(Tail, '&') - 1));
            if (Page = 1) or (ListRows = 1) then
                for Index := 1 to ListRows do
                    Rows.Add(Invoice);
            if (Page = 2) and (ListRows = 100) then
                Rows.Add(Invoice);
            Rows.WriteTo(Body);
        end else
            Invoice.WriteTo(Body);
    end;

    /// <summary>The test person confirms only the synthetic approval dialog.</summary>
    [ConfirmHandler]
    procedure ConfirmPerson(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := ConfirmAnswer;
    end;
}
