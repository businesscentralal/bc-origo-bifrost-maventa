namespace Origo.Bifrost.Maventa;

using Microsoft.Sales.History;
using Origo.Bifrost;
using System.Security.Encryption;
using System.Utilities;

/// <summary>Freezes a posted document and its route before approval, and reconciles uncertain sends by the persisted invoice UUID.</summary>
codeunit 10075955 "Maventa Send Mgt ori"
{
    Access = Internal;

    var
        Refusal: Codeunit "Maventa Refusal ori";
        Parts: Codeunit "Maventa Contract Parts ori";
        Tokens: Codeunit "Maventa Token ori";
        ApprovalMgt: Codeunit "Maventa Approval Mgt ori";
        Http: Codeunit "Maventa HTTP ori";
        AllowedFieldsTok: Label '|connectionCode|sourceRecordId|stagingId|fileName|format|recipientAddress|recipientOperator|disabledRoutes|approvalId|', Locked = true;
        InvalidSourceErr: Label 'Select an accessible posted sales invoice or credit memo in this company. Nothing was sent.', Comment = 'is-IS=Veldu aðgengilegan bókaðan sölureikning eða kreditreikning í þessu fyrirtæki. Ekkert var sent.';
        InvalidFileErr: Label 'Stage an owned PEPPOL BIS 3.0 XML file matching this posted document, with the same file name and within the connection size limit. Nothing was sent.', Comment = 'is-IS=Settu eigin PEPPOL BIS 3.0 XML-skrá sem passar við bókaða skjalið í millivistun, með sama skráarheiti og innan stærðarmarka tengingar. Ekkert var sent.';
        ChangedErr: Label 'This document already has an immutable send intent. Use its original request and approval; changed bytes, recipient, route, account or source are refused.', Comment = 'is-IS=Þetta skjal hefur þegar óbreytanlega sendingarbeiðni. Notaðu upphaflegu beiðnina og samþykktina; breyttum gögnum, viðtakanda, leið, reikningi eða uppruna er hafnað.';
        ApprovalErr: Label 'The approval does not belong to this send intent. Prepare the document first and have a person approve its exact request.', Comment = 'is-IS=Samþykktin tilheyrir ekki þessari sendingarbeiðni. Undirbúðu skjalið fyrst og láttu einstakling samþykkja nákvæma beiðni.';
        SummaryLbl: Label 'Send %1 to %2 via %3. Review the posted document, file hash and disabled routes before approving. Provider charges may apply.', Comment = '%1 = document number, %2 = recipient address, %3 = operator, is-IS=Senda %1 til %2 um %3. Farðu yfir bókaða skjalið, hakkgildi skrár og óvirkar leiðir áður en þú samþykkir. Gjöld þjónustuveitanda geta fallið til.';

    /// <summary>Validates all local inputs, prepares an approval or sends/reconciles only its frozen content.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Exchange Entry ori", 'RIM')]
    procedure Execute(var Argument: Record "Message Argument ori") Result: JsonObject
    var
        Setup: Record "Maventa Setup ori";
        Exchange: Record "Maventa Exchange Entry ori";
        Approval: Record "Maventa Approval ori";
        Blob: Codeunit "Temp Blob";
        Staging: Codeunit "Blob Staging ori";
        SourceId: RecordId;
        Request: JsonObject;
        Canonical: JsonObject;
        StagingId: Guid;
        ApprovalId: Guid;
        ConnectionCode: Code[20];
        FileName: Text;
        Kind: Text;
        Number: Text;
        Currency: Text;
        CanonicalText: Text;
        ExistingText: Text;
        Duplicate: Boolean;
        SendWrite: Boolean;
        InStr: InStream;
        OutStr: OutStream;
    begin
        Tokens.CheckSendCapability();
        Request := Argument.GetRequestJson();
        ValidateRequest(Request, ConnectionCode, SourceId, StagingId, ApprovalId, FileName, Kind, Number, Currency);
        Parts.RequireConfigured(ConnectionCode, Setup);
        Canonical := CanonicalRequest(Request, ConnectionCode, SourceId, StagingId);
        Canonical.WriteTo(CanonicalText);

        // Lock the existing connection as the serialization anchor, including when no intent exists yet.
        Setup.ReadIsolation := IsolationLevel::UpdLock;
        Setup.LockTable();
        Setup.Get(ConnectionCode);
        Exchange.ReadIsolation := IsolationLevel::UpdLock;
        Exchange.SetRange("Connection Code", ConnectionCode);
        Exchange.SetRange("Source Record Id", SourceId);
        if Exchange.FindFirst() then begin
            Duplicate := true;
            Exchange.CalcFields("Route Snapshot", Payload);
            Exchange."Route Snapshot".CreateInStream(InStr, TextEncoding::UTF8);
            InStr.ReadText(ExistingText);
            if (ExistingText <> CanonicalText) or (Exchange.Environment <> Setup.Environment) or
               (Exchange."Provider Company Id" <> Setup."Company Reference") or (Exchange.SystemCreatedBy <> UserSecurityId()) then
                Error(ChangedErr);
            if Staging.Exists(StagingId) then begin
                ReadFile(StagingId, FileName, Kind, Number, Currency, Setup."Max File Bytes", Blob);
                if Hash(Blob) <> Exchange."Payload SHA256" then
                    Error(ChangedErr);
            end;
            // An unsent intent of a deleted connection must not hand out an approval id that can never be used.
            if IsNullGuid(ApprovalId) and (Exchange.State = Exchange.State::Prepared) then
                if Approval.Get(Exchange."Approval Id") then
                    ApprovalMgt.CheckConnection(Approval);
        end else begin
            if not IsNullGuid(ApprovalId) then
                Error(ApprovalErr);
            ReadFile(StagingId, FileName, Kind, Number, Currency, Setup."Max File Bytes", Blob);
            Exchange.Init();
            Exchange."Entry Id" := CreateGuid();
            Exchange."Connection Code" := ConnectionCode;
            Exchange.Environment := Setup.Environment;
            Exchange."Provider Company Id" := Setup."Company Reference";
            Exchange."Provider Document Id" := CreateGuid();
            Exchange.Direction := 'SENT';
            Exchange."Document Kind" := CopyStr(Kind, 1, MaxStrLen(Exchange."Document Kind"));
            Exchange."Source Record Id" := SourceId;
            Exchange."Payload SHA256" := Hash(Blob);
            Blob.CreateInStream(InStr);
            Exchange.Payload.CreateOutStream(OutStr);
            CopyStream(OutStr, InStr);
            Exchange."Route Snapshot".CreateOutStream(OutStr, TextEncoding::UTF8);
            OutStr.WriteText(CanonicalText);
            Exchange.State := Exchange.State::Prepared;
            Exchange."External Reference" := CopyStr(Number, 1, MaxStrLen(Exchange."External Reference"));
            Exchange."File Name" := CopyStr(FileName, 1, MaxStrLen(Exchange."File Name"));
            Exchange."Content Type" := 'application/xml';
            Exchange."Request Id" := Argument.ID;
            CanonicalText := ApprovalPayload(Exchange, Canonical);
            Exchange."Approval Id" := ApprovalMgt.CreatePending(false, ConnectionCode, 'Maventa.Invoice.Send', Argument.ID,
                CopyStr(StrSubstNo(SummaryLbl, Number, Request.GetText('recipientAddress'), Request.GetText('recipientOperator')), 1, 250), CanonicalText);
            Exchange.Insert();
            // The intent owns the exact bytes taken by ReadFile in this same transaction.
        end;
        if IsNullGuid(ApprovalId) then begin
            Commit();
            exit(Answer(Exchange, Duplicate, true, false));
        end;
        if ApprovalId <> Exchange."Approval Id" then
            Error(ApprovalErr);
        CanonicalText := ApprovalPayload(Exchange, Canonical);
        SendWrite := ApprovalMgt.ConsumeOperationByApprovalId(false, 'Maventa.Invoice.Send', ApprovalId, ConnectionCode,
            CanonicalText, Setup."Timeout Milliseconds", Approval);
        if SendWrite then
            Send(Setup, Exchange)
        else
            if (Exchange.State = Exchange.State::Unknown) or
               ((Exchange.State in [Exchange.State::Prepared, Exchange.State::Sending]) and (Approval.State = Approval.State::Unknown) and
                ((Exchange."Attempted At" = 0DT) or (CurrentDateTime() > Exchange."Attempted At" + Setup."Timeout Milliseconds" + 60000))) then
                Reconcile(Setup, Exchange);
        Exchange.Get(Exchange."Entry Id");
        exit(Answer(Exchange, Duplicate, false, SendWrite));
    end;

    local procedure ValidateRequest(Request: JsonObject; var ConnectionCode: Code[20]; var SourceId: RecordId; var StagingId: Guid; var ApprovalId: Guid; var FileName: Text; var Kind: Text; var Number: Text; var Currency: Text)
    var
        Invoice: Record "Sales Invoice Header";
        Credit: Record "Sales Cr.Memo Header";
        Source: RecordRef;
        Value: JsonToken;
        Route: JsonToken;
        Routes: JsonArray;
        Seen: List of [Text];
        TextValue: Text;
    begin
        Parts.ValidateFieldNames(Request, AllowedFieldsTok);
        ConnectionCode := Parts.ParseConnectionCode(Request);
        Parts.GetText(Request, 'sourceRecordId', true, 1, 250, TextValue);
        if not Evaluate(SourceId, TextValue, 9) then
            Parts.RefuseField('sourceRecordId');
        if not (SourceId.TableNo() in [Database::"Sales Invoice Header", Database::"Sales Cr.Memo Header"]) then
            Error(InvalidSourceErr);
        Source.Open(SourceId.TableNo());
        Source.ReadIsolation := IsolationLevel::ReadCommitted;
        if not Source.ReadPermission() then
            Error(InvalidSourceErr);
        if not Source.Get(SourceId) then
            Error(InvalidSourceErr);
        if SourceId.TableNo() = Database::"Sales Invoice Header" then begin
            Source.SetTable(Invoice);
            Kind := 'Invoice';
            Number := Invoice."No.";
            Currency := Invoice."Currency Code";
        end else begin
            Source.SetTable(Credit);
            Kind := 'CreditNote';
            Number := Credit."No.";
            Currency := Credit."Currency Code";
        end;
        Source.Close();
        StagingId := GuidField(Request, 'stagingId');
        if Request.Contains('approvalId') then
            ApprovalId := GuidField(Request, 'approvalId');
        Parts.GetText(Request, 'fileName', true, 5, 250, FileName);
        if not LowerCase(FileName).EndsWith('.xml') or HasUnsafeText(FileName) or
           FileName.Contains('/') or FileName.Contains('\') or FileName.Contains('"') then
            Parts.RefuseField('fileName');
        Parts.GetText(Request, 'format', true, 11, 11, TextValue);
        if TextValue <> 'PEPPOLBIS30' then
            Parts.RefuseField('format');
        Parts.GetText(Request, 'recipientAddress', true, 1, 250, TextValue);
        if HasUnsafeText(TextValue) then
            Parts.RefuseField('recipientAddress');
        Parts.GetText(Request, 'recipientOperator', true, 1, 250, TextValue);
        if HasUnsafeText(TextValue) then
            Parts.RefuseField('recipientOperator');
        if not Request.Get('disabledRoutes', Value) then
            Parts.RefuseField('disabledRoutes');
        if not Value.IsArray() then
            Parts.RefuseField('disabledRoutes');
        Routes := Value.AsArray();
        foreach Route in Routes do begin
            if not Parts.IsTextToken(Route) then
                Parts.RefuseField('disabledRoutes');
            TextValue := Route.AsValue().AsText();
            if not (TextValue in ['email', 'print', 'einvoice']) or Seen.Contains(TextValue) then
                Parts.RefuseField('disabledRoutes');
            Seen.Add(TextValue);
        end;
    end;

    local procedure CanonicalRequest(Request: JsonObject; ConnectionCode: Code[20]; SourceId: RecordId; StagingId: Guid) Canonical: JsonObject
    var
        InputRoutes: JsonArray;
        Routes: JsonArray;
        Value: JsonToken;
        Names: List of [Text];
    begin
        Canonical.Add('connectionCode', ConnectionCode);
        Canonical.Add('sourceRecordId', Format(SourceId, 0, 9));
        Canonical.Add('stagingId', LowerCase(Format(StagingId, 0, 4)));
        Canonical.Add('fileName', Request.GetText('fileName'));
        Canonical.Add('format', Request.GetText('format'));
        Canonical.Add('recipientAddress', Request.GetText('recipientAddress'));
        Canonical.Add('recipientOperator', Request.GetText('recipientOperator'));
        InputRoutes := Request.GetArray('disabledRoutes');
        foreach Value in InputRoutes do
            Names.Add(Value.AsValue().AsText());
        if Names.Contains('email') then
            Routes.Add('email');
        if Names.Contains('print') then
            Routes.Add('print');
        if Names.Contains('einvoice') then
            Routes.Add('einvoice');
        Canonical.Add('disabledRoutes', Routes);
    end;

    local procedure GuidField(Request: JsonObject; Name: Text) Id: Guid
    var
        Value: Text;
    begin
        Parts.GetText(Request, Name, true, 36, 36, Value);
        if not Evaluate(Id, Value) then
            Parts.RefuseField(Name);
        if IsNullGuid(Id) or (LowerCase(Value) <> LowerCase(Format(Id, 0, 4))) then
            Parts.RefuseField(Name);
    end;

    local procedure HasUnsafeText(Value: Text): Boolean
    var
        i: Integer;
    begin
        for i := 1 to StrLen(Value) do
            if (Value[i] < 32) or (Value[i] = 127) then
                exit(true);
        exit(false);
    end;

    local procedure ReadFile(StagingId: Guid; FileName: Text; Kind: Text; Number: Text; Currency: Text; MaxBytes: Integer; var Blob: Codeunit "Temp Blob")
    var
        Staging: Codeunit "Blob Staging ori";
        AllowedTypes: List of [Text];
        ContentType: Text;
        StagedName: Text;
        InStr: InStream;
        Document: XmlDocument;
        Root: XmlElement;
        Node: XmlNode;
    begin
        if not Staging.Take(StagingId, Blob, ContentType, StagedName) then
            Error(InvalidFileErr);
        if StagedName <> FileName then
            Error(InvalidFileErr);
        AllowedTypes.Add('application/xml');
        AllowedTypes.Add('text/xml');
        if not Staging.NormalizeMetadata(ContentType, StagedName, AllowedTypes) then
            Error(InvalidFileErr);
        if (Blob.Length() = 0) or (MaxBytes < 1) or (MaxBytes > Http.DefaultMaxFileBytes()) or (Blob.Length() > MaxBytes) then
            Error(InvalidFileErr);
        Blob.CreateInStream(InStr);
        if not XmlDocument.ReadFrom(InStr, Document) then
            Error(InvalidFileErr);
        if not Document.GetRoot(Root) then
            Error(InvalidFileErr);
        if (Root.LocalName() <> Kind) or (Root.NamespaceUri() <> 'urn:oasis:names:specification:ubl:schema:xsd:' + Kind + '-2') then
            Error(InvalidFileErr);
        if not Root.SelectSingleNode('*[local-name()="ID" and namespace-uri()="urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2"]', Node) then
            Error(InvalidFileErr);
        if Node.AsXmlElement().InnerText() <> Number then
            Error(InvalidFileErr);
        if not Root.SelectSingleNode('*[local-name()="CustomizationID"]', Node) then
            Error(InvalidFileErr);
        if Node.AsXmlElement().InnerText() <> 'urn:cen.eu:en16931:2017#compliant#urn:fdc:peppol.eu:2017:poacc:billing:3.0' then
            Error(InvalidFileErr);
        if Currency <> '' then begin
            if not Root.SelectSingleNode('*[local-name()="DocumentCurrencyCode"]', Node) then
                Error(InvalidFileErr);
            if Node.AsXmlElement().InnerText() <> Currency then
                Error(InvalidFileErr);
        end;
    end;

    local procedure Hash(var Blob: Codeunit "Temp Blob"): Text[64]
    var
        Crypto: Codeunit "Cryptography Management";
        Algorithm: Option MD5,SHA1,SHA256,SHA384,SHA512;
        InStr: InStream;
    begin
        Blob.CreateInStream(InStr);
        exit(CopyStr(LowerCase(Crypto.GenerateHash(InStr, Algorithm::SHA256)), 1, 64));
    end;

    local procedure ApprovalPayload(Exchange: Record "Maventa Exchange Entry ori"; Request: JsonObject) Result: Text
    begin
        Request.Add('invoiceId', LowerCase(Format(Exchange."Provider Document Id", 0, 4)));
        Request.Add('payloadSHA256', Exchange."Payload SHA256");
        Request.WriteTo(Result);
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Exchange Entry ori", 'RM')]
    local procedure Send(Setup: Record "Maventa Setup ori"; var Exchange: Record "Maventa Exchange Entry ori")
    var
        AccessToken: SecretText;
        Status: Integer;
        Body: Text;
        ReasonText: Text[250];
    begin
        Exchange.LockTable();
        Exchange.Get(Exchange."Entry Id");
        Exchange.State := Exchange.State::Sending;
        Exchange."Attempted At" := CurrentDateTime();
        Exchange.Modify();
        Commit();
        // Refresh outside TryFunction: Foundation Secret Store may persist the token.
        // A token refusal leaves the committed claim for stale-claim reconciliation.
        AccessToken := Tokens.GetInvoiceToken(Exchange."Connection Code");
        Commit();
        if not TryPost(Setup, Exchange, AccessToken, Status, Body) then begin
            Outcome(Exchange, Exchange.State::Unknown, Status);
            exit;
        end;
        ReasonText := SendReason(Exchange, Body, Status);
        case Status of
            201:
                if MatchesId(Body, Exchange."Provider Document Id") then
                    Outcome(Exchange, Exchange.State::Sent, Status)
                else
                    Outcome(Exchange, Exchange.State::Unknown, Status);
            400, 401, 403, 404, 422:
                Outcome(Exchange, Exchange.State::Failed, Status, ReasonText);
            else
                Outcome(Exchange, Exchange.State::Unknown, Status, ReasonText);
        end;
    end;

    local procedure Reconcile(Setup: Record "Maventa Setup ori"; var Exchange: Record "Maventa Exchange Entry ori")
    var
        AccessToken: SecretText;
        Status: Integer;
        ActionsStatus: Integer;
        Body: Text;
        ActionsText: Text;
        ActionArray: JsonArray;
        Path: Text;
    begin
        Commit();
        AccessToken := Tokens.GetInvoiceToken(Exchange."Connection Code");
        Commit();
        Path := '/v1/invoices/' + LowerCase(Format(Exchange."Provider Document Id", 0, 4));
        if not TryRead(Setup, AccessToken, Path, Status, Body) then
            exit;
        if not TryRead(Setup, AccessToken, Path + '/actions', ActionsStatus, ActionsText) then
            exit;
        if (Status = 200) and MatchesId(Body, Exchange."Provider Document Id") and (ActionsStatus = 200) then
            if ActionArray.ReadFrom(ActionsText) then begin
                Outcome(Exchange, Exchange.State::Sent, Status);
                exit;
            end;
        if (Status <> 404) or (ActionsStatus <> 404) then
            exit;
        RetryAbsent(Setup, Exchange);
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Exchange Entry ori", 'RM')]
    local procedure RetryAbsent(Setup: Record "Maventa Setup ori"; var Exchange: Record "Maventa Exchange Entry ori")
    begin
        Exchange.LockTable();
        Exchange.Get(Exchange."Entry Id");
        if Exchange.State = Exchange.State::Sent then begin
            Commit();
            exit;
        end;
        if (Exchange.State = Exchange.State::Sending) and
           (CurrentDateTime() <= Exchange."Attempted At" + Setup."Timeout Milliseconds" + 60000) then begin
            Commit();
            exit;
        end;
        if not (Exchange.State in [Exchange.State::Unknown, Exchange.State::Sending, Exchange.State::Prepared]) then begin
            Commit();
            exit;
        end;
        Send(Setup, Exchange);
    end;

    [TryFunction]
    local procedure TryPost(Setup: Record "Maventa Setup ori"; Exchange: Record "Maventa Exchange Entry ori"; AccessToken: SecretText; var Status: Integer; var Body: Text)
    var
        Blob: Codeunit "Temp Blob";
        Route: JsonObject;
        InStr: InStream;
        OutStr: OutStream;
        RouteText: Text;
    begin
        Exchange.CalcFields(Payload, "Route Snapshot");
        Exchange.Payload.CreateInStream(InStr);
        Blob.CreateOutStream(OutStr);
        CopyStream(OutStr, InStr);
        Exchange."Route Snapshot".CreateInStream(InStr, TextEncoding::UTF8);
        InStr.ReadText(RouteText);
        Route.ReadFrom(RouteText);
        Http.SendInvoice(Setup.Environment, Blob, Exchange."File Name", Exchange."Provider Document Id", Route,
            AccessToken, Setup."Timeout Milliseconds", Status, Body);
    end;

    [TryFunction]
    local procedure TryRead(Setup: Record "Maventa Setup ori"; AccessToken: SecretText; Path: Text; var Status: Integer; var Body: Text)
    var
        Empty: SecretText;
    begin
        Http.Send(Setup.Environment, 'GET', Path, Empty, false, AccessToken, true, Setup."Timeout Milliseconds", true, '', Status, Body);
    end;

    local procedure MatchesId(Body: Text; ExpectedId: Guid): Boolean
    var
        AnswerJson: JsonObject;
        Value: JsonToken;
        Id: Guid;
    begin
        if not AnswerJson.ReadFrom(Body) then
            exit(false);
        if not AnswerJson.Get('id', Value) then
            exit(false);
        if not Parts.IsTextToken(Value) then
            exit(false);
        if not Evaluate(Id, Value.AsValue().AsText()) then
            exit(false);
        exit(Id = ExpectedId);
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Exchange Entry ori", 'RM')]
    local procedure Outcome(var Exchange: Record "Maventa Exchange Entry ori"; State: Enum "Maventa Exchange State ori"; Status: Integer)
    begin
        Outcome(Exchange, State, Status, '');
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Exchange Entry ori", 'RM')]
    local procedure Outcome(var Exchange: Record "Maventa Exchange Entry ori"; State: Enum "Maventa Exchange State ori"; Status: Integer; ReasonText: Text[250])
    var
        Approval: Record "Maventa Approval ori";
    begin
        Exchange.LockTable();
        Exchange.Get(Exchange."Entry Id");
        if not (Exchange.State in [Exchange.State::Sent, Exchange.State::Failed]) then begin
            Exchange.State := State;
            Exchange."Last HTTP Status" := Status;
            Exchange."Error Code" := '';
            if State = Exchange.State::Unknown then
                Exchange."Error Code" := 'RECONCILE_BY_UUID';
            if State = Exchange.State::Failed then
                Exchange."Error Code" := 'PROVIDER_REFUSED';
            Exchange.Modify();
        end;
        Commit();
        case Exchange.State of
            Exchange.State::Sent:
                ApprovalMgt.RecordOperationOutcome(false, 'Maventa.Invoice.Send', Exchange."Approval Id", Approval.State::Completed, Exchange."Last HTTP Status", ReasonText, Approval);
            Exchange.State::Failed:
                ApprovalMgt.RecordOperationOutcome(false, 'Maventa.Invoice.Send', Exchange."Approval Id", Approval.State::Failed, Exchange."Last HTTP Status", ReasonText, Approval);
            Exchange.State::Unknown:
                ApprovalMgt.RecordOperationOutcome(false, 'Maventa.Invoice.Send', Exchange."Approval Id", Approval.State::Unknown, Exchange."Last HTTP Status", ReasonText, Approval);
        end;
    end;

    local procedure SendReason(Exchange: Record "Maventa Exchange Entry ori"; Body: Text; Status: Integer): Text[250]
    var
        XmlContent: BigText;
        Request: JsonObject;
        Stream: InStream;
        XmlText: Text;
        RouteText: Text;
    begin
        if (Status < 400) or (Status > 499) then
            exit('');
        Exchange.CalcFields(Payload, "Route Snapshot");
        Exchange.Payload.CreateInStream(Stream, TextEncoding::UTF8);
        XmlContent.Read(Stream);
        XmlContent.GetSubText(XmlText, 1);
        Exchange."Route Snapshot".CreateInStream(Stream, TextEncoding::UTF8);
        Stream.ReadText(RouteText);
        Request.ReadFrom(RouteText);
        Request.Replace('fileName', Exchange."File Name");
        Request.Add('documentNumber', Exchange."External Reference");
        Request.Add('uuid', LowerCase(Format(Exchange."Provider Document Id", 0, 4)));
        exit(Refusal.Reason(Body, Status, Request, XmlText, true));
    end;

    local procedure Answer(Exchange: Record "Maventa Exchange Entry ori"; Duplicate: Boolean; ApprovalRequired: Boolean; Fresh: Boolean) Result: JsonObject
    var
        Approval: Record "Maventa Approval ori";
    begin
        Result.Add('exchangeEntryId', LowerCase(Format(Exchange."Entry Id", 0, 4)));
        Result.Add('invoiceId', LowerCase(Format(Exchange."Provider Document Id", 0, 4)));
        Result.Add('state', Exchange.State.Names().Get(Exchange.State.Ordinals().IndexOf(Exchange.State.AsInteger())));
        Result.Add('duplicate', Duplicate);
        Result.Add('approvalId', LowerCase(Format(Exchange."Approval Id", 0, 4)));
        Result.Add('approvalRequired', ApprovalRequired);
        if Approval.Get(Exchange."Approval Id") then
            if (Approval."Outcome HTTP Status" >= 400) and (Approval."Outcome HTTP Status" <= 499) then begin
                Result.Add('httpStatus', Approval."Outcome HTTP Status");
                Result.Add('reason', Refusal.Display(Approval."Refusal Reason", Approval."Outcome HTTP Status", Fresh));
            end;
    end;
}
