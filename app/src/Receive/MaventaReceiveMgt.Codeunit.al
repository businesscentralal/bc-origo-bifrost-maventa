namespace Origo.Bifrost.Maventa;

using Microsoft.eServices.EDocument;
using Origo.Bifrost;
using System.Apps;
using System.Security.Encryption;
using System.Utilities;

/// <summary>
/// Receives Maventa invoices into Incoming Documents. A person-approved, frozen window or id list is read page by page; each document is
/// imported atomically (Incoming Document, attachments and unique exchange claim in one local transaction) before the optional HANDLED acknowledgment.
/// Run as a codeunit with an exchange entry, it performs that one atomic import.
/// </summary>
codeunit 10075956 "Maventa Receive Mgt ori"
{
    Access = Internal;
    TableNo = "Maventa Exchange Entry ori";
    InherentPermissions = X;
    InherentEntitlements = X;

    trigger OnRun()
    begin
        ImportAtomically(Rec);
    end;

    var
        Parts: Codeunit "Maventa Contract Parts ori";
        Tokens: Codeunit "Maventa Token ori";
        Approvals: Codeunit "Maventa Approval Mgt ori";
        Http: Codeunit "Maventa HTTP ori";
        Refusal: Codeunit "Maventa Refusal ori";
        WasDuplicate: Boolean;
        OperationTok: Label 'Maventa.Invoice.Receive', Locked = true;
        StreamTok: Label 'WINDOW', Locked = true;
        FieldsTok: Label '|connectionCode|from|to|invoiceIds|approvalId|', Locked = true;
        AckUnknownTok: Label 'AckUnknown', Locked = true;
        AckRefusedTok: Label 'AckRefused', Locked = true;
        OwnerErr: Label 'Maventa is not the receiving owner of this company. Select Maventa as Receiving Owner in Maventa Setup first. Nothing was received.', Comment = 'is-IS=Maventa er ekki eigandi móttöku í þessu fyrirtæki. Veldu Maventa sem eiganda móttöku í Maventa-uppsetningu fyrst. Engu var veitt móttaka.';
        DocExErr: Label 'Iceland DocEx is installed in this environment and owns receiving of electronic documents. Receive through it, not through Maventa. Nothing was received.', Comment = 'is-IS=Iceland DocEx er uppsett í þessu umhverfi og sér um móttöku rafrænna skjala. Notaðu það en ekki Maventa. Engu var veitt móttaka.';
        FromRequiredErr: Label 'There is no completed window for this connection yet. Provide the from field (UTC) for the first window. Nothing was received.', Comment = 'is-IS=Enginn lokinn gluggi er til fyrir þessa tengingu. Tilgreindu from (UTC) fyrir fyrsta gluggann. Engu var veitt móttaka.';
        ModeErr: Label 'Send either invoiceIds or a window (from, to), not both, and at least one invoice id when invoiceIds is used. Nothing was received.', Comment = 'is-IS=Sendu annaðhvort invoiceIds eða glugga (from, to), ekki bæði, og að minnsta kosti eitt reikningsauðkenni ef invoiceIds er notað. Engu var veitt móttaka.';
        ApprovalMismatchErr: Label 'The approval belongs to another window or id list. A receive approval covers exactly one immutable window or id list. Prepare a new request.', Comment = 'is-IS=Samþykktin tilheyrir öðrum glugga eða reikningalista. Samþykkt móttöku nær yfir nákvæmlega einn óbreytanlegan glugga eða lista. Útbúðu nýja beiðni.';
        LeaseErr: Label 'Another receive is running for this connection. Wait for it to finish and repeat this request.', Comment = 'is-IS=Önnur móttaka er í gangi fyrir þessa tengingu. Bíddu eftir að hún ljúki og endurtaktu beiðnina.';
        StagedErr: Label 'A staged file is missing or does not match. Nothing was imported for this invoice. Repeat the request.', Comment = 'is-IS=Vistuð skrá vantar eða passar ekki. Engu var flutt inn fyrir þennan reikning. Endurtaktu beiðnina.';
        NotReceivedErr: Label 'The provider answer does not show this invoice as received (no valid received time). Nothing was imported for it. Use ids of received invoices.', Comment = 'is-IS=Svar þjónustuveitanda sýnir ekki að þessi reikningur hafi verið móttekinn (enginn gildur móttökutími). Ekkert var flutt inn fyrir hann. Notaðu auðkenni móttekinna reikninga.';
        OwnSentErr: Label 'The invoice id belongs to a document sent from this company, not to a received one. Use ids of received invoices.', Comment = 'is-IS=Reikningsauðkennið tilheyrir skjali sem var sent úr þessu fyrirtæki en ekki móttekið. Notaðu auðkenni móttekinna reikninga.';
        SummaryLbl: Label 'Receive Maventa invoices (%1) into Incoming Documents. Provider charges may apply; nothing is posted. HANDLED is sent only when acknowledgment is enabled.', Comment = '%1 = window or id list, is-IS=Móttaka Maventa-reikninga (%1) í innkomin skjöl. Gjöld þjónustuveitanda geta átt við; ekkert er bókað. HANDLED er aðeins sent ef staðfesting er virk.';
        ApprovalLbl: Label 'Review the window or id list on Maventa Approvals, approve, and repeat with approvalId.', Comment = 'is-IS=Yfirfarðu gluggann eða reikningalistann í Maventa-samþykktum, samþykktu og endurtaktu með approvalId.';
        DoneLbl: Label 'Open the Incoming Documents to process the imported documents. Repeat the same invoiceIds with a new approval to retry pending acknowledgments.', Comment = 'is-IS=Opnaðu innkomin skjöl til að vinna úr innfluttum skjölum. Endurtaktu sömu invoiceIds með nýrri samþykkt til að reyna aftur óstaðfestar staðfestingar.';
        AckRefusedLbl: Label 'Maventa refused to mark invoices as handled (count: %1). See openAcknowledgments and Maventa Exchange Log. The documents are imported; do not import them again. When the cause is corrected, repeat the same invoiceIds with a new approval.', Comment = '%1 = number of refused acknowledgments, is-IS=Maventa hafnaði því að merkja reikninga sem afgreidda (fjöldi: %1). Sjá openAcknowledgments og Maventa-samskiptaskrá. Skjölin eru komin inn; ekki flytja þau inn aftur. Þegar orsökin hefur verið leiðrétt skaltu endurtaka sömu invoiceIds með nýrri samþykkt.';
        RunningLbl: Label 'This approval is already running or was interrupted. Wait at least two minutes, then repeat the same request with the same approvalId to resume; documents already imported are never duplicated.', Comment = 'is-IS=Þessi samþykkt er þegar í gangi eða var rofin. Bíddu í að minnsta kosti tvær mínútur og endurtaktu sömu beiðni með sama approvalId til að halda áfram; skjöl sem þegar hafa verið flutt inn tvítaka aldrei.';
        FailedLbl: Label 'This approval ended with an error. Prepare a new request for the same window or ids.', Comment = 'is-IS=Þessi samþykkt endaði með villu. Útbúðu nýja beiðni fyrir sama glugga eða auðkenni.';

    /// <summary>Prepares an approval, or runs the approved frozen window or id list.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Poll Cursor ori", 'RIM')]
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Exchange Entry ori", 'RIM')]
    procedure Execute(Request: JsonObject) Result: JsonObject
    var
        Setup: Record "Maventa Setup ori";
        Approval: Record "Maventa Approval ori";
        ConnectionCode: Code[20];
        ApprovalId: Guid;
        Canonical: JsonObject;
        CanonicalText: Text;
        Claimed: Boolean;
    begin
        Tokens.CheckReceiveCapability();
        Parts.ValidateFieldNames(Request, FieldsTok);
        ConnectionCode := Parts.ParseConnectionCode(Request);
        ApprovalId := ReadGuid(Request, 'approvalId', false);
        Parts.RequireConfigured(ConnectionCode, Setup);
        CheckOwner(Setup);
        if IsNullGuid(ApprovalId) then begin
            Canonical := BuildCanonical(Request, Setup);
            Canonical.WriteTo(CanonicalText);
            ApprovalId := Approvals.CreatePending(false, ConnectionCode, OperationTok, CreateGuid(), CopyStr(StrSubstNo(SummaryLbl, Describe(Canonical)), 1, 250), CanonicalText);
            Commit();
            Approval.Get(ApprovalId);
            exit(PendingResult(Approval, Canonical));
        end;
        if not Approval.Get(ApprovalId) then
            Error(ApprovalMismatchErr);
        CanonicalText := ReadCanonical(Approval);
        Canonical.ReadFrom(CanonicalText);
        CheckSameScope(Request, Canonical, ConnectionCode);
        Claimed := Approvals.ConsumeOperationByApprovalId(false, OperationTok, ApprovalId, ConnectionCode, CanonicalText, Setup."Timeout Milliseconds", Approval);
        case true of
            Approval.State in [Approval.State::Completed, Approval.State::Failed]:
                exit(ReplayResult(Setup, Approval, Canonical));
            Claimed or (Approval.State = Approval.State::Unknown):
                exit(Run(Setup, Approval, Canonical));
            else
                exit(ReplayResult(Setup, Approval, Canonical));
        end;
    end;

    local procedure Run(Setup: Record "Maventa Setup ori"; var Approval: Record "Maventa Approval ori"; Canonical: JsonObject) Result: JsonObject
    var
        Imported: JsonArray;
        Duplicates: JsonArray;
        Ids: JsonArray;
        Item: JsonToken;
        Attempted: List of [Guid];
        Page: Integer;
        PageRequest: JsonObject;
        PageAnswer: JsonObject;
        Token: JsonToken;
        Invoice: JsonToken;
        CompletedThrough: DateTime;
        HasNext: Boolean;
        NextPage: Integer;
    begin
        TakeLease(Setup, Approval."Approval Id");
        if Canonical.GetText('mode') = 'IDS' then begin
            Ids := Canonical.GetArray('invoiceIds');
            foreach Item in Ids do
                ImportOne(Setup, Approval, Item.AsValue().AsText(), Imported, Duplicates, Attempted);
        end else begin
            Page := 1;
            repeat
                Clear(PageRequest);
                PageRequest.Add('connectionCode', Setup.Code);
                PageRequest.Add('direction', 'RECEIVED');
                PageRequest.Add('from', Canonical.GetText('from'));
                PageRequest.Add('to', Canonical.GetText('to'));
                PageRequest.Add('page', Page);
                PageRequest.Add('pageSize', 100);
                PageAnswer := Parts.ListInvoicePage(PageRequest);
                PageAnswer.Get('invoices', Token);
                foreach Invoice in Token.AsArray() do
                    ImportOne(Setup, Approval, Invoice.AsObject().GetText('id'), Imported, Duplicates, Attempted);
                HasNext := PageAnswer.Get('nextPage', Token);
                NextPage := 0;
                if HasNext then
                    NextPage := Token.AsValue().AsInteger();
                SaveNextPage(Setup, NextPage, Canonical.GetText('to'));
                Page := NextPage;
            until not HasNext;
            Evaluate(CompletedThrough, Canonical.GetText('to'), 9);
            CompleteWindow(Setup, CompletedThrough);
        end;
        ReleaseLease(Setup);
        Approvals.RecordOperationOutcome(false, OperationTok, Approval."Approval Id", Approval.State::Completed, 200, Approval);
        Result := BaseResult(Approval, Canonical);
        Result.Add('imported', Imported);
        Result.Add('duplicates', Duplicates);
        AddOpenAcknowledgments(Setup, Approval, Canonical, Attempted, Setup."Acknowledge Enabled", Result);
    end;

    local procedure ImportOne(Setup: Record "Maventa Setup ori"; Approval: Record "Maventa Approval ori"; InvoiceText: Text; var Imported: JsonArray; var Duplicates: JsonArray; var Attempted: List of [Guid])
    var
        Existing: Record "Maventa Exchange Entry ori";
        Entry: Record "Maventa Exchange Entry ori";
        Importer: Codeunit "Maventa Receive Mgt ori";
        InvoiceId: Guid;
        Detail: JsonObject;
        Payload: JsonObject;
        DetailRequest: JsonObject;
        FileRequest: JsonObject;
        FileAnswer: JsonObject;
        Staged: JsonArray;
        Files: JsonToken;
        Item: JsonToken;
        PayloadText: Text;
        OutStr: OutStream;
        ReceivedAt: DateTime;
    begin
        Evaluate(InvoiceId, InvoiceText);
        if FindClaim(Setup, InvoiceId, Existing) then begin
            Duplicates.Add(InvoiceText);
            Acknowledge(Setup, Existing, Attempted);
            exit;
        end;
        if IsOwnSent(Setup, InvoiceId) then
            Error(OwnSentErr);
        DetailRequest.Add('connectionCode', Setup.Code);
        DetailRequest.Add('invoiceId', InvoiceText);
        Detail := Parts.GetInvoice(DetailRequest);
        // The invoiceIds path has no provider direction filter: only an answer with a valid received time counts as a received document.
        // It is checked before any file is staged and before any claim or Incoming Document is written.
        if not Evaluate(ReceivedAt, Detail.GetObject('invoice').GetObject('dates').GetText('receivedAt'), 9) then
            Error(NotReceivedErr);
        if ReceivedAt = 0DT then
            Error(NotReceivedErr);
        Detail.Get('files', Files);
        // The invoice document comes first, so it is the main attachment; the files list holds only attachments and may be empty.
        Staged.Add(Parts.StageInvoiceDocument(Setup, InvoiceId));
        foreach Item in Files.AsArray() do begin
            Clear(FileRequest);
            FileRequest.Add('connectionCode', Setup.Code);
            FileRequest.Add('invoiceId', InvoiceText);
            FileRequest.Add('fileId', Item.AsObject().GetText('id'));
            FileAnswer := Parts.GetInvoiceFile(FileRequest);
            Staged.Add(FileAnswer);
        end;
        Payload.Add('files', Staged);
        Payload.Add('number', Detail.GetObject('invoice').GetText('number'));
        Payload.WriteTo(PayloadText);
        Entry.Init();
        Entry."Entry Id" := CreateGuid();
        Entry."Connection Code" := Setup.Code;
        Entry.Environment := Setup.Environment;
        Entry."Provider Company Id" := Setup."Company Reference";
        Entry."Provider Document Id" := InvoiceId;
        Entry.Direction := 'RECEIVED';
        Entry."Document Kind" := 'Invoice';
        Entry."Approval Id" := Approval."Approval Id";
        Entry."Request Id" := Approval."Request Id";
        Entry."Received At" := ReceivedAt;
        Entry."Attempted At" := CurrentDateTime();
        Entry."External Reference" := CopyStr(Payload.GetText('number'), 1, MaxStrLen(Entry."External Reference"));
        if Setup."Acknowledge Enabled" then
            Entry.State := Entry.State::AckPending
        else
            Entry.State := Entry.State::Received;
        Entry.Payload.CreateOutStream(OutStr, TextEncoding::UTF8);
        OutStr.WriteText(PayloadText);
        Commit(); // staged files are committed so the atomic import below is the only open transaction
        if not Importer.Run(Entry) then
            Error(GetLastErrorText());
        Commit();
        if Importer.IsDuplicate() then begin
            Duplicates.Add(InvoiceText);
            exit;
        end;
        Entry.Get(Entry."Entry Id");
        Imported.Add(ImportedRow(Entry, InvoiceText));
        Acknowledge(Setup, Entry, Attempted);
    end;

    /// <summary>True when the last atomic import found an existing claim instead of creating a document.</summary>
    procedure IsDuplicate(): Boolean
    begin
        exit(WasDuplicate);
    end;

    local procedure ImportAtomically(var Entry: Record "Maventa Exchange Entry ori")
    var
        CompanyLock: Record "Maventa Setup ori";
        Existing: Record "Maventa Exchange Entry ori";
        IncomingDocument: Record "Incoming Document";
        LastDocument: Record "Incoming Document";
        Attachment: Record "Incoming Document Attachment";
        Staging: Codeunit "Blob Staging ori";
        Blob: Codeunit "Temp Blob";
        Crypto: Codeunit "Cryptography Management";
        Algorithm: Option MD5,SHA1,SHA256,SHA384,SHA512;
        Payload: JsonObject;
        Files: JsonToken;
        Item: JsonToken;
        File: JsonObject;
        StagingId: Guid;
        ContentType: Text;
        StagedName: Text;
        PayloadText: Text;
        Hash: Text;
        FirstHash: Text;
        Seen: List of [Text];
        InStr: InStream;
        Position: Integer;
        FileName: Text;
        Extension: Text;
        LockCode: Code[20];
    begin
        WasDuplicate := false;
        // The claim is unique per Environment + Provider Company Id, and several connection codes may share one Company Reference.
        // Every connection of that Environment + Company Reference takes an update lock on the same row, the one with the lowest Code,
        // so the claim check and insert below are serialized for the provider company, whatever connection code is used.
        LockCode := CanonicalConnection(Entry);
        CompanyLock.ReadIsolation := IsolationLevel::UpdLock;
        CompanyLock.Get(LockCode);
        if FindClaimRaw(Entry, Existing) then begin
            WasDuplicate := true;
            exit;
        end;
        Entry.Payload.CreateInStream(InStr, TextEncoding::UTF8);
        InStr.ReadText(PayloadText);
        Payload.ReadFrom(PayloadText);
        Clear(Entry.Payload);
        Payload.Get('files', Files);
        IncomingDocument.Init();
        LastDocument.ReadIsolation := IsolationLevel::UpdLock;
        LastDocument.SetFilter("Entry No.", '<%1', 2000000000); // demo data may sit at the top of the integer range; +1 there would overflow
        if LastDocument.FindLast() then
            IncomingDocument."Entry No." := LastDocument."Entry No." + 1
        else
            IncomingDocument."Entry No." := 1;
        IncomingDocument.Description := CopyStr(Payload.GetText('number'), 1, MaxStrLen(IncomingDocument.Description));
        IncomingDocument."Created Date-Time" := CurrentDateTime();
        IncomingDocument."Created By User ID" := UserSecurityId();
        IncomingDocument.Status := IncomingDocument.Status::New;
        // CreateIncomingDocument is not used: it inserts with Entry No. 0, so the number is assigned automatically above the demo rows at the top
        // of the integer range and overflows (580fe70). The number is pre-assigned above; Insert(true) still runs the table triggers.
        IncomingDocument.Insert(true);
        foreach Item in Files.AsArray() do begin
            File := Item.AsObject();
            if not Evaluate(StagingId, File.GetText('stagingId')) then
                Error(StagedErr);
            Clear(Blob);
            if not Staging.Take(StagingId, Blob, ContentType, StagedName) then
                Error(StagedErr);
                Blob.CreateInStream(InStr);
            Hash := LowerCase(Crypto.GenerateHash(InStr, Algorithm::SHA256));
            if Hash <> File.GetText('sha256') then
                Error(StagedErr);
            if not Seen.Contains(Hash) then begin
                Seen.Add(Hash);
                if FirstHash = '' then begin
                    FirstHash := Hash;
                    Entry."File Name" := CopyStr(File.GetText('fileName'), 1, MaxStrLen(Entry."File Name"));
                    Entry."Content Type" := CopyStr(File.GetText('contentType'), 1, MaxStrLen(Entry."Content Type"));
                end;
                FileName := File.GetText('fileName');
                Position := StrLen(FileName);
                while (Position > 0) and (FileName[Position] <> '.') do
                    Position -= 1;
                if (Position > 1) and (Position < StrLen(FileName)) then begin
                    Extension := CopyStr(FileName, Position + 1);
                    FileName := CopyStr(FileName, 1, Position - 1);
                end else
                    Extension := 'bin';
                        Blob.CreateInStream(InStr);
                Attachment.Reset();
                IncomingDocument.AddAttachmentFromStream(Attachment, FileName, Extension, InStr);
            end;
        end;
        IncomingDocument.Get(IncomingDocument."Entry No.");
        IncomingDocument."Maventa Document Id ori" := Entry."Provider Document Id";
        IncomingDocument."Maventa Company Id ori" := Entry."Provider Company Id";
        IncomingDocument."Maventa Environment ori" := Entry.Environment;
        IncomingDocument.Modify();
        Entry."Incoming Document Id" := IncomingDocument.SystemId;
        Entry."Payload SHA256" := CopyStr(FirstHash, 1, MaxStrLen(Entry."Payload SHA256"));
        Entry.Insert();
    end;

    /// <summary>The connection with the lowest Code among those with the entry's Environment + Company Reference; every such connection locks this one row.</summary>
    local procedure CanonicalConnection(Entry: Record "Maventa Exchange Entry ori"): Code[20]
    var
        Setup: Record "Maventa Setup ori";
    begin
        Setup.ReadIsolation := IsolationLevel::ReadCommitted;
        Setup.SetLoadFields(Code);
        Setup.SetRange(Environment, Entry.Environment);
        Setup.SetRange("Company Reference", Entry."Provider Company Id");
        Setup.FindFirst();
        exit(Setup.Code);
    end;

    local procedure FindClaim(Setup: Record "Maventa Setup ori"; InvoiceId: Guid; var Existing: Record "Maventa Exchange Entry ori"): Boolean
    begin
        Existing.ReadIsolation := IsolationLevel::ReadCommitted;
        Existing.SetRange(Environment, Setup.Environment);
        Existing.SetRange("Provider Company Id", Setup."Company Reference");
        Existing.SetRange("Provider Document Id", InvoiceId);
        Existing.SetRange(Direction, 'RECEIVED');
        exit(Existing.FindFirst());
    end;

    local procedure FindClaimRaw(Entry: Record "Maventa Exchange Entry ori"; var Existing: Record "Maventa Exchange Entry ori"): Boolean
    begin
        Existing.SetRange(Environment, Entry.Environment);
        Existing.SetRange("Provider Company Id", Entry."Provider Company Id");
        Existing.SetRange("Provider Document Id", Entry."Provider Document Id");
        Existing.SetRange(Direction, 'RECEIVED');
        exit(Existing.FindFirst());
    end;

    local procedure IsOwnSent(Setup: Record "Maventa Setup ori"; InvoiceId: Guid): Boolean
    var
        Sent: Record "Maventa Exchange Entry ori";
    begin
        Sent.ReadIsolation := IsolationLevel::ReadCommitted;
        Sent.SetRange(Environment, Setup.Environment);
        Sent.SetRange("Provider Company Id", Setup."Company Reference");
        Sent.SetRange("Provider Document Id", InvoiceId);
        Sent.SetRange(Direction, 'SENT');
        exit(not Sent.IsEmpty());
    end;

    /// <summary>Sends HANDLED once for a committed local document. An unclear or refused earlier attempt is reconciled from the invoice actions before any retry.</summary>
    local procedure Acknowledge(Setup: Record "Maventa Setup ori"; var Entry: Record "Maventa Exchange Entry ori"; var Attempted: List of [Guid])
    var
        AccessToken: SecretText;
        SentValues: JsonObject;
        InvoiceText: Text;
        ResponseText: Text;
        StatusCode: Integer;
        Handled: Boolean;
    begin
        if not Setup."Acknowledge Enabled" then
            exit;
        Entry.ReadIsolation := IsolationLevel::UpdLock;
        Entry.Get(Entry."Entry Id");
        if (Entry.State = Entry.State::Handled) or Entry.Acknowledged then
            exit;
        AccessToken := Tokens.GetCustomerScopeToken(Setup.Code, 'invoice:send invoice:receive');
        InvoiceText := LowerCase(Format(Entry."Provider Document Id", 0, 4));
        if Entry."Error Code" = AckUnknownTok then
            // An attempt younger than the send timeout plus one minute may still be on its way to the provider (another connection of the same company):
            // leave it alone, never reconcile or send beside it. Only an abandoned attempt (older, or finished without an answer) is reconciled.
            if Entry."Attempted At" <> 0DT then // AL does not short-circuit: 0DT plus milliseconds is an invalid date
                if CurrentDateTime() <= Entry."Attempted At" + Setup."Timeout Milliseconds" + 60000 then
                    exit;
        if Entry."Error Code" in [AckUnknownTok, AckRefusedTok] then begin
            if not TryReconcile(Setup, Entry."Provider Document Id", Handled) then
                exit; // never assume, never send again before successful reads; the claim keeps its last recorded outcome
            if Handled then begin
                MarkHandled(Entry, 0);
                exit;
            end;
        end;
        Entry.State := Entry.State::AckPending;
        Entry."Error Code" := AckUnknownTok;
        Entry."Refusal Reason" := '';
        Entry."Last HTTP Status" := 0;
        Entry."Attempted At" := CurrentDateTime();
        Entry.Modify();
        Commit(); // the attempt is recorded before the only write, so a lost answer is visible as unclear
        Attempted.Add(Entry."Entry Id");
        if not TryPatch(Setup, '/v1/invoices/' + InvoiceText + '/invoice_events', AccessToken, StatusCode, ResponseText) then
            StatusCode := 0;
        if StatusCode in [200, 204] then begin
            MarkHandled(Entry, StatusCode);
            exit;
        end;
        Entry."Attempted At" := 0DT; // the attempt has ended without a confirmed answer: a later call may reconcile it
        Entry."Last HTTP Status" := StatusCode;
        if StatusCode in [400, 401, 403, 404, 409, 422] then begin
            Entry."Error Code" := AckRefusedTok;
            SentValues.Add('invoiceId', InvoiceText);
            Entry."Refusal Reason" := Refusal.Reason(ResponseText, StatusCode, SentValues, '', false);
        end;
        Entry.Modify();
        Commit();
    end;

    local procedure MarkHandled(var Entry: Record "Maventa Exchange Entry ori"; StatusCode: Integer)
    begin
        Entry.State := Entry.State::Handled;
        Entry.Acknowledged := true;
        Entry."Error Code" := '';
        Entry."Refusal Reason" := '';
        Entry."Last HTTP Status" := StatusCode;
        Entry.Modify();
        Commit();
    end;

    [TryFunction]
    local procedure TryPatch(Setup: Record "Maventa Setup ori"; Path: Text; AccessToken: SecretText; var StatusCode: Integer; var ResponseText: Text)
    begin
        Http.AcknowledgeInvoice(Setup, Path, AccessToken, StatusCode, ResponseText);
    end;

    [TryFunction]
    local procedure TryReconcile(Setup: Record "Maventa Setup ori"; InvoiceId: Guid; var Handled: Boolean)
    begin
        Handled := Parts.IsMarkedHandled(Setup, InvoiceId);
    end;

    /// <summary>Adds openAcknowledgments, its row count and the next step. The rows are the current open claims, for a run and for a replay alike; nothing is written.</summary>
    local procedure AddOpenAcknowledgments(Setup: Record "Maventa Setup ori"; Approval: Record "Maventa Approval ori"; Canonical: JsonObject; Attempted: List of [Guid]; ReadClaims: Boolean; var Result: JsonObject)
    var
        Entry: Record "Maventa Exchange Entry ori";
        Rows: JsonArray;
        Ids: List of [Guid];
        FromAt: DateTime;
        ToAt: DateTime;
        RefusedCount: Integer;
    begin
        if ReadClaims then begin
            ReadScope(Canonical, Ids, FromAt, ToAt);
            Entry.ReadIsolation := IsolationLevel::ReadCommitted;
            Entry.SetLoadFields("Provider Document Id", "Approval Id", "Received At", "Error Code", "Last HTTP Status", "Refusal Reason");
            Entry.SetRange(Environment, Setup.Environment);
            Entry.SetRange("Provider Company Id", Setup."Company Reference");
            Entry.SetRange(Direction, 'RECEIVED');
            Entry.SetRange(State, Entry.State::AckPending);
            if Entry.FindSet() then
                repeat
                    if IsInScope(Entry, Approval, Ids, FromAt, ToAt) then begin
                        Rows.Add(OpenAcknowledgmentRow(Entry, Attempted.Contains(Entry."Entry Id")));
                        if Refusal.IsAcknowledgmentRefused(Entry) then
                            RefusedCount += 1;
                    end;
                until Entry.Next() = 0;
        end;
        Result.Add('pendingAcknowledgments', Rows.Count());
        Result.Add('openAcknowledgments', Rows);
        if RefusedCount > 0 then
            Result.Add('nextStep', StrSubstNo(AckRefusedLbl, RefusedCount))
        else
            Result.Add('nextStep', DoneLbl);
    end;

    /// <summary>Reads the id list or the window that the approval stored; the other one stays empty.</summary>
    local procedure ReadScope(Canonical: JsonObject; var Ids: List of [Guid]; var FromAt: DateTime; var ToAt: DateTime)
    var
        Item: JsonToken;
        Id: Guid;
    begin
        if Canonical.GetText('mode') = 'IDS' then begin
            foreach Item in Canonical.GetArray('invoiceIds') do begin
                Evaluate(Id, Item.AsValue().AsText());
                Ids.Add(Id);
            end;
            exit;
        end;
        Evaluate(FromAt, Canonical.GetText('from'), 9);
        Evaluate(ToAt, Canonical.GetText('to'), 9);
    end;

    /// <summary>True when this approval imported the claim, or the claim is in the approval's id list or window (both ends included).</summary>
    local procedure IsInScope(Entry: Record "Maventa Exchange Entry ori"; Approval: Record "Maventa Approval ori"; Ids: List of [Guid]; FromAt: DateTime; ToAt: DateTime): Boolean
    begin
        if Entry."Approval Id" = Approval."Approval Id" then
            exit(true);
        if ToAt = 0DT then
            exit(Ids.Contains(Entry."Provider Document Id"));
        exit((Entry."Received At" >= FromAt) and (Entry."Received At" <= ToAt));
    end;

    local procedure OpenAcknowledgmentRow(Entry: Record "Maventa Exchange Entry ori"; SentNow: Boolean) Row: JsonObject
    begin
        Row.Add('invoiceId', LowerCase(Format(Entry."Provider Document Id", 0, 4)));
        if Refusal.IsAcknowledgmentRefused(Entry) then
            Row.Add('outcome', 'Refused')
        else
            Row.Add('outcome', 'Unclear');
        Row.Add('httpStatus', Entry."Last HTTP Status");
        Row.Add('reason', Refusal.AcknowledgmentReason(Entry));
        Row.Add('attempted', SentNow);
    end;

    local procedure CheckOwner(Setup: Record "Maventa Setup ori")
    begin
        if Setup."Receiving Owner" <> Setup."Receiving Owner"::Maventa then
            Error(OwnerErr);
        if IsDocExInstalled() then
            Error(DocExErr);
    end;

    local procedure IsDocExInstalled(): Boolean
    var
        Installed: Record "NAV App Installed App";
    begin
        Installed.SetFilter(Name, '@*DocEx*');
        exit(not Installed.IsEmpty());
    end;

    local procedure ReadGuid(Request: JsonObject; Name: Text; Required: Boolean) Id: Guid
    var
        Value: Text;
    begin
        if not Parts.GetText(Request, Name, Required, 36, 36, Value) then
            exit;
        if not Evaluate(Id, Value) then
            Parts.RefuseField(Name);
        if IsNullGuid(Id) or (LowerCase(Value) <> LowerCase(Format(Id, 0, 4))) then
            Parts.RefuseField(Name);
    end;

    local procedure ParseUtc(Value: Text; FieldName: Text) Parsed: DateTime
    begin
        if not Value.EndsWith('Z') or not Value.Contains('T') then
            Parts.RefuseField(FieldName);
        if not Evaluate(Parsed, Value, 9) then
            Parts.RefuseField(FieldName);
        if Parsed = 0DT then
            Parts.RefuseField(FieldName);
    end;

    local procedure Iso(Value: DateTime): Text
    begin
        exit(Format(Value, 0, 9));
    end;

    local procedure WholeSeconds(Value: DateTime) Result: DateTime
    begin
        Evaluate(Result, CopyStr(Format(Value, 0, 9), 1, 19) + 'Z', 9);
    end;

    local procedure BuildCanonical(Request: JsonObject; Setup: Record "Maventa Setup ori") Canonical: JsonObject
    var
        Cursor: Record "Maventa Poll Cursor ori";
        Ids: List of [Text];
        IdText: Text;
        Id: Guid;
        IdArray: JsonArray;
        Seen: List of [Text];
        FromText: Text;
        ToText: Text;
        FromAt: DateTime;
        ToAt: DateTime;
        Now: DateTime;
        HasFrom: Boolean;
        HasTo: Boolean;
        HasIds: Boolean;
    begin
        HasFrom := Parts.GetText(Request, 'from', false, 20, 30, FromText);
        HasTo := Parts.GetText(Request, 'to', false, 20, 30, ToText);
        HasIds := Parts.GetTextList(Request, 'invoiceIds', false, 1, MaxIdCount(), 36, 36, Ids);
        if Request.Contains('invoiceIds') and not HasIds then
            Error(ModeErr);
        if HasIds and (HasFrom or HasTo) then
            Error(ModeErr);
        Canonical.Add('connectionCode', Setup.Code);
        Canonical.Add('company', LowerCase(Format(Setup."Company Reference", 0, 4)));
        Canonical.Add('environment', Setup.Environment.AsInteger());
        if HasIds then begin
            foreach IdText in Ids do begin
                if not Evaluate(Id, IdText) then
                    Parts.RefuseField('invoiceIds');
                IdText := LowerCase(IdText);
                if IsNullGuid(Id) or (IdText <> LowerCase(Format(Id, 0, 4))) or Seen.Contains(IdText) then
                    Parts.RefuseField('invoiceIds');
                Seen.Add(IdText);
                IdArray.Add(IdText);
            end;
            Canonical.Add('mode', 'IDS');
            Canonical.Add('invoiceIds', IdArray);
            exit;
        end;
        Now := WholeSeconds(CurrentDateTime());
        if HasTo then
            ToAt := ParseUtc(ToText, 'to')
        else
            ToAt := Now;
        if ToAt > Now then
            Parts.RefuseField('to');
        if HasFrom then
            FromAt := ParseUtc(FromText, 'from')
        else begin
            if not Cursor.Get(Setup.Code, StreamTok) or (Cursor."Completed Through" = 0DT) then
                Error(FromRequiredErr);
            FromAt := Cursor."Completed Through" - OverlapMilliseconds();
        end;
        if FromAt >= ToAt then
            Parts.RefuseField('to');
        Canonical.Add('mode', 'WINDOW');
        Canonical.Add('from', Iso(FromAt));
        Canonical.Add('to', Iso(ToAt));
    end;

    /// <summary>No whole-workload cap on invoiceIds (clarify answer 1, ruling 7896690373): the canonical request is stored in a BLOB and
    /// every id is fetched, staged and imported on its own with a commit per id, so the only bound is the platform's integer range.</summary>
    local procedure MaxIdCount(): Integer
    begin
        exit(2147483647);
    end;

    local procedure OverlapMilliseconds(): Integer
    begin
        exit(60000);
    end;

    local procedure CheckSameScope(Request: JsonObject; Canonical: JsonObject; ConnectionCode: Code[20])
    var
        Ids: List of [Text];
        Stored: JsonToken;
        StoredIds: JsonArray;
        Value: Text;
        Index: Integer;
        FromAt: DateTime;
        ToAt: DateTime;
        StoredAt: DateTime;
    begin
        if Canonical.GetText('connectionCode') <> ConnectionCode then
            Error(ApprovalMismatchErr);
        if Request.Contains('invoiceIds') then begin
            if Canonical.GetText('mode') <> 'IDS' then
                Error(ApprovalMismatchErr);
            Parts.GetTextList(Request, 'invoiceIds', true, 1, MaxIdCount(), 36, 36, Ids);
            Canonical.Get('invoiceIds', Stored);
            StoredIds := Stored.AsArray();
            if Ids.Count() <> StoredIds.Count() then
                Error(ApprovalMismatchErr);
            for Index := 1 to Ids.Count() do begin
                StoredIds.Get(Index - 1, Stored);
                if LowerCase(Ids.Get(Index)) <> Stored.AsValue().AsText() then
                    Error(ApprovalMismatchErr);
            end;
        end;
        if Parts.GetText(Request, 'from', false, 20, 30, Value) then begin
            FromAt := ParseUtc(Value, 'from');
            if (Canonical.GetText('mode') <> 'WINDOW') or not Evaluate(StoredAt, Canonical.GetText('from'), 9) or (StoredAt <> FromAt) then
                Error(ApprovalMismatchErr);
        end;
        if Parts.GetText(Request, 'to', false, 20, 30, Value) then begin
            ToAt := ParseUtc(Value, 'to');
            if (Canonical.GetText('mode') <> 'WINDOW') or not Evaluate(StoredAt, Canonical.GetText('to'), 9) or (StoredAt <> ToAt) then
                Error(ApprovalMismatchErr);
        end;
    end;

    local procedure ReadCanonical(Approval: Record "Maventa Approval ori") Text: Text
    var
        InStr: InStream;
    begin
        Approval.CalcFields("Canonical Request");
        Approval."Canonical Request".CreateInStream(InStr, TextEncoding::UTF8);
        InStr.ReadText(Text);
    end;

    local procedure Describe(Canonical: JsonObject): Text
    var
        Ids: JsonToken;
    begin
        if Canonical.GetText('mode') = 'IDS' then begin
            Canonical.Get('invoiceIds', Ids);
            exit(Format(Ids.AsArray().Count()) + ' ids');
        end;
        exit(Canonical.GetText('from') + ' - ' + Canonical.GetText('to'));
    end;

    local procedure StateName(Approval: Record "Maventa Approval ori"): Text
    begin
        exit(Approval.State.Names().Get(Approval.State.Ordinals().IndexOf(Approval.State.AsInteger())));
    end;

    local procedure BaseResult(Approval: Record "Maventa Approval ori"; Canonical: JsonObject) Result: JsonObject
    begin
        Result.Add('approvalId', LowerCase(Format(Approval."Approval Id", 0, 4)));
        Result.Add('state', StateName(Approval));
        Result.Add('approvalRequired', Approval.State = Approval.State::Pending);
        Result.Add('mode', Canonical.GetText('mode'));
        if Canonical.GetText('mode') = 'WINDOW' then begin
            Result.Add('from', Canonical.GetText('from'));
            Result.Add('to', Canonical.GetText('to'));
        end;
    end;

    local procedure PendingResult(Approval: Record "Maventa Approval ori"; Canonical: JsonObject) Result: JsonObject
    begin
        Result := BaseResult(Approval, Canonical);
        Result.Add('nextStep', ApprovalLbl);
    end;

    local procedure ReplayResult(Setup: Record "Maventa Setup ori"; Approval: Record "Maventa Approval ori"; Canonical: JsonObject) Result: JsonObject
    var
        Entry: Record "Maventa Exchange Entry ori";
        Imported: JsonArray;
        Duplicates: JsonArray;
        Attempted: List of [Guid];
    begin
        Result := BaseResult(Approval, Canonical);
        case Approval.State of
            Approval.State::Completed:
                begin
                    Entry.SetRange("Approval Id", Approval."Approval Id");
                    if Entry.FindSet() then
                        repeat
                            Imported.Add(ImportedRow(Entry, LowerCase(Format(Entry."Provider Document Id", 0, 4))));
                        until Entry.Next() = 0;
                    Result.Add('imported', Imported);
                    Result.Add('duplicates', Duplicates);
                    AddOpenAcknowledgments(Setup, Approval, Canonical, Attempted, true, Result);
                end;
            Approval.State::Failed:
                Result.Add('nextStep', FailedLbl);
            else
                Result.Add('nextStep', RunningLbl);
        end;
        if Approval."Outcome HTTP Status" <> 0 then
            Result.Add('httpStatus', Approval."Outcome HTTP Status");
    end;

    local procedure ImportedRow(Entry: Record "Maventa Exchange Entry ori"; InvoiceText: Text) Row: JsonObject
    var
        IncomingDocument: Record "Incoming Document";
        EntryNo: Integer;
    begin
        if IncomingDocument.GetBySystemId(Entry."Incoming Document Id") then
            EntryNo := IncomingDocument."Entry No.";
        Row.Add('invoiceId', InvoiceText);
        Row.Add('incomingDocumentId', LowerCase(Format(Entry."Incoming Document Id", 0, 4)));
        Row.Add('entryNo', EntryNo);
        Row.Add('entryId', LowerCase(Format(Entry."Entry Id", 0, 4)));
    end;

    local procedure TakeLease(Setup: Record "Maventa Setup ori"; ApprovalId: Guid)
    var
        Cursor: Record "Maventa Poll Cursor ori";
    begin
        Cursor.ReadIsolation := IsolationLevel::UpdLock;
        if not Cursor.Get(Setup.Code, StreamTok) then begin
            Cursor.Init();
            Cursor."Connection Code" := Setup.Code;
            Cursor.Stream := StreamTok;
            Cursor.Insert();
            Cursor.Get(Setup.Code, StreamTok);
        end;
        if (not IsNullGuid(Cursor."Lease Owner")) and (Cursor."Lease Owner" <> ApprovalId) and (Cursor."Lease Until" > CurrentDateTime()) then
            Error(LeaseErr);
        Cursor."Lease Owner" := ApprovalId;
        Cursor."Lease Until" := CurrentDateTime() + 900000;
        Cursor.Modify();
        Commit();
    end;

    local procedure SaveNextPage(Setup: Record "Maventa Setup ori"; NextPage: Integer; WindowEnd: Text)
    var
        Cursor: Record "Maventa Poll Cursor ori";
    begin
        Cursor.ReadIsolation := IsolationLevel::UpdLock;
        Cursor.Get(Setup.Code, StreamTok);
        Cursor."Next Page" := NextPage;
        Evaluate(Cursor."Window End", WindowEnd, 9);
        Cursor."Lease Until" := CurrentDateTime() + 900000;
        Cursor.Modify();
        Commit();
    end;

    local procedure CompleteWindow(Setup: Record "Maventa Setup ori"; CompletedThrough: DateTime)
    var
        Cursor: Record "Maventa Poll Cursor ori";
    begin
        Cursor.ReadIsolation := IsolationLevel::UpdLock;
        Cursor.Get(Setup.Code, StreamTok);
        if CompletedThrough > Cursor."Completed Through" then
            Cursor."Completed Through" := CompletedThrough;
        Cursor."Window End" := CompletedThrough;
        Cursor."Next Page" := 0;
        Cursor.Modify();
        Commit();
    end;

    local procedure ReleaseLease(Setup: Record "Maventa Setup ori")
    var
        Cursor: Record "Maventa Poll Cursor ori";
    begin
        Cursor.ReadIsolation := IsolationLevel::UpdLock;
        Cursor.Get(Setup.Code, StreamTok);
        Clear(Cursor."Lease Owner");
        Cursor."Lease Until" := 0DT;
        Cursor.Modify();
        Commit();
    end;
}
