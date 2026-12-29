namespace Origo.Bifrost.Maventa.Test;

using Origo.Bifrost;
using Origo.Bifrost.Maventa;
using System.Security.Encryption;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;
using System.Utilities;

/// <summary>Issue #20 M3b: bilingual public dispatch, bounded reads, exact files and durable person-approved reroute.</summary>
codeunit 99608 "Mav M3b Tests ori"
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
        StagingId: Guid;
        Lcid: Integer;
        Calls: Integer;
        DocumentReads: Integer;
        Reads: Integer;
        Writes: Integer;
        RefusalBody: Text;
        WriteStatus: Integer;
        ReadStatus: Integer;
        DeliveredStatus: Integer;
        RetryRemaining: Integer;
        ClockOffset: Integer;
        ListCount: Integer;
        WrongParent: Boolean;
        MissingFile: Boolean;
        InvalidAnswer: Boolean;
        InvalidActions: Boolean;
        FailPostWriteRead: Boolean;
        EmptyActions: Boolean;
        ProviderState: Text;
        UnavailableDocument: Boolean;
        Bound: Boolean;
        UiFixture: Boolean;
        ConfirmAnswer: Boolean;
        Unexpected: Boolean;
        Mode: Text;
        LastPath: Text;
        LastWritePath: Text;
        FileBody: Text;
        Request: JsonObject;

    /// <summary>AC01: detail, actions and optional document are projected without raw URLs or messages.</summary>
    [Test]
    procedure Scenario_AC01_DetailActionsDelivered()
    var
        Response: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize('Get');
            Request.Add('includeDeliveredDocument', true);
            Response := Dispatch('Get', Request, false);
            Success(Response);
            Assert.AreEqual(3, Reads, 'Detail, actions and delivered document.');
            Assert.AreEqual(4, Calls, 'One scoped token and three GETs.');
            Assert.AreEqual(LowerCase(Format(InvoiceId, 0, 4)), Response.GetObject('invoice').GetText('id'), 'Exact parent.');
            Assert.AreEqual(1, Response.GetArray('actions').Count(), 'One action.');
            Assert.IsTrue(Response.GetObject('deliveredDocument').GetBoolean('available'), 'Document available.');
            Assert.AreEqual('application/xml', Response.GetObject('deliveredDocument').GetText('mimeType'), 'Typed metadata.');
            Cleanup();
        end;
    end;

    /// <summary>Issue #50 AC29: Get on a received invoice without listed files still returns an empty files array.</summary>
    [Test]
    procedure Scenario_AC29_GetFilesUnchanged()
    var
        Response: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize('Get');
            MissingFile := true;
            Response := Dispatch('Get', Request, false);
            Success(Response);
            Assert.AreEqual(0, Response.GetArray('files').Count(), 'No listed files.');
            Cleanup();
        end;
    end;

    /// <summary>Issue #50 AC30: Get never asks for the invoice document.</summary>
    [Test]
    procedure Scenario_AC30_GetNoDocumentRead()
    begin
        foreach Lcid in Languages() do begin
            Initialize('Get');
            MissingFile := true;
            Success(Dispatch('Get', Request, false));
            Assert.AreEqual(2, Reads, 'Detail and actions only.');
            Assert.AreEqual(0, DocumentReads, 'No return_format request.');
            Cleanup();
        end;
    end;

    /// <summary>AC01: only no_delivered_document is absence; access denial and a mismatched parent are refused.</summary>
    [Test]
    procedure Scenario_AC01_DocumentAbsenceAndParentRefusal()
    var
        Response: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize('Get');
            Request.Add('includeDeliveredDocument', true);
            DeliveredStatus := 404;
            UnavailableDocument := true;
            Response := Dispatch('Get', Request, false);
            Success(Response);
            Assert.IsFalse(Response.GetObject('deliveredDocument').GetBoolean('available'), 'No delivered document is not failed send.');
            UnavailableDocument := false;
            Refused('Get', Request);
            Assert.AreEqual(6, Reads, '404 was not retried.');
            WrongParent := true;
            Refused('Get', Request);
            Assert.AreEqual(7, Reads, 'Foreign parent stops before actions.');
            Cleanup();
        end;
    end;

    /// <summary>AC01: file bytes, Unicode, byte count, metadata and SHA256 survive owner-scoped staging.</summary>
    [Test]
    procedure Scenario_AC01_FileBytesAndHash()
    var
        Staging: Codeunit "Blob Staging ori";
        Blob: Codeunit "Temp Blob";
        Crypto: Codeunit "Cryptography Management";
        Algorithm: Option MD5,SHA1,SHA256,SHA384,SHA512;
        Input: InStream;
        Response: JsonObject;
        Content: Text;
        Hash: Text;
        Mime: Text;
        Name: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize('File');
            Response := Dispatch('File', Request, false);
            Success(Response);
            Assert.AreEqual(2, Reads, 'Parent metadata before file bytes.');
            Evaluate(StagingId, Response.GetText('stagingId'));
            Staging.Take(StagingId, Blob, Mime, Name);
            Blob.CreateInStream(Input);
            Hash := LowerCase(Crypto.GenerateHash(Input, Algorithm::SHA256));
            Assert.AreEqual(Hash, Response.GetText('sha256'), 'Hash of staged binary bytes.');
            Assert.AreEqual(Blob.Length(), Response.GetInteger('byteSize'), 'Exact byte size.');
            Blob.CreateInStream(Input, TextEncoding::UTF8);
            Input.ReadText(Content);
            Assert.AreEqual(FileBody, Content, 'Original UTF8 content.');
            Assert.AreEqual('invoice.xml', Name, 'File name.');
            Assert.AreEqual('application/xml', Mime, 'MIME type.');
            Clear(StagingId);
            Cleanup();
        end;
    end;

    /// <summary>AC01: a foreign file never triggers content retrieval; file sizes are bounded.</summary>
    [Test]
    procedure Scenario_AC01_FileOwnershipAndSize()
    var
        Setup: Record "Maventa Setup ori";
    begin
        foreach Lcid in Languages() do begin
            Initialize('File');
            MissingFile := true;
            Refused('File', Request);
            Assert.AreEqual(1, Reads, 'No file HTTP for an unlisted file.');
            MissingFile := false;
            PermissionsMock.Stop();
            Setup.Get(ConnectionCode);
            Setup."Max File Bytes" := 1;
            Setup.Modify();
            Commit();
            PermissionsMock.Start();
            SetRole('BIFROST MAVRead ori');
            Refused('File', Request);
            Assert.AreEqual(3, Reads, 'Metadata and one oversized download; no retry.');
            Cleanup();
        end;
    end;

    /// <summary>AC02: full repeated pages preserve duplicate rows and exact immutable window continuation.</summary>
    [Test]
    procedure Scenario_AC02_ImmutableWindowPagination()
    var
        Response: JsonObject;
        First: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize('List');
            Request.Add('pageSize', 2);
            ListCount := 2;
            Response := Dispatch('List', Request, false);
            Success(Response);
            Assert.AreEqual(2, Response.GetArray('invoices').Count(), 'Duplicate boundary rows are not lost.');
            Assert.AreEqual(2, Response.GetInteger('nextPage'), 'Full page continuation.');
            First := LastPath;
            Response := Dispatch('List', Request, false);
            Success(Response);
            Assert.AreEqual(First, LastPath, 'Repeated page uses identical window and filters.');
            Request.Add('page', 2);
            ListCount := 1;
            Response := Dispatch('List', Request, false);
            Success(Response);
            Assert.IsFalse(Response.Contains('nextPage'), 'Partial page ends current window.');
            Assert.IsTrue(LastPath.Contains('received_at_start=2026-12-01T00%3A00%3A00Z'), 'UTC start preserved.');
            Assert.IsTrue(LastPath.Contains('page=2&per_page=2'), 'Exact bounded page.');
            Cleanup();
        end;
    end;

    /// <summary>AC02: empty and sent windows work; page and status boundaries are checked before HTTP.</summary>
    [Test]
    procedure Scenario_AC02_WindowAndFilterBoundaries()
    var
        Candidate: JsonObject;
        Response: JsonObject;
        Value: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize('List');
            foreach Value in InvalidPages() do begin
                Candidate := Request.Clone().AsObject();
                Candidate.Add('pageSize', Value);
                Refused('List', Candidate);
            end;
            Candidate := Request.Clone().AsObject();
            Candidate.Add('page', 0);
            Refused('List', Candidate);
            Candidate := Request.Clone().AsObject();
            Candidate.Replace('to', '2026-12-01T00:00:00Z');
            Refused('List', Candidate);
            Candidate.Replace('to', '2026-12-03T00:00:00+00:00');
            Refused('List', Candidate);
            Candidate := Request.Clone().AsObject();
            Candidate.Add('statuses', 'FAILED');
            Refused('List', Candidate);
            Candidate.ReadFrom('{"connectionCode":"' + ConnectionCode + '","direction":"SENT","from":"2026-12-01T00:00:00Z","to":"2026-12-02T00:00:00Z","statuses":["FAILED","FAILED"]}');
            Refused('List', Candidate);
            Assert.AreEqual(0, Calls, 'Invalid filters refuse before token acquisition.');
            Request.Replace('direction', 'SENT');
            Request.Add('pageSize', 100);
            ListCount := 0;
            Response := Dispatch('List', Request, false);
            Success(Response);
            Assert.AreEqual(0, Response.GetArray('invoices').Count(), 'Empty window.');
            Assert.IsTrue(LastPath.Contains('created_at_start='), 'Sent uses created window.');
            Assert.IsFalse(Response.Contains('nextPage'), 'No continuation for empty window.');
            Cleanup();
        end;
    end;

    /// <summary>AC01/02/03: each handler rejects missing and unknown fields with no HTTP.</summary>
    [Test]
    procedure Scenario_AllHandlers_InvalidInput()
    var
        Operation: Text;
        Candidate: JsonObject;
    begin
        foreach Lcid in Languages() do
            foreach Operation in Operations() do begin
                Initialize(Operation);
                Candidate := Request.Clone().AsObject();
                Candidate.Remove('connectionCode');
                Refused(Operation, Candidate);
                Candidate := Request.Clone().AsObject();
                Candidate.Add('access_token', 'X-UNTRUSTED');
                Refused(Operation, Candidate);
                if Operation <> 'List' then begin
                    Candidate := Request.Clone().AsObject();
                    Candidate.Replace('invoiceId', '00000000-0000-0000-0000-000000000000');
                    Refused(Operation, Candidate);
                end;
                Assert.AreEqual(0, Calls, 'Invalid inputs never acquire a token.');
                Cleanup();
            end;
    end;

    /// <summary>AC03: all routes require a real person approval, refresh metadata/actions then write once.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC03_AllRoutesApprovedOnce()
    var
        Route: Text;
        Response: JsonObject;
        Before: Integer;
    begin
        foreach Lcid in Languages() do
            foreach Route in Routes() do begin
                Initialize('Reroute');
                SetRoute(Route);
                ApproveRequest();
                Response := Dispatch('Reroute', Request, false);
                Success(Response);
                Assert.AreEqual('PENDING', Response.GetText('state'), 'Fresh provider status after reroute.');
                Assert.AreEqual('Completed', Response.GetText('outcome'), 'Durable approval completed.');
                Assert.AreEqual('action_delivered', Response.GetText('actionId'), 'Newest action selected by timestamp.');
                Assert.AreEqual(1, Writes, 'Exactly one PUT.');
                Assert.AreEqual(4, Reads, 'Fresh detail and actions before and after write.');
                Assert.IsTrue(LastWritePath.EndsWith('/reroute/' + Route), 'Exact route path.');
                Before := Calls;
                Response := Dispatch('Reroute', Request, false);
                Success(Response);
                Assert.AreEqual('PENDING', Response.GetText('state'), 'Replay retained provider status.');
                Assert.AreEqual('action_delivered', Response.GetText('actionId'), 'Replay retained newest action.');
                Assert.AreEqual(Before, Calls, 'Completed replay has no HTTP.');
                Cleanup();
            end;
    end;

    /// <summary>AC03: uncertain timeout never repeats a PUT; reconciliation reads remain bounded.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC03_TimeoutNoRepeat()
    var
        Response: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize('Reroute');
            ApproveRequest();
            WriteStatus := 0;
            Response := Dispatch('Reroute', Request, false);
            Success(Response);
            Assert.AreEqual('Unknown', Response.GetText('state'), 'Timeout stays Unknown.');
            Assert.AreEqual(1, Writes, 'No adapter retry.');
            Response := Dispatch('Reroute', Request, false);
            Success(Response);
            Assert.AreEqual('Unknown', Response.GetText('state'), 'Successful reads do not prove reroute.');
            Assert.AreEqual(1, Writes, 'No automatic alternate or same route.');
            Assert.AreEqual(4, Reads, 'Replay reconciles detail and actions.');
            Cleanup();
        end;
    end;

    /// <summary>AC03: mismatched, expired and refused approval cannot write or obtain a token.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC03_ApprovalBindingAndExpiry()
    var
        Candidate: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize('Reroute');
            ApproveRequest();
            Candidate := Request.Clone().AsObject();
            Candidate.Replace('electronicAddress', 'X-CHANGED');
            Refused('Reroute', Candidate);
            Candidate := Request.Clone().AsObject();
            Candidate.Replace('approvalId', Format(CreateGuid(), 0, 4));
            Refused('Reroute', Candidate);
            ClockOffset := 1000000;
            Refused('Reroute', Request);
            Assert.AreEqual(0, Calls, 'Binding and expiry refuse before HTTP.');
            Cleanup();
        end;
    end;

    /// <summary>AC03: route fields are exclusive, required and typed; Omit Commit refuses before approval creation.</summary>
    [Test]
    procedure Scenario_AC03_RouteRefusalsAndOmitCommit()
    var
        Approval: Record "Maventa Approval ori";
        Candidate: JsonObject;
        Response: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize('Reroute');
            Candidate := Request.Clone().AsObject();
            Candidate.Add('email', 'x@example.invalid');
            Refused('Reroute', Candidate);
            Candidate := Request.Clone().AsObject();
            Candidate.Remove('operator');
            Refused('Reroute', Candidate);
            Candidate := Request.Clone().AsObject();
            Candidate.Replace('route', 'unknown');
            Refused('Reroute', Candidate);
            Response := Dispatch('Reroute', Request, true);
            Assert.AreEqual('Error', Response.GetText('status'), 'Omit Commit is refused.');
            Approval.SetRange("Connection Code", ConnectionCode);
            Assert.IsTrue(Approval.IsEmpty(), 'No approval created for refused inputs.');
            Assert.AreEqual(0, Calls, 'No HTTP.');
            Cleanup();
        end;
    end;

    /// <summary>AC01/02: reads retry only transient failures and never retry 404 or malformed bodies.</summary>
    [Test]
    procedure Scenario_AC02_ReadRetriesAndRefusal()
    var
        Response: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize('List');
            RetryRemaining := 2;
            Response := Dispatch('List', Request, false);
            Success(Response);
            Assert.AreEqual(3, Reads, 'Two 429 then success.');
            ReadStatus := 404;
            Refused('List', Request);
            Assert.AreEqual(4, Reads, '404 is not retried.');
            ReadStatus := 200;
            InvalidAnswer := true;
            Refused('List', Request);
            Assert.AreEqual(5, Reads, 'Malformed JSON is not retried.');
            Cleanup();
        end;
    end;

    /// <summary>AC01/03: missing real capabilities deny all handlers, read-only role cannot reroute.</summary>
    [Test]
    procedure Scenario_AllHandlers_PermissionBoundary()
    var
        Operation: Text;
    begin
        foreach Lcid in Languages() do
            foreach Operation in Operations() do begin
                Initialize(Operation);
                SetRole('BIFROST MAV ori');
                Refused(Operation, Request);
                Assert.AreEqual(0, Calls, 'No capability means no HTTP.');
                if Operation = 'Reroute' then begin
                    SetRole('BIFROST MAVRead ori');
                    Refused(Operation, Request);
                    Assert.AreEqual(0, Calls, 'Read capability cannot reroute.');
                end;
                Cleanup();
            end;
    end;

    /// <summary>All new parameter types, empty values, limits and incompatible combinations refuse before HTTP.</summary>
    [Test]
    procedure Scenario_AllParameters_BoundaryRefusals()
    var
        Candidate: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize('List');
            CheckInvalidValues('List', 'connectionCode', '["",null,1," X","XXXXXXXXXXXXXXXXXXXXX"]');
            CheckInvalidValues('List', 'direction', '["",null,"sent","OTHER",false]');
            CheckInvalidValues('List', 'from', '["",null,"invalid","2026-12-01","2026-12-01T00:00:00+00:00"]');
            CheckInvalidValues('List', 'to', '["",null,"2026-11-01T00:00:00Z","2026-12-01T00:00:00Z"]');
            CheckInvalidValues('List', 'page', '[0,-1,1.5,"1",null,2147483648]');
            CheckInvalidValues('List', 'pageSize', '[0,-1,101,1.5,"1",null]');
            CheckInvalidValues('List', 'statuses', '[null,{},"FAILED",[""],[1],["UNKNOWN"],["PENDING","PENDING"],["PENDING","FAILED","DELIVERED","FAILED"]]');
            Assert.AreEqual(0, Calls, 'List validation is local.');
            Cleanup();
            Initialize('Get');
            CheckInvalidValues('Get', 'invoiceId', '["",null,1,"not-a-uuid"]');
            CheckInvalidValues('Get', 'includeDeliveredDocument', '[null,0,"true",[],{}]');
            Assert.AreEqual(0, Calls, 'Get validation is local.');
            Cleanup();
            Initialize('File');
            CheckInvalidValues('File', 'fileId', '["",null,1,"../X-FILE","X/F","X?F","https://untrusted.invalid"]');
            Candidate := Request.Clone().AsObject();
            Candidate.Replace('fileId', PadStr('X', 251, 'X'));
            Refused('File', Candidate);
            Assert.AreEqual(0, Calls, 'File validation is local.');
            Cleanup();
            Initialize('Reroute');
            CheckInvalidValues('Reroute', 'route', '["",null,"EINVOICE","unknown",1]');
            CheckInvalidValues('Reroute', 'electronicAddress', '["",null,1," X"]');
            CheckInvalidValues('Reroute', 'operator', '["",null,1]');
            CheckInvalidValues('Reroute', 'approvalId', '["",null,1,"00000000-0000-0000-0000-000000000000"]');
            Candidate := Request.Clone().AsObject();
            Candidate.Replace('electronicAddress', PadStr('X', 251, 'X'));
            Refused('Reroute', Candidate);
            SetRoute('email');
            CheckInvalidValues('Reroute', 'email', '["",null,1,"invalid","x@","@example.invalid","x@@example.invalid","x y@example.invalid"]');
            Candidate := Request.Clone().AsObject();
            Candidate.Replace('email', PadStr('X', 255, 'X'));
            Refused('Reroute', Candidate);
            SetRoute('print');
            CheckInvalidValues('Reroute', 'printRecipient', '[null,{},"x",{"name":"X"},{"name":"X","address1":"X","postCode":"1","postOffice":"X","country":"ZZ"},{"name":"X","address1":"X","postCode":"1","postOffice":"X","country":"IS","secret":"x"}]');
            Assert.AreEqual(0, Calls, 'Reroute validation is local.');
            Cleanup();
        end;
    end;

    /// <summary>Valid minimum/maximum pages, all statuses and empty status arrays retain the public contract.</summary>
    [Test]
    procedure Scenario_AC02_ValidPageBoundaries()
    var
        Response: JsonObject;
        Values: JsonArray;
    begin
        foreach Lcid in Languages() do begin
            Initialize('List');
            Request.Add('pageSize', 1);
            Values.ReadFrom('[]');
            Request.Add('statuses', Values);
            Response := Dispatch('List', Request, false);
            Success(Response);
            Assert.AreEqual(2, Response.GetInteger('nextPage'), 'Minimum full page continues.');
            Values.ReadFrom('["FAILED","PENDING","DELIVERED"]');
            Request.Replace('statuses', Values);
            Request.Replace('pageSize', 100);
            Request.Add('page', 999999998);
            ListCount := 100;
            Response := Dispatch('List', Request, false);
            Success(Response);
            Assert.AreEqual(999999999, Response.GetInteger('nextPage'), 'Boundary continuation does not overflow.');
            Assert.AreEqual(100, Response.GetArray('invoices').Count(), 'Maximum page retained.');
            Cleanup();
        end;
    end;

    /// <summary>Credential changes and a person declining the dialog never allow a provider write.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC03_CredentialsAndPersonRefusal()
    var
        Response: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize('Reroute');
            ConfirmAnswer := false;
            asserterror ApproveRequest();
            Response := Dispatch('Reroute', Request, false);
            Success(Response);
            Request.Add('approvalId', Response.GetText('approvalId'));
            Calls := 0;
            Refused('Reroute', Request);
            Assert.AreEqual(0, Calls, 'Declined person confirmation makes no HTTP.');
            Cleanup();
            Initialize('Reroute');
            ApproveRequest();
            PermissionsMock.Stop();
            Tokens.StoreKey(false, ConnectionCode, false, SecretText.SecretStrSubstNo('bift-m3b-replaced-key'));
            Commit();
            PermissionsMock.Start();
            SetRole('MAV Send ori');
            Response := Dispatch('Reroute', Request, false);
            Assert.AreEqual('Error', Response.GetText('status'), 'Credential revision invalidates approval.');
            Assert.AreEqual(0, Calls, 'No HTTP after key rotation.');
            Cleanup();
        end;
    end;

    /// <summary>Preparation replay is stable, changed routing cannot create another intent, consumed claims never write twice.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC03_DuplicateAndConcurrentClaim()
    var
        Approval: Record "Maventa Approval ori";
        Response: JsonObject;
        Other: JsonObject;
        Id: Guid;
    begin
        foreach Lcid in Languages() do begin
            Initialize('Reroute');
            Response := Dispatch('Reroute', Request, false);
            Success(Response);
            Evaluate(Id, Response.GetText('approvalId'));
            Response := Dispatch('Reroute', Request, false);
            Assert.AreEqual(LowerCase(Format(Id, 0, 4)), Response.GetText('approvalId'), 'One stable intent.');
            Other := Request.Clone().AsObject();
            Other.Replace('operator', 'X-DIFFERENT');
            Refused('Reroute', Other);
            ApproveRequest();
            PermissionsMock.Stop();
            Approval.Get(Id);
            Approval.State := Approval.State::Consumed;
            Approval."Claimed At" := CurrentDateTime();
            Approval.Modify();
            Commit();
            PermissionsMock.Start();
            SetRole('MAV Send ori');
            Response := Dispatch('Reroute', Request, false);
            Success(Response);
            Assert.AreEqual('Consumed', Response.GetText('state'), 'An active claim is preserved.');
            Assert.AreEqual(0, Calls, 'Concurrent claim does not reach token or provider.');
            Cleanup();
        end;
    end;

    /// <summary>Definitive write refusal stays Failed; transient write failures stay Unknown without retries.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC03_WriteStatusMatrix()
    var
        Response: JsonObject;
        Statuses: List of [Integer];
        Status: Integer;
    begin
        Statuses.Add(400);
        Statuses.Add(404);
        Statuses.Add(409);
        Statuses.Add(422);
        Statuses.Add(429);
        Statuses.Add(500);
        Statuses.Add(503);
        foreach Lcid in Languages() do
            foreach Status in Statuses do begin
                Initialize('Reroute');
                SetRoute('email');
                ApproveRequest();
                WriteStatus := Status;
                Response := Dispatch('Reroute', Request, false);
                Success(Response);
                if Status in [400, 404, 409, 422] then
                    Assert.AreEqual('Failed', Response.GetText('state'), 'Definitive refusal.')
                else
                    Assert.AreEqual('Unknown', Response.GetText('state'), 'Uncertain write.');
                Response := Dispatch('Reroute', Request, false);
                Success(Response);
                Assert.AreEqual(1, Writes, 'Write is never automatically repeated.');
                Cleanup();
            end;
    end;

    /// <summary>AC03: ownership requires the same connection, environment, company, direction and sent state before any HTTP.</summary>
    [Test]
    procedure Scenario_AC03_LocalOwnershipRefusal()
    var
        Exchange: Record "Maventa Exchange Entry ori";
        Approval: Record "Maventa Approval ori";
        CaseNo: Integer;
    begin
        foreach Lcid in Languages() do
            for CaseNo := 1 to 6 do begin
                Initialize('Reroute');
                PermissionsMock.Stop();
                Exchange.SetRange("Provider Document Id", InvoiceId);
                Exchange.FindFirst();
                case CaseNo of
                    1: Exchange."Connection Code" := 'X-OTHER';
                    2: Exchange.Environment := Exchange.Environment::Production;
                    3: Exchange."Provider Company Id" := CreateGuid();
                    4: Exchange.Direction := 'RECEIVED';
                    5: Exchange.State := Exchange.State::Unknown;
                end;
                if CaseNo = 6 then
                    Exchange.Delete()
                else
                    Exchange.Modify();
                Commit();
                PermissionsMock.Start();
                SetRole('MAV Send ori');
                Refused('Reroute', Request);
                Assert.AreEqual(0, Calls, 'Foreign or unsent invoice refuses before any HTTP.');
                Approval.SetRange("Connection Code", ConnectionCode);
                Assert.IsTrue(Approval.IsEmpty(), 'Ownership refusal creates no approval.');
                Cleanup();
            end;
    end;

    /// <summary>AC03: invalid status, identity or actions refuse before approval and zero PUTs in both locales.</summary>
    [Test]
    procedure Scenario_AC03_InvalidPreparationRead()
    var
        Approval: Record "Maventa Approval ori";
        CaseNo: Integer;
    begin
        foreach Lcid in Languages() do
            for CaseNo := 1 to 4 do begin
                Initialize('Reroute');
                case CaseNo of
                    1: InvalidAnswer := true;
                    2: ProviderState := 'NOT_A_STATUS';
                    3: WrongParent := true;
                    4: InvalidActions := true;
                end;
                Refused('Reroute', Request);
                Approval.SetRange("Connection Code", ConnectionCode);
                Assert.IsTrue(Approval.IsEmpty(), 'Unparseable or mismatching read creates no approval.');
                Assert.AreEqual(0, Writes, 'No PUT before approval.');
                if CaseNo = 4 then
                    Assert.AreEqual(2, Reads, 'Actions validated after detail.')
                else
                    Assert.AreEqual(1, Reads, 'Invalid detail stops before actions.');
                Cleanup();
            end;
    end;

    /// <summary>AC03: delivered invoices are not locally disallowed; the provider refusal is durable after exactly one PUT.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC03_DeliveredProviderRefusal()
    var
        Response: JsonObject;
        StatusCode: Integer;
        Before: Integer;
    begin
        foreach Lcid in Languages() do
            for StatusCode := 409 to 422 do
                if StatusCode in [409, 422] then begin
                    Initialize('Reroute');
                    ProviderState := 'DELIVERED';
                    ApproveRequest();
                    WriteStatus := StatusCode;
                    Response := Dispatch('Reroute', Request, false);
                    Success(Response);
                    Assert.AreEqual('Failed', Response.GetText('state'), 'Provider decides eligibility.');
                    Assert.AreEqual(StatusCode, Response.GetInteger('httpStatus'), 'Provider refusal code recorded.');
                    Assert.AreEqual(1, Writes, 'Exactly one PUT.');
                    Assert.AreEqual(2, Reads, 'Fresh detail/actions immediately before PUT.');
                    Before := Calls;
                    Response := Dispatch('Reroute', Request, false);
                    Assert.AreEqual('Failed', Response.GetText('state'), 'Refusal replay remains Failed.');
                    Assert.AreEqual(Before, Calls, 'Failed replay never calls provider.');
                    Cleanup();
                end;
    end;

    /// <summary>AC03: a failed read after an accepted PUT stays Unknown even after reconciliation, without a second PUT.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC03_PostWriteReadFailure()
    var
        Response: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize('Reroute');
            ApproveRequest();
            FailPostWriteRead := true;
            Response := Dispatch('Reroute', Request, false);
            Success(Response);
            Assert.AreEqual('Unknown', Response.GetText('state'), 'Failed read-back cannot claim completion.');
            Assert.AreEqual(3, Reads, 'Pre-write detail/actions and refused read-back.');
            FailPostWriteRead := false;
            Response := Dispatch('Reroute', Request, false);
            Assert.AreEqual('Unknown', Response.GetText('state'), 'Fresh reconciliation cannot prove the write.');
            Assert.AreEqual(1, Writes, 'Read-back failure never repeats PUT.');
            Cleanup();
        end;
    end;

    /// <summary>AC03: Pending is permitted, and an empty action history omits actionId without inventing one.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Scenario_AC03_PendingAndEmptyActions()
    var
        Response: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize('Reroute');
            ProviderState := 'PENDING';
            EmptyActions := true;
            ApproveRequest();
            Response := Dispatch('Reroute', Request, false);
            Success(Response);
            Assert.AreEqual('PENDING', Response.GetText('state'), 'Provider status is not a local eligibility list.');
            Assert.IsFalse(Response.Contains('actionId'), 'Empty history has no action key.');
            Assert.AreEqual(1, Writes, 'One approved PUT.');
            Cleanup();
        end;
    end;

    local procedure CheckInvalidValues(Operation: Text; FieldName: Text; JsonValues: Text)
    var
        Candidate: JsonObject;
        Values: JsonArray;
        Value: JsonToken;
    begin
        Values.ReadFrom(JsonValues);
        foreach Value in Values do begin
            Candidate := Request.Clone().AsObject();
            Candidate.Remove(FieldName);
            Candidate.Add(FieldName, Value);
            Refused(Operation, Candidate);
        end;
    end;

    /// <summary>All runtime contracts validate publicly and English help stays invariant across both locales.</summary>
    [Test]
    procedure Scenario_AllContracts_PublicHelp()
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContent: BigText;
        Operation: Text;
        TypeName: Text[250];
        ContentType: Text[100];
        Serialized: Text;
        MessageId: Guid;
        EmptyTask: Guid;
        ResponseTime: Duration;
        Response: JsonObject;
        Detail: JsonObject;
        Entry: JsonToken;
        Chapter: JsonObject;
        OriginalLanguage: Integer;
    begin
        OriginalLanguage := GlobalLanguage();
        foreach Lcid in Languages() do
            foreach Operation in Operations() do begin
                Initialize(Operation);
                GlobalLanguage(Lcid);
                TypeName := 'Maventa.Invoice.' + Operation;
                if Operation = 'List' then
                    TypeName := 'Maventa.Invoices.List';
                Clear(RequestContent);
                Clear(ResponseContent);
                RequestContent.AddText('{"detail":"full"}');
                Dispatcher.EnqueueAndProcess(Enum::"Message Type ori"::"Help.Implementation.Get", Enum::"Message Version ori"::"1.0",
                    TypeName, 'X-M3B-HELP', 'text/json', RequestContent, EmptyTask, Lcid, MessageId, ResponseContent, ContentType, ResponseTime);
                ResponseContent.GetSubText(Serialized, 1);
                Response.ReadFrom(Serialized);
                Success(Response);
                Response.GetArray('result').Get(0, Entry);
                Detail := Entry.AsObject();
                Detail.GetArray('parameters').Get(0, Entry);
                Chapter := Entry.AsObject();
                Assert.AreEqual('Enabled current-company customer connection, 1-20 characters.', Chapter.GetText('description'), 'English chapter in both languages.');
                Assert.AreEqual(0, Calls, 'Help has no provider calls.');
                Cleanup();
            end;
        GlobalLanguage(OriginalLanguage);
    end;

    /// <summary>Creates a synthetic pending reroute for MCP and Web Client evidence using mocked reads only.</summary>
    [Test]
    procedure UI_SeedFixture()
    var
        Response: JsonObject;
    begin
        UiFixture := true;
        Lcid := 1033;
        Initialize('Reroute');
        Response := Dispatch('Reroute', Request, false);
        Success(Response);
        Assert.AreEqual(3, Calls, 'UI fixture uses mocked token and two reads.');
        Assert.AreEqual(0, Writes, 'UI fixture never writes to a provider.');
        Commit();
        UiFixture := false;
    end;

    /// <summary>Removes exactly this suite's synthetic UI fixture.</summary>
    [Test]
    procedure UI_CleanupFixture()
    var
        Setup: Record "Maventa Setup ori";
        Approval: Record "Maventa Approval ori";
        Exchange: Record "Maventa Exchange Entry ori";
    begin
        PermissionsMock.Stop();
        Approval.SetRange("Connection Code", 'X-M3B-UI');
        Approval.DeleteAll();
        Exchange.SetRange("Connection Code", 'X-M3B-UI');
        Exchange.DeleteAll();
        if Setup.Get('X-M3B-UI') then
            Setup.Delete(true);
        Commit();
        PermissionsMock.Start();
    end;

    local procedure Languages() Values: List of [Integer]
    begin
        Values.Add(1033);
        Values.Add(1039);
    end;

    local procedure Operations() Values: List of [Text]
    begin
        Values.Add('List');
        Values.Add('Get');
        Values.Add('File');
        Values.Add('Reroute');
    end;

    local procedure Routes() Values: List of [Text]
    begin
        Values.Add('einvoice');
        Values.Add('email');
        Values.Add('print');
    end;

    local procedure InvalidPages() Values: List of [Integer]
    begin
        Values.Add(0);
        Values.Add(101);
        Values.Add(-1);
    end;

    /// <summary>Issue 37 AC1/2: reroute passes its refused response to one shared sanitizer and persists the result.</summary>
    [Test]
    [HandlerFunctions('ConfirmPerson')]
    procedure Refusal_StatusReasonReplay()
    var
        Approval: Record "Maventa Approval ori";
        Response: JsonObject;
        Status: Integer;
        Before: Integer;
    begin
        foreach Lcid in Languages() do
            foreach Status in RefusalStatuses() do begin
                Initialize('Reroute');
                SetRoute('email');
                ApproveRequest();
                WriteStatus := Status;
                RefusalBody := '{"code":"invalid_request","message":"email is invalid ' + Request.GetText('email') + ' bift-m3b-access-token 1234-5678 00000000-0000-0000-0000-000000000111","details":["email ' + Request.GetText('email') + ' is wrong","recipient_address1 is missing for 410101-2345 bift-m3b-access-token"]}';
                Response := Dispatch('Reroute', Request, false);
                Success(Response);
                Assert.AreEqual(Status, Response.GetInteger('httpStatus'), 'Recorded status.');
                Assert.IsTrue(Response.GetText('reason').Contains('email is invalid'), 'Readable reason.');
                Assert.IsFalse(Response.GetText('reason').Contains('@') or Response.GetText('reason').Contains('bift-m3b-access-token') or Response.GetText('reason').Contains('1234'), 'No submitted value or pattern.');
                Assert.IsTrue(Response.GetText('reason').Contains('; email *** is wrong; recipient_address1 is missing for ******'), 'Both details texts, cleaned: ' + Response.GetText('reason'));
                Assert.IsFalse(Response.GetText('reason').Contains('410101'), 'No registration number.');
                Approval.SetRange("Connection Code", ConnectionCode);
                Approval.SetRange(Operation, 'Maventa.Invoice.Reroute');
                Approval.FindFirst();
                Assert.AreEqual(Response.GetText('reason'), Approval."Refusal Reason", 'Same sanitized reason stored.');
                Before := Calls;
                Response := Dispatch('Reroute', Request, false);
                Assert.AreEqual(Before, Calls, 'No repeated PUT.');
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

    local procedure Initialize(Operation: Text)
    var
        Setup: Record "Maventa Setup ori";
        Exchange: Record "Maventa Exchange Entry ori";
    begin
        if not Bound then
            Bound := BindSubscription(this);
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Permission mocking must be active.');
        PermissionsMock.Stop();
        if UiFixture then begin
            ConnectionCode := 'X-M3B-UI';
            Evaluate(InvoiceId, '00000000-0000-0000-0000-000000000020');
        end else begin
            ConnectionCode := CopyStr('X' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 20);
            InvoiceId := CreateGuid();
        end;
        Setup.Code := ConnectionCode;
        Setup.Insert(true);
        Setup.Validate("Company Reference", CreateGuid());
        Setup.Modify(true);
        Tokens.StoreKey(false, ConnectionCode, false, SecretText.SecretStrSubstNo('bift-m3b-user-key'));
        Tokens.StoreKey(false, ConnectionCode, true, SecretText.SecretStrSubstNo('bift-m3b-vendor-key'));
        Setup.Get(ConnectionCode);
        Setup.Validate(Enabled, true);
        Setup.Modify(true);
        if Operation = 'Reroute' then begin
            Exchange."Entry Id" := CreateGuid();
            Exchange."Connection Code" := ConnectionCode;
            Exchange.Environment := Setup.Environment;
            Exchange."Provider Company Id" := Setup."Company Reference";
            Exchange."Provider Document Id" := InvoiceId;
            Exchange.Direction := 'SENT';
            Exchange.State := Exchange.State::Sent;
            Exchange."Request Id" := CreateGuid();
            Exchange.Insert();
        end;
        Commit();
        PermissionsMock.Start();
        if Operation = 'Reroute' then
            SetRole('MAV Send ori')
        else
            SetRole('BIFROST MAVRead ori');
        Mode := Operation;
        Clear(Request);
        Request.Add('connectionCode', ConnectionCode);
        if Operation = 'List' then begin
            Request.Add('direction', 'RECEIVED');
            Request.Add('from', '2026-12-01T00:00:00Z');
            Request.Add('to', '2026-12-02T00:00:00Z');
        end else
            Request.Add('invoiceId', LowerCase(Format(InvoiceId, 0, 4)));
        if Operation = 'File' then
            Request.Add('fileId', 'X-FILE');
        if Operation = 'Reroute' then
            SetRoute('einvoice');
        Calls := 0;
        Reads := 0;
        Writes := 0;
        ClockOffset := 0;
        ReadStatus := 200;
        Clear(RefusalBody);
        WriteStatus := 200;
        DeliveredStatus := 200;
        RetryRemaining := 0;
        ListCount := 1;
        WrongParent := false;
        MissingFile := false;
        InvalidAnswer := false;
        InvalidActions := false;
        DocumentReads := 0;
        FailPostWriteRead := false;
        EmptyActions := false;
        ProviderState := 'FAILED';
        UnavailableDocument := false;
        ConfirmAnswer := true;
        Unexpected := false;
        FileBody := '<Invoice><ID>X-M3B</ID><Note>Ár prófun</Note></Invoice>';
        Clear(StagingId);
        Clear(LastPath);
        Clear(LastWritePath);
    end;

    local procedure SetRole(Role: Code[20])
    begin
        LowerPermissions.SetExactPermissionSet(Role);
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('Maventa Test ori');
    end;

    local procedure SetRoute(Route: Text)
    var
        Recipient: JsonObject;
    begin
        Request.Remove('route');
        Request.Remove('electronicAddress');
        Request.Remove('operator');
        Request.Remove('email');
        Request.Remove('printRecipient');
        Request.Add('route', Route);
        case Route of
            'einvoice':
                begin
                    Request.Add('electronicAddress', 'X-RECIPIENT');
                    Request.Add('operator', 'X-OPERATOR');
                end;
            'email':
                Request.Add('email', 'x@example.invalid');
            'print':
                begin
                    Recipient.ReadFrom('{"name":"X-RECIPIENT","address1":"X-STREET","postCode":"101","postOffice":"X-CITY","country":"IS"}');
                    Request.Add('printRecipient', Recipient);
                end;
        end;
    end;

    local procedure ApproveRequest()
    var
        Approval: Record "Maventa Approval ori";
        Approvals: TestPage "Maventa Approvals ori";
        Response: JsonObject;
        Id: Guid;
    begin
        Response := Dispatch('Reroute', Request, false);
        Success(Response);
        Assert.AreEqual('Pending', Response.GetText('state'), 'Person approval required.');
        Assert.IsTrue(Reads >= 2, 'Preparation reads provider detail and actions.');
        Assert.AreEqual(0, Writes, 'Preparation never writes.');
        Evaluate(Id, Response.GetText('approvalId'));
        Approval.Get(Id);
        Assert.IsTrue(Approval.Summary.Contains(ProviderState), 'Approver sees provider status.');
        Calls := 0;
        Reads := 0;
        Approvals.OpenView();
        Approvals.GoToRecord(Approval);
        Approvals.Approve.Invoke();
        Approvals.Close();
        Commit();
        Request.Add('approvalId', Format(Id, 0, 4));
    end;

    local procedure Cleanup()
    var
        Setup: Record "Maventa Setup ori";
        Approval: Record "Maventa Approval ori";
        Exchange: Record "Maventa Exchange Entry ori";
        Staging: Codeunit "Blob Staging ori";
        Blob: Codeunit "Temp Blob";
    begin
        Assert.IsFalse(Unexpected, 'Exact provider method, path, scope and order are required.');
        PermissionsMock.Stop();
        Approval.SetRange("Connection Code", ConnectionCode);
        Approval.DeleteAll();
        Exchange.SetRange("Provider Document Id", InvoiceId);
        Exchange.DeleteAll();
        if Setup.Get(ConnectionCode) then
            Setup.Delete(true);
        if not IsNullGuid(StagingId) then
            Staging.Take(StagingId, Blob);
        Commit();
        PermissionsMock.Start();
    end;

    local procedure Dispatch(Operation: Text; Input: JsonObject; OmitCommit: Boolean) Response: JsonObject
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContent: BigText;
        MessageType: Enum "Message Type ori";
        InputText: Text;
        ResponseText: Text;
        ContentType: Text[100];
        MessageId: Guid;
        EmptyTask: Guid;
        ResponseTime: Duration;
    begin
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Restricted public entry point.');
        case Operation of
            'List':
                MessageType := MessageType::"Maventa.Invoices.List";
            'Get':
                MessageType := MessageType::"Maventa.Invoice.Get";
            'File':
                MessageType := MessageType::"Maventa.Invoice.File";
            'Reroute':
                MessageType := MessageType::"Maventa.Invoice.Reroute";
        end;
        Input.WriteTo(InputText);
        RequestContent.AddText(InputText);
        if OmitCommit then
            Dispatcher.Execute(MessageType, Enum::"Message Version ori"::"1.0", '', 'X-M3B-TEST', 'text/json', RequestContent, ResponseContent, ContentType, true)
        else
            Dispatcher.EnqueueAndProcess(MessageType, Enum::"Message Version ori"::"1.0", '', 'X-M3B-TEST', 'text/json', RequestContent, EmptyTask, Lcid, MessageId, ResponseContent, ContentType, ResponseTime);
        ResponseContent.GetSubText(ResponseText, 1);
        Assert.IsFalse(ResponseText.Contains('bift-m3b-access-token') or ResponseText.Contains('bift-m3b-user-key') or ResponseText.Contains('bift-m3b-vendor-key') or ResponseText.Contains('untrusted.invalid'), 'No secret or untrusted download URL enters public response.');
        Assert.IsTrue(Response.ReadFrom(ResponseText), 'Structured public response.');
    end;

    local procedure Success(Response: JsonObject)
    var
        Serialized: Text;
    begin
        Response.WriteTo(Serialized);
        Assert.AreEqual('Success', Response.GetText('status'), Serialized);
    end;

    local procedure Refused(Operation: Text; Input: JsonObject)
    var
        Response: JsonObject;
    begin
        Response := Dispatch(Operation, Input, false);
        Assert.AreEqual('Error', Response.GetText('status'), 'Structured refusal.');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa HTTP ori", OnBeforeSendRequest, '', false, false)]
    local procedure MockSend(Method: Text; Url: Text; PublicBodyPart: Text; HasToken: Boolean; var Sent: Boolean; var StatusCode: Integer; var Body: Text; var RetryAfter: Text; var Handled: Boolean)
    var
        Invoice: JsonObject;
        Rows: JsonArray;
        Index: Integer;
    begin
        Calls += 1;
        Handled := true;
        Sent := true;
        StatusCode := 200;
        RetryAfter := '0';
        if Url.EndsWith('/oauth2/token') then begin
            Unexpected := Unexpected or (Method <> 'POST');
            if Mode = 'Reroute' then
                Unexpected := Unexpected or not PublicBodyPart.Contains('scope=invoice:send')
            else
                Unexpected := Unexpected or not PublicBodyPart.Contains('scope=invoice:receive+invoice:send');
            Body := '{"access_token":"bift-m3b-access-token","token_type":"bearer","expires_in":3600}';
            exit;
        end;
        LastPath := Url;
        if Url.Contains('return_format') then
            DocumentReads += 1;
        Unexpected := Unexpected or not Url.StartsWith('https://ax-stage.maventa.com/v1/invoices') or not HasToken;
        if Method = 'PUT' then begin
            Unexpected := Unexpected or (Reads <> 2) or (Mode <> 'Reroute');
            Writes += 1;
            LastWritePath := Url;
            StatusCode := WriteStatus;
            Sent := WriteStatus <> 0;
            Body := '{"message":"bift-m3b-access-token"}';
            if RefusalBody <> '' then
                Body := RefusalBody;
            exit;
        end;
        Unexpected := Unexpected or (Method <> 'GET');
        Reads += 1;
        StatusCode := ReadStatus;
        if RetryRemaining > 0 then begin
            RetryRemaining -= 1;
            StatusCode := 429;
            Body := '{"message":"bift-m3b-access-token"}';
            if RefusalBody <> '' then
                Body := RefusalBody;
            exit;
        end;
        if InvalidAnswer or (FailPostWriteRead and (Writes > 0)) then begin
            Body := 'bift-m3b-access-token';
            exit;
        end;
        if Url.Contains('/actions?') then begin
            Body := '[{"type":"SENT","channel":"EINVOICE","key":"action_created","happened_at":"2026-12-01T00:00:00Z","message":"bift-m3b-access-token"}]';
            if Writes > 0 then
                Body := '[{"type":"INFO","channel":"EINVOICE","key":"action_delivered","happened_at":"2026-12-02T00:00:00Z"},{"type":"SENT","channel":"EINVOICE","key":"action_created","happened_at":"2026-12-01T00:00:00Z"}]';
            if EmptyActions then
                Body := '[]';
            if InvalidActions then
                Body := '[{"type":"not-a-valid-action"}]';
            exit;
        end;
        if Url.EndsWith('/delivered_document') then begin
            StatusCode := DeliveredStatus;
            if StatusCode = 404 then begin
                if UnavailableDocument then
                    Body := '{"code":"no_delivered_document","message":"bift-m3b-access-token"}'
                else
                    Body := '{"code":"not_found","message":"bift-m3b-access-token"}';
            end else
                Body := '{"file_id":"X-FILE","filename":"invoice.xml","mimetype":"application/xml","href":"https://untrusted.invalid/secret"}';
            exit;
        end;
        if Url.Contains('/files/') then begin
            Unexpected := Unexpected or not Url.EndsWith('/files/X-FILE');
            Body := FileBody;
            exit;
        end;
        Invoice.ReadFrom('{"number":"X-M3B","status":"FAILED","received_at":"2026-12-01T00:00:00Z","created_at":"2026-12-01T00:00:00Z","date":"2026-12-01","date_due":"2026-12-31","sum":123.45,"sum_tax":23.45,"currency":"EUR","files":[{"id":"X-FILE","filename":"invoice.xml","mimetype":"application/xml","type":"ATTACHMENT","href":"https://untrusted.invalid/secret"}],"message":"bift-m3b-access-token"}');
        Invoice.Replace('status', ProviderState);
        if Writes > 0 then
            Invoice.Replace('status', 'PENDING');
        if WrongParent then
            Invoice.Add('id', Format(CreateGuid(), 0, 4))
        else
            Invoice.Add('id', LowerCase(Format(InvoiceId, 0, 4)));
        if MissingFile then begin
            Clear(Rows);
            Invoice.Replace('files', Rows);
        end;
        if Url.Contains('/v1/invoices?') then begin
            for Index := 1 to ListCount do
                Rows.Add(Invoice);
            Rows.WriteTo(Body);
        end else
            Invoice.WriteTo(Body);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa Approval Mgt ori", OnReadApprovalClock, '', false, false)]
    local procedure ApprovalClock(var Now: DateTime)
    begin
        Now := CurrentDateTime() + ClockOffset;
    end;

    /// <summary>The test person confirms only the synthetic approval dialog.</summary>
    [ConfirmHandler]
    procedure ConfirmPerson(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := ConfirmAnswer;
    end;
}
