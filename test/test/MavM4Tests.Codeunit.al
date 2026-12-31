namespace Origo.Bifrost.Maventa.Test;

using Microsoft.eServices.EDocument;
using Origo.Bifrost;
using Origo.Bifrost.Maventa;
using System.Utilities;
using System.Security.Encryption;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>Issue #21 M4: windowed receive, durable claim, atomic Incoming Document import. Receiving only reads from Maventa (#54).</summary>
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
        Changes: Integer;
        ListRows: Integer;
        ListPages: Integer;
        HasAttachment: Boolean;
        DocStatus: Integer;
        DocBody: Text;
        DocType: Text;
        DocRetryAfter: Text;
        DocUrl: Text;
        DocReads: Integer;
        NoReceivedAt: Boolean;
        FileGets: Integer;
        SecondCode: Code[20];
        Unexpected: Boolean;
        Bound: Boolean;
        ConfirmAnswer: Boolean;
        Request: JsonObject;
        CallLog: List of [Text];

    /// <summary>AC1: the owner defaults Disabled; Disabled and OtherIntegration refuse with zero HTTP.</summary>
    [Test]
    procedure Scenario_AC01_OwnerRefusals()
    var
        Owner: Enum "Maventa Receive Owner ori";
    begin
        foreach Lcid in Languages() do
            foreach Owner in Enum::"Maventa Receive Owner ori".Ordinals() do
                if Owner <> Owner::Maventa then begin
                    Initialize(Owner);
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
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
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
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
            Window();
            Response := RunApproved();
            Assert.AreEqual(1, Response.GetArray('imported').Count(), 'First import.');
            Assert.AreEqual(0, Changes, 'Receiving only reads from Maventa.');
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
            Assert.AreEqual(0, Changes, 'Repeated runs make no changing call.');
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
        Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
        ListRows := 100;
        Window();
        Response := RunApproved();
        Assert.AreEqual(2, ListPages, 'Two pages requested.');
        Assert.AreEqual(1, Response.GetArray('imported').Count(), 'One document.');
        Assert.AreEqual(100, Response.GetArray('duplicates').Count(), 'Boundary duplicates recognized.');
        Assert.AreEqual(1, Documents(), 'One record.');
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

    /// <summary>AC3: a local failure (no document) makes no changing call, no record and does not move the cursor.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC03_LocalFailureNoRecord()
    var
        Cursor: Record "Maventa Poll Cursor ori";
    begin
        Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
        DocType := 'application/json';
        DocBody := '{"message":"not a document"}';
        Window();
        PrepareAndApprove();
        Refused(Request);
        Assert.AreEqual(0, Changes, 'No changing call after a local failure.');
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
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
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
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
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
            Assert.AreEqual(0, DocReads, 'No document is fetched or staged.');
            Assert.AreEqual(0, Documents(), 'No Incoming Document.');
            Assert.AreEqual(0, Claims(), 'No claim.');
            Assert.AreEqual(0, Changes, 'No changing call.');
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
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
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
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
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
        Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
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
        Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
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
        Receive: Codeunit "Mav Inv Receive Impl ori";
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
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
            GlobalLanguage(Lcid);
            if Lcid = 1039 then
                Assert.AreEqual('Flytja móttekna Maventa-reikninga inn sem innkomin skjöl eftir samþykkt einstaklings. Þegar sótt er samkvæmt áætlun nægir að gera það tvisvar til þrisvar á dag.', Receive.GetSelectionDescription(), 'Icelandic selection text.')
            else
                Assert.AreEqual('Import received Maventa invoices as Incoming Documents after person approval. When fetched on a schedule, a couple of times a day is enough.', Receive.GetSelectionDescription(), 'English selection text.');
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
            Assert.IsTrue(Serialized.Contains('Received invoices are tracked in Business Central. Nothing is changed at Maventa'), 'Tracking statement in the help.');
            Assert.IsTrue(Serialized.Contains('A company made with Copy Company'), 'First run statement in the help.');
            Assert.IsTrue(Serialized.Contains('When received invoices are fetched on a schedule, a couple of times a day is enough. The app starts no schedule itself. Every run still needs approval by a person: the request must be approved and the approved run started within 15 minutes after it is prepared, so plan the runs for when someone can approve.'), 'Fetch frequency statement in the help.');
            Assert.IsFalse(Serialized.Contains('openAcknowledgments') or Serialized.Contains('pendingAcknowledgments'), 'Removed answer fields are not in the contract.');
            Assert.AreEqual(0, Calls, 'Help has no provider calls.');
            Cleanup();
        end;
        GlobalLanguage(OriginalLanguage);
    end;

    /// <summary>Issue #50 AC01: an empty files list with an Invoice document gives one Incoming Document.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC01_EmptyFilesImported()
    begin
        foreach Lcid in Languages() do begin
            ReceiveDocument('application/xml', InvoiceXml('Invoice'));
            Assert.AreEqual(1, Documents(), 'One Incoming Document.');
            Cleanup();
        end;
    end;

    /// <summary>Issue #50 AC02: the stored attachment has exactly the bytes of the XML answer.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC02_DocumentExactBytes()
    var
        Attachment: Record "Incoming Document Attachment";
    begin
        foreach Lcid in Languages() do begin
            ReceiveDocument('application/xml', InvoiceXml('Invoice'));
            FindAttachment(Attachment, true);
            Assert.AreEqual(HashOfText(InvoiceXml('Invoice')), HashOfAttachment(Attachment), 'Exact document bytes.');
            Cleanup();
        end;
    end;

    /// <summary>Issue #50 AC03: a CreditNote document is imported; the content type does not decide.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC03_CreditNoteImported()
    begin
        foreach Lcid in Languages() do begin
            ReceiveDocument('text/xml', InvoiceXml('CreditNote'));
            Assert.AreEqual(1, Documents(), 'One Incoming Document.');
            Cleanup();
        end;
    end;

    /// <summary>Issue #50 AC04: the document is asked for with the fixed format.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC04_FixedFormatRequested()
    begin
        foreach Lcid in Languages() do begin
            ReceiveDocument('application/xml', InvoiceXml('Invoice'));
            Assert.IsTrue(DocUrl.EndsWith('/v1/invoices/' + IdText() + '?return_format=PEPPOLBIS30'), DocUrl);
            Assert.AreEqual(1, DocReads, 'One document read.');
            Cleanup();
        end;
    end;

    /// <summary>Issue #50 AC05: with a listed file, the XML document is the main attachment.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC05_XmlIsMainAttachment()
    var
        Attachment: Record "Incoming Document Attachment";
    begin
        foreach Lcid in Languages() do begin
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
            HasAttachment := true;
            RunApproved();
            FindAttachment(Attachment, true);
            Assert.AreEqual('xml', Attachment."File Extension", 'XML document.');
            Assert.AreEqual(HashOfText(DocBody), HashOfAttachment(Attachment), 'The document is the main attachment.');
            Cleanup();
        end;
    end;

    /// <summary>Issue #50 AC06: the listed file follows as the second attachment.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC06_AttachmentFollows()
    var
        Attachment: Record "Incoming Document Attachment";
    begin
        foreach Lcid in Languages() do begin
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
            HasAttachment := true;
            RunApproved();
            FindAttachment(Attachment, false);
            Assert.AreEqual('pdf', Attachment."File Extension", 'The listed file.');
            Assert.AreEqual(HashOfText(AttachmentBody()), HashOfAttachment(Attachment), 'Exact file bytes.');
            Attachment.SetRange("Main Attachment");
            Assert.AreEqual(2, Attachment.Count(), 'Two attachments.');
            Cleanup();
        end;
    end;

    /// <summary>Issue #50 AC07: malformed XML is refused.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC07_MalformedXmlRefused()
    begin
        foreach Lcid in Languages() do
            RefusedDocument(200, 'application/xml', '<Invoice><ID>1</Invoice>', 'application/xml');
    end;

    /// <summary>Issue #50 AC08: a JSON answer is never saved as a document.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC08_JsonRefused()
    begin
        foreach Lcid in Languages() do
            RefusedDocument(200, 'application/json', '{"files":[]}', 'application/json');
    end;

    /// <summary>Issue #50 AC09: an empty body is refused.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC09_EmptyBodyRefused()
    begin
        foreach Lcid in Languages() do
            RefusedDocument(200, 'application/xml', '', 'application/xml');
    end;

    /// <summary>Issue #50 AC10: well-formed XML with another root is refused.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC10_OtherRootRefused()
    begin
        foreach Lcid in Languages() do
            RefusedDocument(200, 'application/xml', InvoiceXml('Order'), 'application/xml');
    end;

    /// <summary>Issue #50 AC11: HTTP 400 gives the named refusal.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC11_Status400Refused()
    begin
        foreach Lcid in Languages() do
            RefusedDocument(400, 'application/json', '{}', 'application/json');
    end;

    /// <summary>Issue #50 AC12: HTTP 400 is not retried.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC12_Status400NotRetried()
    begin
        foreach Lcid in Languages() do begin
            RefusedDocument(400, 'application/json', '{}', 'application/json');
            Assert.AreEqual(1, DocReads, 'Requested once.');
        end;
    end;

    /// <summary>Issue #50 AC13: HTTP 503 on all three attempts gives the named refusal.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC13_Status503Refused()
    begin
        foreach Lcid in Languages() do begin
            RefusedDocument(503, 'text/html', '<html/>', 'text/html');
            Assert.AreEqual(3, DocReads, 'Three attempts.');
        end;
    end;

    /// <summary>Issue #50 AC14: an exposed 302 answer gives the named refusal.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC14_RedirectRefused()
    begin
        foreach Lcid in Languages() do
            RefusedDocument(302, 'text/html', InvoiceXml('Invoice'), 'text/html');
    end;

    /// <summary>Issue #50 AC15: a non-200 answer with a valid Invoice body is refused.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC15_Non200XmlRefused()
    begin
        foreach Lcid in Languages() do
            RefusedDocument(201, 'application/xml', InvoiceXml('Invoice'), 'application/xml');
    end;

    /// <summary>Issue #50 AC16: the refused body never enters the response.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC16_BodyNotDisclosed()
    var
        Serialized: Text;
        Status: Integer;
    begin
        foreach Lcid in Languages() do
            foreach Status in Statuses() do begin
                Serialized := RefusedDocumentText(Status, 'application/xml', '<Order>bift-marker-body</Order>');
                Assert.IsFalse(Serialized.Contains('bift-marker-body'), Serialized);
                Cleanup();
            end;
    end;

    /// <summary>Issue #50 AC17: parameters, blanks and case are dropped from the reported content type.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC17_TypeParametersDropped()
    var
        Serialized: Text;
    begin
        foreach Lcid in Languages() do begin
            Serialized := RefusedDocumentText(200, ' Application/JSON ; charset=utf-8', '{}');
            AssertNamed(Serialized, 200, 'application/json');
            Assert.IsFalse(Serialized.Contains('charset'), Serialized);
            Cleanup();
        end;
    end;

    /// <summary>Issue #50 AC18: an unsafe content type is reported as unknown in the caller's language; 100 characters are still accepted.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC18_UnsafeTypeUnknown()
    var
        Unsafe: List of [Text];
        Value: Text;
        Longest: Text;
        Serialized: Text;
    begin
        Longest := 'application/' + PadStr('', 88, 'x');
        Unsafe.Add('text/<bift-unsafe>');
        Unsafe.Add('text/xml, application/json');
        Unsafe.Add('application/xml; charset=utf-8,application/json');
        Unsafe.Add('application/xml; charset=utf-8, application/xml; charset=utf-8');
        Unsafe.Add('text /xml');
        Unsafe.Add('text/xml/more');
        Unsafe.Add('textxml');
        Unsafe.Add('/xml');
        Unsafe.Add('text/');
        Unsafe.Add('text/bíft');
        Unsafe.Add(Longest + 'x');
        foreach Lcid in Languages() do begin
            foreach Value in Unsafe do begin
                Serialized := RefusedDocumentText(200, Value, '{}');
                AssertNamed(Serialized, 200, UnknownWord());
                Assert.IsFalse(Serialized.Contains(Value), Serialized);
                Cleanup();
            end;
            RefusedDocument(200, Longest, '{}', Longest);
        end;
    end;

    /// <summary>Issue #50 AC19: a refused document creates no Incoming Document.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC19_RefusedNoDocument()
    begin
        foreach Lcid in Languages() do begin
            RefusedDocumentText(200, 'application/json', '{}');
            Assert.AreEqual(0, Documents(), 'No Incoming Document.');
            Cleanup();
        end;
    end;

    /// <summary>Issue #50 AC20: a refused document creates no exchange entry.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC20_RefusedNoClaim()
    begin
        foreach Lcid in Languages() do begin
            RefusedDocumentText(200, 'application/json', '{}');
            Assert.AreEqual(0, Claims(), 'No exchange entry.');
            Cleanup();
        end;
    end;

    /// <summary>Issue #50 AC21: a refused document makes no changing call.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC21_RefusedNoChange()
    begin
        foreach Lcid in Languages() do begin
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
            DocStatus := 400;
            PrepareAndApprove();
            Refused(Request);
            Assert.AreEqual(0, Changes, 'No changing call.');
            Cleanup();
        end;
    end;

    /// <summary>Issue #50 AC22: a refused document in a window leaves the completed point unchanged.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC22_RefusedCursorStays()
    var
        Cursor: Record "Maventa Poll Cursor ori";
        Before: DateTime;
    begin
        Evaluate(Before, '2026-11-30T00:00:00Z', 9);
        foreach Lcid in Languages() do begin
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
            PermissionsMock.Stop();
            Cursor.Init();
            Cursor."Connection Code" := ConnectionCode;
            Cursor.Stream := 'WINDOW';
            Cursor."Completed Through" := Before;
            Cursor.Insert();
            Commit();
            PermissionsMock.Start();
            SetRole('MAV Receive ori');
            DocStatus := 400;
            PrepareAndApprove();
            Refused(Request);
            Assert.AreEqual(1, DocReads, 'The window reached the document.');
            Cursor.Get(ConnectionCode, 'WINDOW');
            Assert.AreEqual(Before, Cursor."Completed Through", 'Cursor stays.');
            Cleanup();
        end;
    end;

    /// <summary>Issue #50 AC23: a refused document means no listed file is read.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC23_RefusedNoFileRead()
    begin
        foreach Lcid in Languages() do begin
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
            HasAttachment := true;
            DocStatus := 400;
            PrepareAndApprove();
            Refused(Request);
            Assert.AreEqual(0, FileGets, 'No file read.');
            Cleanup();
        end;
    end;

    /// <summary>Issue #50 AC24: a document of exactly Max File Bytes is imported.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC24_SizeAtLimit()
    begin
        foreach Lcid in Languages() do begin
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
            SetMaxFileBytes(ByteLength(DocBody));
            RunApproved();
            Assert.AreEqual(1, Documents(), 'Imported at the limit.');
            Cleanup();
        end;
    end;

    /// <summary>Issue #50 AC25: a document one byte above Max File Bytes is refused with the existing size error.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC25_SizeAboveLimit()
    var
        Response: JsonObject;
        Serialized: Text;
        Limit: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
            Limit := ByteLength(DocBody) - 1;
            SetMaxFileBytes(Limit);
            PrepareAndApprove();
            Response := Dispatch(Request);
            Response.WriteTo(Serialized);
            Assert.AreEqual('Error', Response.GetText('status'), Serialized);
            Assert.IsTrue(Serialized.Contains(' ' + Format(Limit) + ' '), Serialized);
            Assert.IsFalse(Serialized.Contains('HTTP 200, '), 'The size error, not the document refusal.');
            Assert.AreEqual(0, Documents(), 'No record.');
            Cleanup();
        end;
    end;

    /// <summary>Issue #50 AC26: a second approved receive of the same id is a duplicate.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC26_ReplayIsDuplicate()
    var
        Response: JsonObject;
        Duplicate: JsonToken;
    begin
        foreach Lcid in Languages() do begin
            ReceiveDocument('application/xml', InvoiceXml('Invoice'));
            Response := Replay();
            Assert.AreEqual(1, Response.GetArray('duplicates').Count(), 'One duplicate.');
            Response.GetArray('duplicates').Get(0, Duplicate);
            Assert.AreEqual(IdText(), Duplicate.AsValue().AsText(), 'The same id.');
            Cleanup();
        end;
    end;

    /// <summary>Issue #50 AC27: after the replay there is still one Incoming Document.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC27_ReplayOneDocument()
    begin
        foreach Lcid in Languages() do begin
            ReceiveDocument('application/xml', InvoiceXml('Invoice'));
            Replay();
            Assert.AreEqual(1, Documents(), 'One Incoming Document.');
            Cleanup();
        end;
    end;

    /// <summary>Issue #50 AC28: receive plus replay make no changing call.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC28_ReplayOnlyReads()
    begin
        foreach Lcid in Languages() do begin
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
            RunApproved();
            Replay();
            Assert.AreEqual(0, Changes, 'No changing call.');
            Cleanup();
        end;
    end;

    /// <summary>Issue #50 AC33: an exposed 302 answer causes no retry and no follow-up request by the app.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC33_RedirectNotRetried()
    begin
        foreach Lcid in Languages() do begin
            RefusedDocument(302, 'text/html', '', 'text/html');
            Assert.AreEqual(1, DocReads, 'No retry and no follow-up.');
        end;
    end;

    /// <summary>Issue #50 AC34: a Retry-After above the limit gives the named refusal without another attempt.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC34_LongRetryAfterRefused()
    var
        Serialized: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
            DocStatus := 503;
            DocRetryAfter := '61';
            DocType := 'text/html';
            Serialized := RunRefused();
            AssertNamed(Serialized, 503, 'text/html');
            Assert.AreEqual(1, DocReads, 'One attempt.');
            Cleanup();
        end;
    end;

    /// <summary>Issue #50 AC35: a refused answer without a content type is reported as unknown.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC35_MissingTypeUnknown()
    begin
        foreach Lcid in Languages() do begin
            RefusedDocument(400, '', '{}', UnknownWord());
            RefusedDocument(200, '', '{}', UnknownWord());
        end;
    end;

    /// <summary>#54 AC1: a receive run creates the Incoming Document and, apart from the token request, makes only reading calls.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_54_AC1_ReceiveOnlyReads()
    var
        Response: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
            HasAttachment := true;
            Response := RunApproved();
            Assert.AreEqual(1, Response.GetArray('imported').Count(), 'One imported.');
            Assert.AreEqual(1, Documents(), 'One Incoming Document.');
            AssertReceivedClaim();
            AssertOnlyReads();
            Assert.IsFalse(Response.Contains('pendingAcknowledgments') or Response.Contains('openAcknowledgments'), 'Removed answer fields.');
            Assert.AreEqual(OpenDocumentsStep(), Response.GetText('nextStep'), 'Next step.');
            AssertDeclared(Response);
            Cleanup();
        end;
    end;

    /// <summary>#54 AC2: two overlapping windows return the same invoice: one Incoming Document, one claim, only reading calls.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_54_AC2_OverlapOneDocument()
    var
        Response: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
            RunApproved();
            Clear(Request);
            Request.Add('connectionCode', ConnectionCode);
            Clear(CallLog);
            Response := RunApproved();
            Assert.AreEqual('2026-12-01T23:59:00Z', Response.GetText('from'), 'The second window overlaps the first.');
            Assert.AreEqual(0, Response.GetArray('imported').Count(), 'Nothing new.');
            Assert.AreEqual(1, Response.GetArray('duplicates').Count(), 'The same invoice is a duplicate.');
            Assert.AreEqual(1, Documents(), 'One Incoming Document.');
            AssertReceivedClaim();
            AssertOnlyReads();
            Cleanup();
        end;
    end;

    /// <summary>Repeating a completed approval makes zero HTTP calls and lists what it imported.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_54_CompletedReplayNoHttp()
    var
        Response: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
            PrepareAndApprove();
            Success(Dispatch(Request));
            Calls := 0;
            Response := Dispatch(Request);
            Success(Response);
            Assert.AreEqual('Completed', Response.GetText('state'), 'Completed.');
            Assert.AreEqual(0, Calls, 'A completed approval makes zero HTTP calls.');
            Assert.AreEqual(1, Response.GetArray('imported').Count(), 'The imported row is listed.');
            Assert.AreEqual(OpenDocumentsStep(), Response.GetText('nextStep'), 'Next step.');
            Cleanup();
        end;
    end;

    /// <summary>The claim keeps the approval that imported it when a later approval sees the same invoice.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_54_ClaimKeepsApproval()
    var
        Exchange: Record "Maventa Exchange Entry ori";
        First: Guid;
    begin
        Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
        RunApproved();
        Exchange.SetRange("Connection Code", ConnectionCode);
        Exchange.FindFirst();
        First := Exchange."Approval Id";
        Replay();
        Exchange.FindFirst();
        Assert.AreEqual(First, Exchange."Approval Id", 'Still owned by the first approval.');
        Assert.AreEqual(1, Claims(), 'One claim.');
        Cleanup();
    end;

    /// <summary>A role without the receive capability is refused without HTTP, also for a completed approval.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_54_NoReceiveCapabilityRefused()
    begin
        foreach Lcid in Languages() do begin
            Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
            PrepareAndApprove();
            Success(Dispatch(Request));
            Calls := 0;
            SetRole('BIFROST MAVRead ori');
            Refused(Request);
            Assert.AreEqual(0, Calls, 'Zero HTTP.');
            SetRole('MAV Receive ori');
            Cleanup();
        end;
    end;

    local procedure AssertOnlyReads()
    var
        Entry: Text;
        TokenRequests: Integer;
    begin
        foreach Entry in CallLog do
            if Entry.StartsWith('POST ') and Entry.EndsWith('/oauth2/token') then
                TokenRequests += 1
            else
                Assert.IsTrue(Entry.StartsWith('GET '), Entry);
        Assert.IsTrue(CallLog.Count() > TokenRequests, 'Maventa was read.');
    end;

    /// <summary>Every field of the answer is declared in the response contract.</summary>
    local procedure AssertDeclared(Response: JsonObject)
    var
        Impl: Codeunit "Mav Inv Receive Impl ori";
        ContractObject: JsonObject;
        Contract: Text;
        FieldName: Text;
    begin
        Impl.GetResponse(ContractObject);
        ContractObject.WriteTo(Contract);
        foreach FieldName in Response.Keys() do
            Assert.IsTrue(Contract.Contains('"name":"' + FieldName + '"'), FieldName);
    end;

    local procedure AssertReceivedClaim()
    var
        Exchange: Record "Maventa Exchange Entry ori";
    begin
        Assert.AreEqual(1, Claims(), 'One claim.');
        Exchange.SetRange("Provider Document Id", InvoiceId);
        Exchange.SetRange(Direction, 'RECEIVED');
        Exchange.FindFirst();
        Assert.AreEqual(Exchange.State::Received, Exchange.State, 'Received.');
    end;

    local procedure OpenDocumentsStep(): Text
    begin
        if Lcid = 1039 then
            exit('Opnaðu innkomin skjöl til að vinna úr innfluttum skjölum.');
        exit('Open the Incoming Documents to process the imported documents.');
    end;

    local procedure ReceiveDocument(Type: Text; Body: Text)
    begin
        Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
        DocType := Type;
        DocBody := Body;
        RunApproved();
    end;

    local procedure Replay(): JsonObject
    var
        Ids: JsonArray;
    begin
        Clear(Request);
        Request.Add('connectionCode', ConnectionCode);
        Ids.Add(IdText());
        Request.Add('invoiceIds', Ids);
        exit(RunApproved());
    end;

    local procedure RunRefused() Serialized: Text
    var
        Response: JsonObject;
    begin
        PrepareAndApprove();
        Response := Dispatch(Request);
        Response.WriteTo(Serialized);
        Assert.AreEqual('Error', Response.GetText('status'), Serialized);
    end;

    local procedure RefusedDocumentText(Status: Integer; Type: Text; Body: Text): Text
    begin
        Initialize(Enum::"Maventa Receive Owner ori"::Maventa);
        DocStatus := Status;
        DocType := Type;
        DocBody := Body;
        exit(RunRefused());
    end;

    local procedure RefusedDocument(Status: Integer; Type: Text; Body: Text; ReportedType: Text)
    begin
        AssertNamed(RefusedDocumentText(Status, Type, Body), Status, ReportedType);
        Assert.AreEqual(0, Documents(), 'No Incoming Document.');
        Assert.AreEqual(0, Claims(), 'No exchange entry.');
        Assert.AreEqual(0, Changes, 'No changing call.');
        Cleanup();
    end;

    local procedure AssertNamed(Serialized: Text; Status: Integer; ReportedType: Text)
    begin
        Assert.IsTrue(Serialized.Contains(IdText()), Serialized);
        Assert.IsTrue(Serialized.Contains('HTTP ' + Format(Status) + ', '), Serialized);
        Assert.IsTrue(Serialized.Contains(' ' + ReportedType + ')'), Serialized);
    end;

    local procedure UnknownWord(): Text
    begin
        if Lcid = 1039 then
            exit('óþekkt');
        exit('unknown');
    end;

    local procedure Statuses() Values: List of [Integer]
    begin
        Values.Add(200);
        Values.Add(400);
    end;

    local procedure IdText(): Text
    begin
        exit(LowerCase(Format(InvoiceId, 0, 4)));
    end;

    local procedure InvoiceXml(Root: Text): Text
    begin
        exit('<?xml version="1.0" encoding="UTF-8"?><' + Root + ' xmlns="urn:test"><ID>X-M4</ID><Note>Ár prófun</Note></' + Root + '>');
    end;

    local procedure AttachmentBody(): Text
    begin
        exit('%PDF-1.4 X-M4 bilag');
    end;

    local procedure AttachmentRows() Rows: JsonArray
    var
        Row: JsonObject;
    begin
        Row.ReadFrom('{"id":"X-FILE","filename":"bilag.pdf","mimetype":"application/pdf","type":"ATTACHMENT","href":"https://untrusted.invalid/secret"}');
        Rows.Add(Row);
    end;

    local procedure FindAttachment(var Attachment: Record "Incoming Document Attachment"; Main: Boolean)
    var
        IncomingDocument: Record "Incoming Document";
    begin
        IncomingDocument.SetRange("Maventa Document Id ori", InvoiceId);
        IncomingDocument.FindFirst();
        Attachment.SetRange("Incoming Document Entry No.", IncomingDocument."Entry No.");
        Attachment.SetRange("Main Attachment", Main);
        Attachment.FindFirst();
    end;

    local procedure HashOfAttachment(var Attachment: Record "Incoming Document Attachment"): Text
    var
        Crypto: Codeunit "Cryptography Management";
        Algorithm: Option MD5,SHA1,SHA256,SHA384,SHA512;
        Input: InStream;
    begin
        Attachment.CalcFields(Content);
        Attachment.Content.CreateInStream(Input);
        exit(Crypto.GenerateHash(Input, Algorithm::SHA256));
    end;

    local procedure HashOfText(Value: Text): Text
    var
        Blob: Codeunit "Temp Blob";
        Crypto: Codeunit "Cryptography Management";
        Algorithm: Option MD5,SHA1,SHA256,SHA384,SHA512;
        Input: InStream;
        Output: OutStream;
    begin
        Blob.CreateOutStream(Output, TextEncoding::UTF8);
        Output.WriteText(Value);
        Blob.CreateInStream(Input);
        exit(Crypto.GenerateHash(Input, Algorithm::SHA256));
    end;

    local procedure ByteLength(Value: Text): Integer
    var
        Blob: Codeunit "Temp Blob";
        Output: OutStream;
    begin
        Blob.CreateOutStream(Output, TextEncoding::UTF8);
        Output.WriteText(Value);
        exit(Blob.Length());
    end;

    local procedure SetMaxFileBytes(Value: Integer)
    var
        Setup: Record "Maventa Setup ori";
    begin
        PermissionsMock.Stop();
        Setup.Get(ConnectionCode);
        Setup."Max File Bytes" := Value;
        Setup.Modify();
        Commit();
        PermissionsMock.Start();
        SetRole('MAV Receive ori');
    end;

    local procedure Languages() Values: List of [Integer]
    begin
        Values.Add(1033);
        Values.Add(1039);
    end;

    local procedure Initialize(Owner: Enum "Maventa Receive Owner ori")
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
        Setup.Modify(true);
        Commit();
        PermissionsMock.Start();
        SetRole('MAV Receive ori');
        Clear(Request);
        Request.Add('connectionCode', ConnectionCode);
        Window();
        Calls := 0;
        Changes := 0;
        Clear(CallLog);
        ListRows := 1;
        ListPages := 0;
        HasAttachment := false;
        DocStatus := 200;
        DocBody := InvoiceXml('Invoice');
        DocType := 'application/xml';
        DocRetryAfter := '0';
        DocUrl := '';
        DocReads := 0;
        NoReceivedAt := false;
        FileGets := 0;
        SecondCode := '';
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
        AssertDeclared(Response);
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
    local procedure MockSend(Method: Text; Url: Text; PublicBodyPart: Text; HasToken: Boolean; var Sent: Boolean; var StatusCode: Integer; var Body: Text; var RetryAfter: Text; var ContentType: Text; var Handled: Boolean)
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
        CallLog.Add(Method + ' ' + Url);
        StatusCode := 200;
        RetryAfter := '0';
        if Url.EndsWith('/oauth2/token') then begin
            Unexpected := Unexpected or (Method <> 'POST') or not PublicBodyPart.Contains('scope=invoice:receive+invoice:send');
            Body := '{"access_token":"bift-m4-token","token_type":"bearer","expires_in":3600}';
            exit;
        end;
        Unexpected := Unexpected or not Url.StartsWith('https://ax-stage.maventa.com/v1/invoices') or not HasToken;
        if Method <> 'GET' then
            Changes += 1;
        Unexpected := Unexpected or (Method <> 'GET');
        if Url.Contains('/actions?') then begin
            Unexpected := Unexpected or Url.Contains('type[]=');
            Body := '[{"type":"RECEIVED","channel":"EINVOICE","key":"action_incoming_receive","happened_at":"2026-12-01T00:00:00Z"}]';
            exit;
        end;
        if Url.Contains('return_format') then begin
            DocReads += 1;
            DocUrl := Url;
            StatusCode := DocStatus;
            Body := DocBody;
            ContentType := DocType;
            RetryAfter := DocRetryAfter;
            exit;
        end;
        if Url.Contains('/files/') then begin
            FileGets += 1;
            Unexpected := Unexpected or not Url.EndsWith('/files/X-FILE');
            Body := AttachmentBody();
            exit;
        end;
        Invoice.ReadFrom('{"number":"X-M4","status":"PENDING","received_at":"2026-12-01T00:00:00Z","created_at":"2026-12-01T00:00:00Z","date":"2026-12-01","date_due":"2026-12-31","sum":123.45,"sum_tax":23.45,"currency":"EUR","files":[]}');
        if HasAttachment then
            Invoice.Replace('files', AttachmentRows());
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
