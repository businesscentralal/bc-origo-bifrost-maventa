namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>Prepare a person-approved vendor link or reconcile its recorded outcome.</summary>
codeunit 10076406 "Mav Vendor Link Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;
    TableNo = "Message Argument ori";

    trigger OnRun()
    begin
        Perform(Rec);
    end;

    var
        Parts: Codeunit "Maventa Contract Parts ori";
        LinkFailedErr: Label 'The approved Maventa vendor link failed (HTTP %1, %2). Prepare a new request and obtain a new approval before trying again.', Comment = '%1 = recorded HTTP status, %2 = sanitized refusal, is-IS=Samþykkt Maventa-tenging hugbúnaðar mistókst (HTTP %1, %2). Undirbúðu nýja beiðni og fáðu nýja samþykkt áður en þú reynir aftur.';
        DescriptionLbl: Label 'Prepare a person-approved vendor link or reconcile its recorded outcome.', Comment = 'is-IS=Undirbúa tengingu hugbúnaðar til samþykktar eða samræma skráða niðurstöðu.';
        CapabilityNextStepLbl: Label 'Assign the customer capability of this type.', Comment = 'is-IS=Úthlutaðu viðskiptavinaheimild fyrir þessa tegund.';
        KeywordsLbl: Label 'Maventa connection, vendor, authorization, link status', Comment = 'is-IS=Maventa-tenging, hugbúnaður, heimild, tengistaða';

    /// <summary>Checks the actual customer capability before secrets or HTTP.</summary>
    procedure IsEnabled(): Boolean
    var
        TokenMgt: Codeunit "Maventa Token ori";
    begin
        exit(TokenMgt.HasCustomerCapability());
    end;

    /// <summary>Returns the customer connection filter table.</summary>
    procedure GetFilterTableNo(): Integer
    begin
        exit(Database::"Maventa Setup ori");
    end;

    /// <summary>Describes this operation in the current language.</summary>
    procedure GetDescription(): Text[250]
    begin
        exit(DescriptionLbl);
    end;

    /// <summary>Returns search terms in the current language.</summary>
    procedure GetKeywords(): Text
    begin
        exit(KeywordsLbl);
    end;

    /// <summary>Explains when to select this operation.</summary>
    procedure GetSelectionDescription(): Text
    begin
        exit(DescriptionLbl);
    end;

    /// <summary>Read operations are Outbound; linking is Inbound.</summary>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit(Enum::"Msg Direction ori"::Inbound);
    end;

    /// <summary>Executes under Foundation charging and licensing, returning structured errors.</summary>
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    begin
        Argument.AssertIsLicensed();
        Argument.AssertVersion1();
        if not IsEnabled() then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PermissionDenied, DescriptionLbl, '', '', '', CapabilityNextStepLbl);
            exit;
        end;
        Commit(); // Vendor.Link always commits, including an Omit Commit dispatch.
        if not Codeunit.Run(Codeunit::"Mav Vendor Link Impl ori", Argument) then
            Argument.RespondWithLastError();
    end;

    local procedure Perform(var Argument: Record "Message Argument ori")
    var
        Request: JsonObject;
        Result: JsonObject;
        Response: JsonObject;
        ConnectionCode: Code[20];
        ApprovalId: Guid;
    begin
        Request := Argument.GetRequestJson();
        Parts.ValidateRequest(Request, true, ConnectionCode, ApprovalId);
        Result := Link(Argument, ConnectionCode, ApprovalId);
        Response.Add('status', 'Success');
        Response.Add('result', Result);
        Argument.SetResponseJson(Response);
    end;

    /// <summary>Returns the envelope chapter of the runtime contract.</summary>
    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    begin
        exit(Parts.GetEnvelope(true, Envelope));
    end;

    /// <summary>Returns the target chapter of the runtime contract.</summary>
    procedure GetTarget(var Target: JsonArray): Boolean
    begin
        exit(Parts.GetTarget(true, Target));
    end;

    /// <summary>Returns the parameters chapter of the runtime contract.</summary>
    procedure GetParameters(var Parameters: JsonArray): Boolean
    begin
        exit(Parts.GetParameters(true, Parameters));
    end;

    /// <summary>Returns the response chapter of the runtime contract.</summary>
    procedure GetResponse(var Response: JsonObject): Boolean
    begin
        exit(Parts.GetResponse(true, Response));
    end;

    /// <summary>Returns the errors chapter of the runtime contract.</summary>
    procedure GetErrors(var Errors: JsonArray): Boolean
    begin
        exit(Parts.GetErrors(true, Errors));
    end;

    /// <summary>Returns the effect chapter of the runtime contract.</summary>
    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        exit(Parts.GetEffect(true, Effect));
    end;

    /// <summary>Returns the metering chapter of the runtime contract.</summary>
    procedure GetMetering(var Metering: JsonObject): Boolean
    begin
        exit(Parts.GetMetering(true, Metering));
    end;

    /// <summary>Returns the related chapter of the runtime contract.</summary>
    procedure GetRelated(var Related: JsonArray): Boolean
    begin
        exit(Parts.GetRelated(true, Related));
    end;

    /// <summary>Returns the workflow chapter of the runtime contract.</summary>
    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    begin
        exit(Parts.GetWorkflow(true, Workflow));
    end;

    /// <summary>Returns the examples chapter of the runtime contract.</summary>
    procedure GetExamples(var Examples: JsonArray): Boolean
    begin
        exit(Parts.GetExamples(true, Examples));
    end;

    /// <summary>Returns the overview chapter of the runtime contract.</summary>
    procedure GetOverview(var Overview: Text): Boolean
    begin
        exit(Parts.GetOverview(true, Overview));
    end;

    /// <summary>Returns the notes chapter of the runtime contract.</summary>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        exit(Parts.GetNotes(true, Notes));
    end;

    local procedure Link(var Argument: Record "Message Argument ori"; ConnectionCode: Code[20]; ApprovalId: Guid) Result: JsonObject
    var
        Setup: Record "Maventa Setup ori";
        Approval: Record "Maventa Approval ori";
        ApprovalMgt: Codeunit "Maventa Approval Mgt ori";
        TokenMgt: Codeunit "Maventa Token ori";
        Refusal: Codeunit "Maventa Refusal ori";
        ReasonText: Text[250];
        Canonical: JsonObject;
        CanonicalText: Text;
        ResponseBody: Text;
        StatusCode: Integer;
        SendWrite: Boolean;
        AccessToken: SecretText;
        SummaryLbl: Label 'Link the configured vendor to this Maventa account. Provider charges may apply.', Comment = 'is-IS=Tengja uppsettan hugbúnað við þennan Maventa-reikning. Gjöld þjónustuveitanda geta fallið til.';
    begin
        TokenMgt.CheckCapability(false);
        Parts.RequireConfigured(ConnectionCode, Setup);
        Canonical.Add('connectionCode', ConnectionCode);
        Canonical.WriteTo(CanonicalText);
        if IsNullGuid(ApprovalId) then begin
            ApprovalId := ApprovalMgt.CreatePending(false, ConnectionCode, 'Maventa.Vendor.Link', Argument.ID, SummaryLbl, CanonicalText);
            Approval.SetRange("Approval Id", ApprovalId);
            Result.Add('approvalRequired', true);
            Result.Add('approvalId', LowerCase(Format(ApprovalId, 0, 4)));
            Result.Add('pageReference', GetUrl(ClientType::Web, CompanyName(), ObjectType::Page, Page::"Maventa Approvals ori", Approval, true));
            Result.Add('linked', false);
            Result.Add('status', 'PendingApproval');
            exit;
        end;
        SendWrite := ApprovalMgt.ConsumeByApprovalId(ApprovalId, ConnectionCode, CanonicalText, Setup."Timeout Milliseconds", Approval);
        if SendWrite or (Approval.State = Approval.State::Unknown) then begin
            AccessToken := TokenMgt.GetToken(false, ConnectionCode, 'company:write');
            Commit(); // A token refresh writes cache metadata; no database transaction is held across the provider write or reconciliation read.
        end;
        if SendWrite then begin
            Parts.RequireConfigured(ConnectionCode, Setup);
            if (Approval."Credential Revision" <> TokenMgt.GetCredentialRevision(false, ConnectionCode)) or not ApprovalMgt.ConnectionMatches(Approval) then begin
                ApprovalMgt.RecordOutcome(ApprovalId, Approval.State::Failed, 0, Approval);
                Error(LinkFailedErr, 0, '');
            end;
            if not TryWrite(Setup, AccessToken, 'POST', StatusCode, ResponseBody) then
                ApprovalMgt.RecordOutcome(ApprovalId, Approval.State::Unknown, StatusCode, Approval)
            else begin
                ReasonText := Refusal.Reason(ResponseBody, StatusCode, Canonical, '', false);
                Clear(ResponseBody);
                case StatusCode of
                    201:
                        ApprovalMgt.RecordOutcome(ApprovalId, Approval.State::Completed, StatusCode, Approval);
                    400, 401, 403, 404, 409, 422:
                        ApprovalMgt.RecordOperationOutcome(false, 'Maventa.Vendor.Link', ApprovalId, Approval.State::Failed, StatusCode, ReasonText, Approval);
                    else
                        ApprovalMgt.RecordOutcome(ApprovalId, Approval.State::Unknown, StatusCode, Approval);
                end;
            end;
        end;
        if Approval.State = Approval.State::Unknown then
            Reconcile(Setup, AccessToken, Approval);
        if Approval.State = Approval.State::Failed then
            Error(LinkFailedErr, Approval."Outcome HTTP Status", Refusal.Display(Approval."Refusal Reason", Approval."Outcome HTTP Status", SendWrite));
        Result.Add('linked', Approval.State = Approval.State::Completed);
        case Approval.State of
            Approval.State::Completed:
                Result.Add('status', 'Linked');
            Approval.State::Consumed:
                Result.Add('status', 'InProgress');
            else
                Result.Add('status', 'Unknown');
        end;
    end;

    local procedure Reconcile(Setup: Record "Maventa Setup ori"; AccessToken: SecretText; var Approval: Record "Maventa Approval ori")
    var
        ApprovalMgt: Codeunit "Maventa Approval Mgt ori";
        Status: Text;
    begin
        if not TryVendorStatus(Setup, AccessToken, Status) then
            exit;
        case Status of
            'Linked':
                ApprovalMgt.RecordOutcome(Approval."Approval Id", Approval.State::Completed, Approval."Outcome HTTP Status", Approval);
            'NotLinked':
                ApprovalMgt.RecordOutcome(Approval."Approval Id", Approval.State::Failed, Approval."Outcome HTTP Status", Approval);
        end;
    end;

    [TryFunction]
    local procedure TryVendorStatus(Setup: Record "Maventa Setup ori"; AccessToken: SecretText; var Status: Text)
    var
        Answer: JsonObject;
    begin
        Answer := Parts.Read(Setup, AccessToken, '/v1/company/vendors');
        Status := Parts.VendorStatus(Answer);
    end;

    [TryFunction]
    local procedure TryWrite(Setup: Record "Maventa Setup ori"; AccessToken: SecretText; Method: Text; var StatusCode: Integer; var ResponseBody: Text)
    var
        Http: Codeunit "Maventa HTTP ori";
        EmptyBody: SecretText;
    begin
        Http.Send(Setup.Environment, Method, '/v1/company/vendors', EmptyBody, false, AccessToken, true, Setup."Timeout Milliseconds", false, '', StatusCode, ResponseBody);
    end;

    /// <summary>Person-only unlink. One DELETE, no automatic resend, followed by a bounded live status read.</summary>
    internal procedure Unlink(ConnectionCode: Code[20])
    var
        Setup: Record "Maventa Setup ori";
        TokenMgt: Codeunit "Maventa Token ori";
        AccessToken: SecretText;
        ResponseBody: Text;
        Status: Text;
        HttpStatus: Integer;
        ConfirmLbl: Label 'Unlink vendor %1 from Maventa account %2? Other integrations may depend on this link.', Comment = '%1 = vendor secret reference, %2 = configured account reference, is-IS=Aftengja hugbúnað %1 frá Maventa-reikningi %2? Aðrar tengingar geta verið háðar þessari tengingu.';
        PersonErr: Label 'Only a person can unlink the vendor on Maventa Setup.', Comment = 'is-IS=Aðeins einstaklingur getur aftengt hugbúnað í Uppsetningu Maventa.';
        StatusLbl: Label 'Vendor link status: %1. Refresh later to read the current status.', Comment = '%1 = allowlisted status, is-IS=Tengistaða hugbúnaðar: %1. Uppfærðu síðar til að lesa núverandi stöðu.';
        RefusedLbl: Label 'Maventa refused unlink (HTTP %1). Nothing was retried. Check the connection before trying again.', Comment = '%1 = HTTP status, is-IS=Maventa hafnaði aftengingu (HTTP %1). Ekkert var reynt aftur. Athugaðu tenginguna áður en þú reynir aftur.';
    begin
        TokenMgt.CheckCapability(false);
        if not GuiAllowed() then
            Error(PersonErr);
        Parts.RequireConfigured(ConnectionCode, Setup);
        if not Confirm(ConfirmLbl, false, Setup."Vendor Secret Code", Format(Setup."Company Reference", 0, 4)) then
            exit;
        AccessToken := TokenMgt.GetToken(false, ConnectionCode, 'company:write');
        Commit(); // No database transaction is held across the external write.
        if TryWrite(Setup, AccessToken, 'DELETE', HttpStatus, ResponseBody) then
            if HttpStatus in [400, 401, 403, 404, 409, 422] then
                Error(RefusedLbl, HttpStatus);
        Status := 'Unknown';
        if not TryVendorStatus(Setup, AccessToken, Status) then
            Status := 'Unknown';
        Message(StatusLbl, Status);
    end;
}
