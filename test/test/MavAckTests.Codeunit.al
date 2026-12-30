namespace Origo.Bifrost.Maventa.Test;

using Microsoft.eServices.EDocument;
using Origo.Bifrost;
using Origo.Bifrost.Maventa;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>Issue #52: a refused HANDLED acknowledgment keeps its cleaned reason, is listed in openAcknowledgments and is retried only after the invoice actions were read.</summary>
codeunit 99627 "Mav Ack Tests ori"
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
        SecondId: Guid;
        UnclearId: Guid;
        Lcid: Integer;
        Calls: Integer;
        Patches: Integer;
        PatchStatus: Integer;
        PatchSent: Boolean;
        PatchBody: Text;
        SentBody: Text;
        StatusWhileSending: Integer;
        ReasonWhileSending: Text;
        DefaultReads: Integer;
        InfoReads: Integer;
        DefaultStatus: Integer;
        InfoStatus: Integer;
        HandledInDefault: Boolean;
        HandledInInfo: Boolean;
        Unexpected: Boolean;
        Bound: Boolean;
        LastApproval: Text;
        Request: JsonObject;
        RefusalBodyTok: Label '{"code":"not_found","message":"Receive event was not found"}', Locked = true;
        RefusalReasonTok: Label 'not_found: Receive event was not found', Locked = true;

    /// <summary>AC01: the acknowledgment carries exactly the documented body.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC01_AckBody()
    begin
        Initialize(true);
        RunIds(InvoiceId);
        Assert.AreEqual(1, Patches, 'One acknowledgment.');
        Assert.AreEqual('{"state":"HANDLED"}', SentBody, 'Exact body.');
        Cleanup();
    end;

    /// <summary>AC02: a readable code and message are stored as cleaned text, never as the raw body.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC02_ReasonStored()
    var
        Exchange: Record "Maventa Exchange Entry ori";
    begin
        Initialize(true);
        RefuseFirst();
        FindClaim(InvoiceId, Exchange);
        Assert.AreEqual(Exchange.State::AckPending, Exchange.State, 'Still open.');
        Assert.AreEqual('AckRefused', Exchange."Error Code", 'Refused.');
        Assert.AreEqual(404, Exchange."Last HTTP Status", 'Status kept.');
        Assert.AreEqual(RefusalReasonTok, Exchange."Refusal Reason", 'Cleaned reason stored.');
        Cleanup();
    end;

    /// <summary>AC03: the invoice id inside the message of the provider is not stored.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC03_ReasonHidesInvoiceId()
    var
        Exchange: Record "Maventa Exchange Entry ori";
    begin
        Initialize(true);
        PatchBody := '{"code":"not_found","message":"No event for invoice ' + UpperCase(IdText(InvoiceId)) + ' exists"}';
        RefuseFirst();
        FindClaim(InvoiceId, Exchange);
        Assert.AreEqual('not_found: No event for invoice *** exists', Exchange."Refusal Reason", 'Invoice id removed, the rest stays readable.');
        Cleanup();
    end;

    /// <summary>AC04: an unreadable body gives the localized text that no reason is recorded.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC04_NoReadableReason()
    var
        Exchange: Record "Maventa Exchange Entry ori";
        Response: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize(true);
            PatchBody := '<html>not found</html>';
            Response := RefuseFirst();
            FindClaim(InvoiceId, Exchange);
            Assert.AreEqual('', Exchange."Refusal Reason", 'The raw body is never stored.');
            CheckRow(Response, InvoiceId, 'Refused', 404, NoReason(), true);
            Cleanup();
        end;
    end;

    /// <summary>AC05: a 404 is one Refused row with the stored reason; the receive itself succeeded.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC05_RefusedRow()
    var
        Response: JsonObject;
    begin
        Initialize(true);
        Response := RefuseFirst();
        Assert.AreEqual(1, Response.GetArray('imported').Count(), 'Imported.');
        Assert.AreEqual(1, Response.GetInteger('pendingAcknowledgments'), 'Number of rows.');
        CheckRow(Response, InvoiceId, 'Refused', 404, RefusalReasonTok, true);
        Cleanup();
    end;

    /// <summary>AC06: a 503 answer is one Unclear row with status 503 and no reason.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC06_UnclearAnswerRow()
    var
        Response: JsonObject;
    begin
        Initialize(true);
        PatchStatus := 503;
        Response := RunIds(InvoiceId);
        Assert.AreEqual(1, Response.GetInteger('pendingAcknowledgments'), 'Number of rows.');
        CheckRow(Response, InvoiceId, 'Unclear', 503, '', true);
        Cleanup();
    end;

    /// <summary>AC07: a PATCH without any answer is one Unclear row with status 0 and no reason.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC07_NoAnswerRow()
    var
        Response: JsonObject;
    begin
        Initialize(true);
        PatchSent := false;
        Response := RunIds(InvoiceId);
        Assert.AreEqual(1, Patches, 'One attempt; a write is never retried by the transport.');
        CheckRow(Response, InvoiceId, 'Unclear', 0, '', true);
        Cleanup();
    end;

    /// <summary>AC08: an accepted acknowledgment leaves no row.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC08_AcceptedNoRow()
    var
        Response: JsonObject;
    begin
        Initialize(true);
        Response := RunIds(InvoiceId);
        CheckNoRow(Response);
        Cleanup();
    end;

    /// <summary>AC09: nextStep counts only the refused rows, in the session language; pendingAcknowledgments counts all rows.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC09_RefusedNextStep()
    var
        Response: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize(true);
            Response := RefuseFirst();
            Assert.AreEqual(RefusedNextStep(1), Response.GetText('nextStep'), 'New next step.');
            Cleanup();
            Initialize(true);
            SecondId := CreateGuid();
            UnclearId := SecondId;
            PatchStatus := 404;
            Response := RunIds(InvoiceId, SecondId);
            Assert.AreEqual(2, Response.GetInteger('pendingAcknowledgments'), 'One refused and one unclear.');
            Assert.AreEqual(2, Response.GetArray('openAcknowledgments').Count(), 'Both are listed.');
            Assert.AreEqual(RefusedNextStep(1), Response.GetText('nextStep'), 'Only the refused one is counted.');
            Cleanup();
        end;
    end;

    /// <summary>AC10: without a refused row nextStep stays the ordinary text, also with an unclear row.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC10_NextStepKept()
    var
        Response: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize(true);
            Response := RunIds(InvoiceId);
            Assert.AreEqual(OrdinaryNextStep(), Response.GetText('nextStep'), 'No open row.');
            Cleanup();
            Initialize(true);
            PatchStatus := 503;
            Response := RunIds(InvoiceId);
            Assert.AreEqual(1, Response.GetInteger('pendingAcknowledgments'), 'One unclear row.');
            Assert.AreEqual(OrdinaryNextStep(), Response.GetText('nextStep'), 'Unclear only.');
            Cleanup();
        end;
    end;

    /// <summary>AC11: the default action read shows the handled action, so no PATCH is sent.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC11_HandledInDefaultRead()
    var
        Response: JsonObject;
    begin
        Initialize(true);
        RefuseFirst();
        HandledInDefault := true;
        Response := RunIds(InvoiceId);
        Assert.AreEqual(1, Patches, 'Only the first attempt.');
        Assert.AreEqual(1, DefaultReads, 'Default read first.');
        Assert.AreEqual(0, InfoReads, 'The second read is not needed.');
        CheckNoRow(Response);
        Cleanup();
    end;

    /// <summary>AC12: only the INFO read shows the handled action, so no PATCH is sent.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC12_HandledInInfoRead()
    var
        Response: JsonObject;
    begin
        Initialize(true);
        RefuseFirst();
        HandledInInfo := true;
        Response := RunIds(InvoiceId);
        Assert.AreEqual(1, Patches, 'Only the first attempt.');
        Assert.AreEqual(1, InfoReads, 'INFO was asked for.');
        CheckNoRow(Response);
        Cleanup();
    end;

    /// <summary>AC13: neither read shows the handled action, so exactly one new PATCH is sent.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC13_OneNewAttempt()
    var
        Response: JsonObject;
    begin
        Initialize(true);
        RefuseFirst();
        Response := RunIds(InvoiceId);
        Assert.AreEqual(2, Patches, 'One new attempt.');
        Assert.AreEqual(1, DefaultReads, 'Default read.');
        Assert.AreEqual(1, InfoReads, 'INFO read.');
        CheckRow(Response, InvoiceId, 'Refused', 404, RefusalReasonTok, true);
        Cleanup();
    end;

    /// <summary>AC14: a refused claim that a read shows as handled gets the state Handled and loses its reason.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC14_StateHandled()
    var
        Exchange: Record "Maventa Exchange Entry ori";
    begin
        Initialize(true);
        RefuseFirst();
        HandledInInfo := true;
        RunIds(InvoiceId);
        FindClaim(InvoiceId, Exchange);
        Assert.AreEqual(Exchange.State::Handled, Exchange.State, 'Handled.');
        Assert.IsTrue(Exchange.Acknowledged, 'Acknowledged.');
        Assert.AreEqual('', Exchange."Error Code", 'No error code.');
        Assert.AreEqual('', Exchange."Refusal Reason", 'No reason.');
        Cleanup();
    end;

    /// <summary>AC15: an accepted new attempt empties the reason.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC15_ReasonCleared()
    var
        Exchange: Record "Maventa Exchange Entry ori";
    begin
        Initialize(true);
        RefuseFirst();
        PatchStatus := 204;
        RunIds(InvoiceId);
        FindClaim(InvoiceId, Exchange);
        Assert.AreEqual(2, Patches, 'One new attempt.');
        Assert.AreEqual(Exchange.State::Handled, Exchange.State, 'Handled.');
        Assert.AreEqual('', Exchange."Refusal Reason", 'Reason emptied.');
        Cleanup();
    end;

    /// <summary>AC16: while a new attempt is being sent the claim shows no old status and no old reason.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC16_StatusResetOnAttempt()
    begin
        Initialize(true);
        RefuseFirst();
        StatusWhileSending := -1;
        ReasonWhileSending := 'unread';
        RunIds(InvoiceId);
        Assert.AreEqual(2, Patches, 'One new attempt.');
        Assert.AreEqual(0, StatusWhileSending, 'Status reset.');
        Assert.AreEqual('', ReasonWhileSending, 'Reason reset.');
        Cleanup();
    end;

    /// <summary>AC17: a refused INFO read sends no PATCH, and the row says that nothing was attempted.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC17_FailedReadNoPatch()
    var
        Response: JsonObject;
    begin
        Initialize(true);
        RefuseFirst();
        InfoStatus := 400;
        Response := RunIds(InvoiceId);
        Assert.AreEqual(1, InfoReads, 'INFO was asked for.');
        Assert.AreEqual(1, Patches, 'Nothing new is sent.');
        CheckRow(Response, InvoiceId, 'Refused', 404, RefusalReasonTok, false);
        Cleanup();
    end;

    /// <summary>AC18: a failed INFO read changes nothing on the claim.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC18_FailedReadKeepsClaim()
    var
        Exchange: Record "Maventa Exchange Entry ori";
    begin
        Initialize(true);
        RefuseFirst();
        InfoStatus := 400;
        RunIds(InvoiceId);
        FindClaim(InvoiceId, Exchange);
        Assert.AreEqual(Exchange.State::AckPending, Exchange.State, 'Still open.');
        Assert.AreEqual('AckRefused', Exchange."Error Code", 'Still refused.');
        Assert.AreEqual(404, Exchange."Last HTTP Status", 'Status kept.');
        Assert.AreEqual(RefusalReasonTok, Exchange."Refusal Reason", 'Reason kept.');
        Cleanup();
    end;

    /// <summary>AC17/AC18: a failed first action read also sends nothing and keeps the claim.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC17_FailedDefaultReadNoPatch()
    var
        Response: JsonObject;
    begin
        Initialize(true);
        RefuseFirst();
        DefaultStatus := 400;
        Response := RunIds(InvoiceId);
        Assert.AreEqual(1, Patches, 'Nothing new is sent.');
        Assert.AreEqual(0, InfoReads, 'The run stops at the first failed read.');
        CheckRow(Response, InvoiceId, 'Refused', 404, RefusalReasonTok, false);
        Cleanup();
    end;

    /// <summary>AC19: repeating an approval that only retried the claim lists it as its one Refused row.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC19_ReplayRetriedClaim()
    var
        Response: JsonObject;
        ApprovalB: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize(true);
            ApprovalB := RefusedTwice(false);
            Response := Replay(ApprovalB);
            CheckRow(Response, InvoiceId, 'Refused', 404, RefusalReasonTok, false);
            Assert.AreEqual(RefusedNextStep(1), Response.GetText('nextStep'), 'The next step also in a replay.');
            Cleanup();
        end;
    end;

    /// <summary>AC20: the replay also counts the retried claim.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC20_ReplayPendingCount()
    var
        Response: JsonObject;
        ApprovalB: Text;
    begin
        Initialize(true);
        ApprovalB := RefusedTwice(false);
        Response := Replay(ApprovalB);
        Assert.AreEqual(1, Response.GetInteger('pendingAcknowledgments'), 'One open claim.');
        Assert.AreEqual(0, Response.GetArray('imported').Count(), 'Approval B imported nothing.');
        Cleanup();
    end;

    /// <summary>AC21: a replay makes zero HTTP calls.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC21_ReplayNoHttp()
    var
        ApprovalB: Text;
    begin
        Initialize(true);
        ApprovalB := RefusedTwice(false);
        Calls := 0;
        Replay(ApprovalB);
        Assert.AreEqual(0, Calls, 'No call.');
        Cleanup();
    end;

    /// <summary>AC22: the claim keeps the approval that imported it.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC22_OwnerKept()
    var
        Exchange: Record "Maventa Exchange Entry ori";
        ApprovalA: Guid;
    begin
        Initialize(true);
        RefuseFirst();
        FindClaim(InvoiceId, Exchange);
        ApprovalA := Exchange."Approval Id";
        Assert.AreEqual(LastApproval, IdText(ApprovalA), 'Imported by A.');
        RunIds(InvoiceId);
        Assert.AreNotEqual(LastApproval, IdText(ApprovalA), 'B is another approval.');
        Replay(LastApproval);
        FindClaim(InvoiceId, Exchange);
        Assert.AreEqual(ApprovalA, Exchange."Approval Id", 'Still owned by A.');
        Cleanup();
    end;

    /// <summary>AC23: repeating a completed window lists a claim received in it.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC23_ReplayWindow()
    var
        Response: JsonObject;
        ApprovalB: Text;
    begin
        Initialize(true);
        ApprovalB := RefusedTwice(true);
        Response := Replay(ApprovalB);
        Assert.AreEqual('WINDOW', Response.GetText('mode'), 'B is a window.');
        CheckRow(Response, InvoiceId, 'Refused', 404, RefusalReasonTok, false);
        Cleanup();
    end;

    /// <summary>AC23: both ends of the window are included, a second outside is not.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC23_ReplayWindowBounds()
    var
        ApprovalB: Text;
    begin
        Initialize(true);
        ApprovalB := RefusedTwice(true);
        MoveReceivedAt('2026-12-01T00:00:00Z');
        CheckRow(Replay(ApprovalB), InvoiceId, 'Refused', 404, RefusalReasonTok, false);
        MoveReceivedAt('2026-12-02T00:00:00Z');
        CheckRow(Replay(ApprovalB), InvoiceId, 'Refused', 404, RefusalReasonTok, false);
        MoveReceivedAt('2026-11-30T23:59:59Z');
        CheckNoRow(Replay(ApprovalB));
        MoveReceivedAt('2026-12-02T00:00:01Z');
        CheckNoRow(Replay(ApprovalB));
        Cleanup();
    end;

    /// <summary>AC24: a claim that a later approval got handled is no longer listed.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC24_ReplayCurrentState()
    var
        Response: JsonObject;
        ApprovalB: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize(true);
            ApprovalB := RefusedTwice(false);
            PatchStatus := 204;
            RunIds(InvoiceId);
            Response := Replay(ApprovalB);
            CheckNoRow(Response);
            Assert.AreEqual(OrdinaryNextStep(), Response.GetText('nextStep'), 'Ordinary next step again.');
            Cleanup();
        end;
    end;

    /// <summary>AC25: an open claim outside the id list of the repeated approval is not listed.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC25_ReplayOtherClaim()
    var
        Response: JsonObject;
    begin
        Initialize(true);
        RefuseFirst();
        SecondId := CreateGuid();
        Response := RunIds(SecondId);
        CheckRow(Response, SecondId, 'Refused', 404, RefusalReasonTok, true);
        Response := Replay(LastApproval);
        CheckRow(Response, SecondId, 'Refused', 404, RefusalReasonTok, false);
        Cleanup();
    end;

    /// <summary>AC25: a claim of another provider company or environment is never listed.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC25_ReplayOtherCompany()
    var
        Exchange: Record "Maventa Exchange Entry ori";
        CompanyId: Guid;
    begin
        Initialize(true);
        RefuseFirst();
        FindClaim(InvoiceId, Exchange);
        CompanyId := Exchange."Provider Company Id";
        Exchange."Provider Company Id" := CreateGuid();
        Exchange.Modify();
        Commit();
        CheckNoRow(Replay(LastApproval));
        Exchange."Provider Company Id" := CompanyId;
        Exchange.Environment := Exchange.Environment::Production;
        Exchange.Modify();
        Commit();
        CheckNoRow(Replay(LastApproval));
        Cleanup();
    end;

    /// <summary>Change 6: with acknowledgment off a run returns no rows and sends nothing; a replay still reads the claims.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AckDisabled_RunEmptyReplayReads()
    var
        Response: JsonObject;
    begin
        Initialize(true);
        RefuseFirst();
        SetAcknowledge(false);
        Response := RunIds(InvoiceId);
        CheckNoRow(Response);
        Assert.AreEqual(1, Patches, 'Nothing new is sent.');
        Assert.AreEqual(0, DefaultReads, 'No action read.');
        CheckRow(Replay(LastApproval), InvoiceId, 'Refused', 404, RefusalReasonTok, false);
        Cleanup();
    end;

    /// <summary>Clarification 1: an earlier attempt that may still be in flight is listed as Unclear and not attempted.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_InFlight_NotAttempted()
    var
        Exchange: Record "Maventa Exchange Entry ori";
        Response: JsonObject;
    begin
        Initialize(true);
        PatchStatus := 503;
        RunIds(InvoiceId);
        FindClaim(InvoiceId, Exchange);
        DefaultReads := 0;
        Exchange."Attempted At" := CurrentDateTime();
        Exchange.Modify();
        Commit();
        Response := RunIds(InvoiceId);
        Assert.AreEqual(1, Patches, 'Never sent beside another attempt.');
        Assert.AreEqual(0, DefaultReads, 'Not reconciled while in flight.');
        CheckRow(Response, InvoiceId, 'Unclear', 503, '', false);
        Cleanup();
    end;

    /// <summary>AC26: a refused claim from before the reason field is retried once and becomes Handled.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC26_LegacyHandled()
    var
        Exchange: Record "Maventa Exchange Entry ori";
    begin
        Initialize(true);
        MakeLegacy();
        PatchStatus := 204;
        RunIds(InvoiceId);
        Assert.AreEqual(1, DefaultReads, 'Default read.');
        Assert.AreEqual(1, InfoReads, 'INFO read.');
        Assert.AreEqual(2, Patches, 'One new attempt.');
        FindClaim(InvoiceId, Exchange);
        Assert.AreEqual(Exchange.State::Handled, Exchange.State, 'Handled.');
        Cleanup();
    end;

    /// <summary>AC27: the same single Incoming Document stays.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC27_LegacyDocumentKept()
    var
        Exchange: Record "Maventa Exchange Entry ori";
        DocumentId: Guid;
    begin
        Initialize(true);
        MakeLegacy();
        DocumentId := OnlyDocument();
        PatchStatus := 204;
        RunIds(InvoiceId);
        Assert.AreEqual(DocumentId, OnlyDocument(), 'Same document.');
        FindClaim(InvoiceId, Exchange);
        Assert.AreEqual(DocumentId, Exchange."Incoming Document Id", 'The claim still points to it.');
        Cleanup();
    end;

    /// <summary>AC28: the retry imports nothing.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC28_LegacyNoImport()
    var
        Response: JsonObject;
    begin
        Initialize(true);
        MakeLegacy();
        PatchStatus := 204;
        Response := RunIds(InvoiceId);
        Assert.AreEqual(0, Response.GetArray('imported').Count(), 'Nothing imported.');
        Assert.AreEqual(1, Response.GetArray('duplicates').Count(), 'Known invoice.');
        Cleanup();
    end;

    /// <summary>AC29: the log page shows the localized missing-reason text for a legacy claim, the stored reason for a new one and nothing for an unclear one.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC29_LegacyDisplay()
    var
        Exchange: Record "Maventa Exchange Entry ori";
    begin
        foreach Lcid in Languages() do begin
            Initialize(true);
            RefuseFirst();
            CheckLogPage(RefusalReasonTok);
            FindClaim(InvoiceId, Exchange);
            Exchange."Refusal Reason" := '';
            Exchange.Modify();
            Commit();
            CheckLogPage(NoReason());
            Exchange."Error Code" := 'AckUnknown';
            Exchange.Modify();
            Commit();
            CheckLogPage('');
            Cleanup();
        end;
    end;

    /// <summary>AC30: MAV Receive ori is enough to store the reason; a role without the receive capability is refused.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC30_ReceiveRole()
    var
        Exchange: Record "Maventa Exchange Entry ori";
        Response: JsonObject;
    begin
        Initialize(true);
        SetRole('MAV Receive ori');
        RefuseFirst();
        FindClaim(InvoiceId, Exchange);
        Assert.AreEqual(RefusalReasonTok, Exchange."Refusal Reason", 'Stored with the receive role only.');
        Calls := 0;
        SetRole('BIFROST MAVRead ori');
        Clear(Request);
        Request.Add('connectionCode', ConnectionCode);
        Request.Add('approvalId', LastApproval);
        Response := Dispatch(Request);
        Assert.AreEqual('Error', Response.GetText('status'), 'No receive capability.');
        Assert.AreEqual(0, Calls, 'Zero HTTP.');
        SetRole('MAV Receive ori');
        Cleanup();
    end;

    local procedure Languages() Values: List of [Integer]
    begin
        Values.Add(1033);
        Values.Add(1039);
    end;

    local procedure InLanguage(English: Text; Icelandic: Text): Text
    begin
        if Lcid = 1039 then
            exit(Icelandic);
        exit(English);
    end;

    local procedure NoReason(): Text
    begin
        exit(InLanguage('No readable reason is recorded (HTTP status 404).', 'Engin læsileg ástæða er skráð (HTTP-staða 404).'));
    end;

    local procedure RefusedNextStep(RefusedCount: Integer): Text
    begin
        exit(StrSubstNo(InLanguage(
            'Maventa refused to mark invoices as handled (count: %1). See openAcknowledgments and Maventa Exchange Log. The documents are imported; do not import them again. When the cause is corrected, repeat the same invoiceIds with a new approval.',
            'Maventa hafnaði því að merkja reikninga sem afgreidda (fjöldi: %1). Sjá openAcknowledgments og Maventa-samskiptaskrá. Skjölin eru komin inn; ekki flytja þau inn aftur. Þegar orsökin hefur verið leiðrétt skaltu endurtaka sömu invoiceIds með nýrri samþykkt.'), RefusedCount));
    end;

    local procedure OrdinaryNextStep(): Text
    begin
        exit(InLanguage(
            'Open the Incoming Documents to process the imported documents. Repeat the same invoiceIds with a new approval to retry pending acknowledgments.',
            'Opnaðu innkomin skjöl til að vinna úr innfluttum skjölum. Endurtaktu sömu invoiceIds með nýrri samþykkt til að reyna aftur óstaðfestar staðfestingar.'));
    end;

    local procedure IdText(Id: Guid): Text
    begin
        exit(LowerCase(Format(Id, 0, 4)));
    end;

    local procedure Initialize(Acknowledge: Boolean)
    var
        Setup: Record "Maventa Setup ori";
    begin
        if not Bound then
            Bound := BindSubscription(this);
        if Lcid = 0 then
            Lcid := 1033;
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Permission mocking must be active.');
        PermissionsMock.Stop();
        ConnectionCode := CopyStr('X' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 20);
        InvoiceId := CreateGuid();
        Clear(SecondId);
        Clear(UnclearId);
        Setup.Code := ConnectionCode;
        Setup.Insert(true);
        Setup.Validate("Company Reference", CreateGuid());
        Setup.Modify(true);
        Tokens.StoreKey(false, ConnectionCode, false, SecretText.SecretStrSubstNo('bift-ack-user-key'));
        Tokens.StoreKey(false, ConnectionCode, true, SecretText.SecretStrSubstNo('bift-ack-vendor-key'));
        Setup.Get(ConnectionCode);
        Setup.Validate(Enabled, true);
        Setup."Receiving Owner" := Setup."Receiving Owner"::Maventa;
        Setup."Acknowledge Enabled" := Acknowledge;
        Setup.Modify(true);
        Commit();
        PermissionsMock.Start();
        SetRole('MAV Receive ori');
        Calls := 0;
        Patches := 0;
        PatchStatus := 204;
        PatchSent := true;
        PatchBody := RefusalBodyTok;
        SentBody := '';
        DefaultReads := 0;
        InfoReads := 0;
        DefaultStatus := 200;
        InfoStatus := 200;
        HandledInDefault := false;
        HandledInInfo := false;
        Unexpected := false;
        LastApproval := '';
    end;

    local procedure SetAcknowledge(Value: Boolean)
    var
        Setup: Record "Maventa Setup ori";
    begin
        PermissionsMock.Stop();
        Setup.Get(ConnectionCode);
        Setup."Acknowledge Enabled" := Value;
        Setup.Modify();
        Commit();
        PermissionsMock.Start();
        SetRole('MAV Receive ori');
    end;

    local procedure SetRole(Role: Code[20])
    begin
        LowerPermissions.SetExactPermissionSet(Role);
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('Maventa Test ori');
    end;

    /// <summary>Imports the invoice; the provider refuses the acknowledgment with 404.</summary>
    local procedure RefuseFirst() Response: JsonObject
    begin
        PatchStatus := 404;
        Response := RunIds(InvoiceId);
        Assert.AreEqual(1, Response.GetArray('imported').Count(), 'Imported.');
        Assert.AreEqual(1, Patches, 'One attempt.');
        DefaultReads := 0; // the import itself also reads the actions once
        InfoReads := 0;
    end;

    /// <summary>Approval A imports and is refused, approval B retries the claim and is refused; returns B.</summary>
    local procedure RefusedTwice(UseWindow: Boolean): Text
    begin
        RefuseFirst();
        if UseWindow then
            RunWindow()
        else
            RunIds(InvoiceId);
        Assert.AreEqual(2, Patches, 'B tried once more.');
        exit(LastApproval);
    end;

    /// <summary>A refused claim as the version before the reason field left it: no reason, Incoming Document present.</summary>
    local procedure MakeLegacy()
    var
        Exchange: Record "Maventa Exchange Entry ori";
    begin
        RefuseFirst();
        FindClaim(InvoiceId, Exchange);
        Exchange."Refusal Reason" := '';
        Exchange.Modify();
        Commit();
    end;

    local procedure MoveReceivedAt(Utc: Text)
    var
        Exchange: Record "Maventa Exchange Entry ori";
    begin
        FindClaim(InvoiceId, Exchange);
        Evaluate(Exchange."Received At", Utc, 9);
        Exchange.Modify();
        Commit();
    end;

    local procedure RunIds(FirstId: Guid): JsonObject
    var
        NoId: Guid;
    begin
        exit(RunIds(FirstId, NoId));
    end;

    local procedure RunIds(FirstId: Guid; OtherId: Guid): JsonObject
    var
        Ids: JsonArray;
    begin
        Clear(Request);
        Request.Add('connectionCode', ConnectionCode);
        Ids.Add(IdText(FirstId));
        if not IsNullGuid(OtherId) then
            Ids.Add(IdText(OtherId));
        Request.Add('invoiceIds', Ids);
        exit(RunApproved());
    end;

    local procedure RunWindow()
    begin
        Clear(Request);
        Request.Add('connectionCode', ConnectionCode);
        Request.Add('from', '2026-12-01T00:00:00Z');
        Request.Add('to', '2026-12-02T00:00:00Z');
        RunApproved();
    end;

    local procedure RunApproved() Response: JsonObject
    var
        Approval: Record "Maventa Approval ori";
        Approvals: TestPage "Maventa Approvals ori";
        Id: Guid;
    begin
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
        LastApproval := IdText(Id);
        Request.Add('approvalId', LastApproval);
        Response := Dispatch(Request);
        Success(Response);
        Assert.AreEqual('Completed', Response.GetText('state'), 'Completed.');
    end;

    local procedure Replay(ApprovalText: Text) Response: JsonObject
    begin
        Clear(Request);
        Request.Add('connectionCode', ConnectionCode);
        Request.Add('approvalId', ApprovalText);
        Response := Dispatch(Request);
        Success(Response);
        Assert.AreEqual('Completed', Response.GetText('state'), 'Completed before.');
    end;

    local procedure FindClaim(Id: Guid; var Exchange: Record "Maventa Exchange Entry ori")
    begin
        Exchange.Reset();
        Exchange.SetRange("Provider Document Id", Id);
        Exchange.SetRange(Direction, 'RECEIVED');
        Assert.AreEqual(1, Exchange.Count(), 'Exactly one claim.');
        Exchange.FindFirst();
    end;

    local procedure OnlyDocument(): Guid
    var
        IncomingDocument: Record "Incoming Document";
    begin
        IncomingDocument.SetRange("Maventa Document Id ori", InvoiceId);
        Assert.AreEqual(1, IncomingDocument.Count(), 'Exactly one Incoming Document.');
        IncomingDocument.FindFirst();
        exit(IncomingDocument.SystemId);
    end;

    local procedure CheckRow(Response: JsonObject; Id: Guid; Outcome: Text; HttpStatus: Integer; Reason: Text; Attempted: Boolean)
    var
        Row: JsonToken;
    begin
        Assert.AreEqual(1, Response.GetArray('openAcknowledgments').Count(), 'Exactly one open row.');
        Assert.AreEqual(1, Response.GetInteger('pendingAcknowledgments'), 'The count equals the rows.');
        Response.GetArray('openAcknowledgments').Get(0, Row);
        Assert.AreEqual(IdText(Id), Row.AsObject().GetText('invoiceId'), 'invoiceId');
        Assert.AreEqual(Outcome, Row.AsObject().GetText('outcome'), 'outcome');
        Assert.AreEqual(HttpStatus, Row.AsObject().GetInteger('httpStatus'), 'httpStatus');
        Assert.AreEqual(Reason, Row.AsObject().GetText('reason'), 'reason');
        Assert.AreEqual(Attempted, Row.AsObject().GetBoolean('attempted'), 'attempted');
    end;

    local procedure CheckNoRow(Response: JsonObject)
    begin
        Assert.AreEqual(0, Response.GetArray('openAcknowledgments').Count(), 'No open row.');
        Assert.AreEqual(0, Response.GetInteger('pendingAcknowledgments'), 'Nothing pending.');
    end;

    local procedure CheckLogPage(Expected: Text)
    var
        Exchange: Record "Maventa Exchange Entry ori";
        ExchangeLog: TestPage "Maventa Exchange Log ori";
        Shown: Text;
    begin
        FindClaim(InvoiceId, Exchange);
        GlobalLanguage(Lcid);
        ExchangeLog.OpenView();
        ExchangeLog.GoToRecord(Exchange);
        Shown := ExchangeLog.RefusalReason.Value();
        ExchangeLog.Close();
        GlobalLanguage(1033);
        Assert.AreEqual(Expected, Shown, 'Refusal Reason column.');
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
        IncomingDocument.SetFilter("Maventa Document Id ori", '%1|%2', InvoiceId, SecondOrFirst());
        if IncomingDocument.FindSet() then
            repeat
                Attachment.SetRange("Incoming Document Entry No.", IncomingDocument."Entry No.");
                Attachment.DeleteAll();
            until IncomingDocument.Next() = 0;
        IncomingDocument.DeleteAll();
        if Setup.Get(ConnectionCode) then
            Setup.Delete(true);
        Commit();
        PermissionsMock.Start();
    end;

    /// <summary>A null GUID in the cleanup filter would match every ordinary Incoming Document.</summary>
    local procedure SecondOrFirst(): Guid
    begin
        if IsNullGuid(SecondId) then
            exit(InvoiceId);
        exit(SecondId);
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
        Dispatcher.EnqueueAndProcess(Enum::"Message Type ori"::"Maventa.Invoice.Receive", Enum::"Message Version ori"::"1.0", '', 'X-ACK-TEST', 'text/json', RequestContent, EmptyTask, Lcid, MessageId, ResponseContent, ContentType, ResponseTime);
        ResponseContent.GetSubText(ResponseText, 1);
        Assert.IsFalse(ResponseText.Contains('bift-ack-token') or ResponseText.Contains('bift-ack-user-key') or ResponseText.Contains('bift-ack-vendor-key'), 'No secret in the response.');
        Assert.IsTrue(Response.ReadFrom(ResponseText), 'Structured public response.');
    end;

    local procedure Success(Response: JsonObject)
    var
        Serialized: Text;
    begin
        Response.WriteTo(Serialized);
        Assert.AreEqual('Success', Response.GetText('status'), Serialized);
    end;

    local procedure InvoiceXml(Root: Text): Text
    begin
        exit('<?xml version="1.0" encoding="UTF-8"?><' + Root + ' xmlns="urn:test"><ID>X-M4</ID><Note>Ár prófun</Note></' + Root + '>');
    end;

    local procedure UrlInvoice(Url: Text): Guid
    begin
        if Url.Contains(IdText(InvoiceId)) then
            exit(InvoiceId);
        if not IsNullGuid(SecondId) then
            if Url.Contains(IdText(SecondId)) then
                exit(SecondId);
        Unexpected := true;
    end;

    /// <summary>Follows the provider schema: the default action read never returns INFO rows, the INFO read returns only those, and a refusal has a JSON body.</summary>
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa HTTP ori", OnBeforeSendRequest, '', false, false)]
    local procedure MockSend(Method: Text; Url: Text; PublicBodyPart: Text; HasToken: Boolean; var Sent: Boolean; var StatusCode: Integer; var Body: Text; var RetryAfter: Text; var ContentType: Text; var Handled: Boolean)
    begin
        Calls += 1;
        Handled := true;
        Sent := true;
        StatusCode := 200;
        RetryAfter := '0';
        if Url.EndsWith('/oauth2/token') then begin
            Unexpected := Unexpected or (Method <> 'POST') or not PublicBodyPart.Contains('scope=invoice:receive+invoice:send');
            Body := '{"access_token":"bift-ack-token","token_type":"bearer","expires_in":3600}';
            exit;
        end;
        Unexpected := Unexpected or not Url.StartsWith('https://ax-stage.maventa.com/v1/invoices') or not HasToken;
        if Method = 'PATCH' then begin
            MockPatch(Url, PublicBodyPart, Sent, StatusCode, Body);
            exit;
        end;
        Unexpected := Unexpected or (Method <> 'GET');
        case true of
            Url.Contains('/actions?'):
                MockActions(Url, StatusCode, Body);
            Url.Contains('return_format'):
                begin
                    Body := InvoiceXml('Invoice');
                    ContentType := 'application/xml';
                end;
            Url.Contains('/v1/invoices?'):
                Body := '[' + InvoiceJson(InvoiceId) + ']';
            else
                Body := InvoiceJson(UrlInvoice(Url));
        end;
    end;

    local procedure MockPatch(Url: Text; PublicBodyPart: Text; var Sent: Boolean; var StatusCode: Integer; var Body: Text)
    var
        Exchange: Record "Maventa Exchange Entry ori";
        Id: Guid;
    begin
        Patches += 1;
        SentBody := PublicBodyPart;
        Id := UrlInvoice(Url);
        Unexpected := Unexpected or not Url.EndsWith('/v1/invoices/' + IdText(Id) + '/invoice_events');
        FindClaim(Id, Exchange);
        StatusWhileSending := Exchange."Last HTTP Status";
        ReasonWhileSending := Exchange."Refusal Reason";
        Sent := PatchSent;
        StatusCode := PatchStatus;
        if Id = UnclearId then
            StatusCode := 503;
        if StatusCode <> 204 then
            Body := PatchBody;
    end;

    local procedure MockActions(Url: Text; var StatusCode: Integer; var Body: Text)
    var
        HandledRowTok: Label '{"type":"%1","channel":"EINVOICE","key":"action_marked_as_handled","happened_at":"2026-12-02T00:00:00Z"}', Locked = true;
        ReceivedRowTok: Label '{"type":"RECEIVED","channel":"EINVOICE","key":"action_incoming_receive","happened_at":"2026-12-01T00:00:00Z"}', Locked = true;
    begin
        if Url.EndsWith('/actions?channel_details_version=1&type[]=INFO') then begin
            InfoReads += 1;
            StatusCode := InfoStatus;
            Body := '[]';
            if HandledInInfo then
                Body := '[' + StrSubstNo(HandledRowTok, 'INFO') + ']';
        end else begin
            Unexpected := Unexpected or not Url.EndsWith('/actions?channel_details_version=1');
            DefaultReads += 1;
            StatusCode := DefaultStatus;
            Body := '[' + ReceivedRowTok + ']';
            if HandledInDefault then
                Body := '[' + StrSubstNo(HandledRowTok, 'RECEIVED') + ',' + ReceivedRowTok + ']';
        end;
        if StatusCode <> 200 then
            Body := '{"code":"invalid_parameters","message":"Request parameters are invalid"}';
    end;

    local procedure InvoiceJson(Id: Guid) Result: Text
    var
        Invoice: JsonObject;
    begin
        Invoice.ReadFrom('{"number":"X-ACK","status":"PENDING","received_at":"2026-12-01T12:00:00Z","created_at":"2026-12-01T12:00:00Z","date":"2026-12-01","date_due":"2026-12-31","sum":123.45,"sum_tax":23.45,"currency":"EUR","files":[]}');
        Invoice.Add('id', IdText(Id));
        Invoice.WriteTo(Result);
    end;

    /// <summary>The test person confirms only the synthetic approval dialog.</summary>
    [ConfirmHandler]
    procedure ConfirmPerson(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;
}
