namespace Origo.Bifrost.Maventa;

using System.Security.Encryption;

/// <summary>
/// Creates, approves, refuses and consumes payload-bound Maventa approvals. A pending approval is created only for a validated,
/// immutable canonical request (a JSON object); its SHA-256, connection record, operation and credential revision are fixed at creation.
/// Approve and Refuse are person-only: they run from the Maventa Approvals page, check the capability of the connection kind and
/// ask the person to confirm. Consume refuses a changed payload, changed credentials, a connection that was
/// deleted and created again, an expired or unapproved approval. Deleting a connection closes its open approvals as Expired.
/// </summary>
codeunit 10075953 "Maventa Approval Mgt ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        MaventaToken: Codeunit "Maventa Token ori";
        CustomerKindTok: Label 'CUSTOMER', Locked = true;
        PartnerKindTok: Label 'PARTNER', Locked = true;
        OperationMissingErr: Label 'An approval needs an operation.', Comment = 'is-IS=Samþykkt þarf aðgerð.';
        RequestIdMissingErr: Label 'An approval needs a request id.', Comment = 'is-IS=Samþykkt þarf auðkenni beiðni.';
        CanonicalInvalidErr: Label 'An approval needs a validated request as a JSON object. Nothing was created.', Comment = 'is-IS=Samþykkt þarf staðfesta beiðni sem JSON-hlut. Ekkert var stofnað.';
        DuplicateChangedErr: Label 'Request %1 already has an approval for %2 with a different payload. Create a new request instead of changing an approved one.', Comment = '%1 = request id, %2 = operation, is-IS=Beiðnin %1 er nú þegar með samþykkt fyrir %2 með öðrum gögnum. Stofnaðu nýja beiðni í stað þess að breyta samþykktri beiðni.';
        NotFoundErr: Label 'The approval was not found. Create the request again.', Comment = 'is-IS=Samþykktin fannst ekki. Stofnaðu beiðnina aftur.';
        NotPendingErr: Label 'Only a pending approval can be approved or refused. This approval is %1.', Comment = '%1 = state, is-IS=Aðeins er hægt að samþykkja eða hafna samþykkt í bið. Þessi samþykkt er %1.';
        ExpiredErr: Label 'The approval has expired. Approvals are valid for 15 minutes; create the request again.', Comment = 'is-IS=Samþykktin er útrunnin. Samþykktir gilda í 15 mínútur; stofnaðu beiðnina aftur.';
        CredentialChangedErr: Label 'The credentials of connection %1 changed after the approval was created. Create the request again.', Comment = '%1 = connection code, is-IS=Auðkenni tengingarinnar %1 breyttust eftir að samþykktin var stofnuð. Stofnaðu beiðnina aftur.';
        ConnectionReplacedErr: Label 'Connection %1 was deleted and created again after the approval was created. Create the request again.', Comment = '%1 = connection code, is-IS=Tengingunni %1 var eytt og hún stofnuð aftur eftir að samþykktin var stofnuð. Stofnaðu beiðnina aftur.';
        PayloadChangedErr: Label 'The request does not match the approved payload. Nothing was sent; create the request again.', Comment = 'is-IS=Beiðnin passar ekki við samþykkt gögn. Ekkert var sent; stofnaðu beiðnina aftur.';
        NotApprovedErr: Label 'The request has no valid approval (state %1). A person with the capability for this connection must approve it on the Maventa Approvals page first.', Comment = '%1 = state, is-IS=Beiðnin hefur ekki gilda samþykkt (staða %1). Einstaklingur með heimild fyrir þessa tengingu verður fyrst að samþykkja hana á síðunni Maventa-samþykktir.';
        ConfirmApproveQst: Label 'Approve this Maventa request?\\%1\\Operation: %2, connection: %3. The approval is valid for this exact request only.', Comment = '%1 = summary, %2 = operation, %3 = connection code, is-IS=Samþykkja þessa Maventa-beiðni?\\%1\\Aðgerð: %2, tenging: %3. Samþykktin gildir aðeins fyrir nákvæmlega þessa beiðni.';
        RejectedErr: Label 'The approval was not confirmed. Nothing changed.', Comment = 'is-IS=Samþykktin var ekki staðfest. Engu var breytt.';
        UnresolvedCreateErr: Label 'A previous create for this partner is still in progress or unknown. Resolve it on Maventa Approvals before preparing another request.', Comment = 'is-IS=Fyrri stofnun fyrir þennan samstarfsaðila er enn í vinnslu eða óviss. Leystu hana á síðunni Maventa-samþykktir áður en önnur beiðni er undirbúin.';
        NotPersonErr: Label 'Only a person can approve or refuse a Maventa request, on the Maventa Approvals page.', Comment = 'is-IS=Aðeins einstaklingur getur samþykkt eða hafnað Maventa-beiðni, á síðunni Maventa-samþykktir.';

    /// <summary>The connection kind text of customer connections.</summary>
    /// <returns>Text. CUSTOMER.</returns>
    procedure CustomerKind(): Text[10]
    begin
        exit(CustomerKindTok);
    end;

    /// <summary>The connection kind text of partner connections.</summary>
    /// <returns>Text. PARTNER.</returns>
    procedure PartnerKind(): Text[10]
    begin
        exit(PartnerKindTok);
    end;

    /// <summary>The validity of an approval: 15 minutes.</summary>
    /// <returns>Integer. 900000 milliseconds.</returns>
    procedure ValidityMs(): Integer
    begin
        exit(15 * 60 * 1000);
    end;

    /// <summary>
    /// Creates a pending approval for a validated request, or returns the existing one for the same request with the same payload.
    /// The same request id with a different payload is refused.
    /// </summary>
    /// <param name="Partner">True for a partner connection.</param>
    /// <param name="ConnectionCode">The connection code; it must exist.</param>
    /// <param name="Operation">The Maventa operation.</param>
    /// <param name="RequestId">The id of the request.</param>
    /// <param name="Summary">What the request does, shown to the approver.</param>
    /// <param name="CanonicalRequest">The validated request as a canonical JSON object.</param>
    /// <returns>Guid. The approval id.</returns>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Approval ori", 'RIM')]
    procedure CreatePending(Partner: Boolean; ConnectionCode: Code[20]; Operation: Text[100]; RequestId: Guid; Summary: Text[250]; CanonicalRequest: Text): Guid
    var
        Approval: Record "Maventa Approval ori";
        Payload: JsonObject;
        OutStr: OutStream;
        Hash: Text[64];
        Revision: Integer;
    begin
        CheckOperationCapability(Partner, Operation);
        if Partner then
            LockPartner(ConnectionCode);
        if Operation = '' then
            Error(OperationMissingErr);
        if IsNullGuid(RequestId) then
            Error(RequestIdMissingErr);
        if CanonicalRequest = '' then
            Error(CanonicalInvalidErr);
        if not Payload.ReadFrom(CanonicalRequest) then
            Error(CanonicalInvalidErr);
        Revision := MaventaToken.GetCredentialRevision(Partner, ConnectionCode);
        Hash := PayloadHash(CanonicalRequest);

        Approval.ReadIsolation := IsolationLevel::UpdLock;
        Approval.SetRange("Request Id", RequestId);
        Approval.SetRange(Operation, Operation);
        Approval.SetRange("Connection Kind", KindText(Partner));
        Approval.SetRange("Connection Code", ConnectionCode);
        if Approval.FindFirst() then begin
            CheckConnection(Approval);
            if Approval."Payload SHA256" <> Hash then
                Error(DuplicateChangedErr, Format(RequestId, 0, 4), Operation);
            exit(Approval."Approval Id");
        end;

        if Partner and (Operation in ['Maventa.PartnerCompany.Create', 'Maventa.PartnerUser.Create']) then
            CheckUnresolvedCreate(ConnectionCode, Operation, RequestId);

        Approval.Init();
        Approval."Approval Id" := CreateGuid();
        Approval."Connection Kind" := KindText(Partner);
        Approval."Connection Code" := ConnectionCode;
        Approval.Operation := Operation;
        Approval."Request Id" := RequestId;
        Approval.Summary := Summary;
        Approval."Payload SHA256" := Hash;
        Approval."Credential Revision" := Revision;
        Approval."Connection SystemId" := MaventaToken.GetConnectionSystemId(Partner, ConnectionCode);
        Approval.State := Approval.State::Pending;
        Approval."Expires At" := ApprovalClock() + ValidityMs();
        Approval."Canonical Request".CreateOutStream(OutStr, TextEncoding::UTF8);
        OutStr.WriteText(CanonicalRequest);
        Approval.Insert();
        exit(Approval."Approval Id");
    end;

    /// <summary>
    /// Approves a pending approval as the current person: checks the capability of the connection kind, the expiry and the credential
    /// revision, then asks the person to confirm. Runs only with a user interface; never from a message or a background session.
    /// </summary>
    /// <param name="ApprovalId">The approval id.</param>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Approval ori", 'RM')]
    procedure Approve(ApprovalId: Guid)
    var
        Approval: Record "Maventa Approval ori";
    begin
        if not GuiAllowed() then
            Error(NotPersonErr);
        GetPendingForPerson(ApprovalId, Approval);
        if not Confirm(ConfirmApproveQst, false, Approval.Summary, Approval.Operation, Approval."Connection Code") then
            Error(RejectedErr);
        Approval.State := Approval.State::Approved;
        Approval."Approved By" := UserSecurityId();
        Approval."Approved At" := ApprovalClock();
        Approval.Modify();
    end;

    /// <summary>Refuses a pending approval as the current person, after the same capability check as Approve.</summary>
    /// <param name="ApprovalId">The approval id.</param>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Approval ori", 'RM')]
    procedure Refuse(ApprovalId: Guid)
    var
        Approval: Record "Maventa Approval ori";
    begin
        if not GuiAllowed() then
            Error(NotPersonErr);
        GetPendingForPerson(ApprovalId, Approval);
        Approval.State := Approval.State::Refused;
        Approval."Approved By" := UserSecurityId();
        Approval."Approved At" := ApprovalClock();
        Approval.Modify();
    end;

    /// <summary>
    /// Consumes the approval of a request just before its provider write. The approval must be Approved, not expired, for the same
    /// connection revision and for exactly the same canonical request. A consumed approval cannot be used again.
    /// </summary>
    /// <param name="Partner">True for a partner connection.</param>
    /// <param name="ConnectionCode">The connection code.</param>
    /// <param name="Operation">The Maventa operation.</param>
    /// <param name="RequestId">The id of the request.</param>
    /// <param name="CanonicalRequest">The canonical request about to be sent.</param>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Approval ori", 'RM')]
    procedure Consume(Partner: Boolean; ConnectionCode: Code[20]; Operation: Text[100]; RequestId: Guid; CanonicalRequest: Text)
    var
        Approval: Record "Maventa Approval ori";
    begin
        Approval.ReadIsolation := IsolationLevel::UpdLock;
        Approval.SetRange("Request Id", RequestId);
        Approval.SetRange(Operation, Operation);
        Approval.SetRange("Connection Kind", KindText(Partner));
        Approval.SetRange("Connection Code", ConnectionCode);
        if not Approval.FindFirst() then
            Error(NotApprovedErr, Format(Enum::"Maventa Approval State ori"::Pending));
        if Approval.State <> Approval.State::Approved then
            Error(NotApprovedErr, Format(Approval.State));
        if ApprovalClock() > Approval."Expires At" then
            Error(ExpiredErr);
        CheckConnection(Approval);
        if Approval."Credential Revision" <> MaventaToken.GetCredentialRevision(Partner, ConnectionCode) then
            Error(CredentialChangedErr, ConnectionCode);
        if Approval."Payload SHA256" <> PayloadHash(CanonicalRequest) then
            Error(PayloadChangedErr);
        Approval.State := Approval.State::Consumed;
        Approval.Modify();
    end;

    /// <summary>Returns the lower-case hexadecimal SHA-256 of a canonical request.</summary>
    /// <param name="CanonicalRequest">The canonical request.</param>
    /// <returns>Text[64]. The hash.</returns>
    procedure PayloadHash(CanonicalRequest: Text): Text[64]
    var
        CryptographyManagement: Codeunit "Cryptography Management";
        HashAlgorithmType: Option MD5,SHA1,SHA256,SHA384,SHA512;
    begin
        exit(CopyStr(LowerCase(CryptographyManagement.GenerateHash(CanonicalRequest, HashAlgorithmType::SHA256)), 1, 64));
    end;

    /// <summary>Tells whether the current user may see and decide approvals of a connection kind.</summary>
    /// <param name="ConnectionKind">CUSTOMER or PARTNER.</param>
    /// <returns>Boolean. True when the user holds the capability of the kind.</returns>
    procedure CanDecide(ConnectionKind: Text[10]): Boolean
    begin
        if ConnectionKind = PartnerKindTok then
            exit(MaventaToken.HasPartnerCapability());
        if ConnectionKind = CustomerKindTok then
            exit(MaventaToken.HasCustomerCapability() or MaventaToken.HasSendCapability() or MaventaToken.HasReceiveCapability());
        exit(false);
    end;

    /// <summary>
    /// Tells whether an approval belongs to the connection record that now has its code. An approval without a stored SystemId (created
    /// before the field existed) never matches while it could still allow a new write; a claimed one keeps only the revision check.
    /// </summary>
    /// <param name="Approval">The approval.</param>
    /// <returns>Boolean. False when the connection was deleted and created again.</returns>
    procedure ConnectionMatches(Approval: Record "Maventa Approval ori"): Boolean
    begin
        if IsNullGuid(Approval."Connection SystemId") then
            exit(Approval.State in [Approval.State::Consumed, Approval.State::Unknown, Approval.State::Completed, Approval.State::Failed]);
        exit(Approval."Connection SystemId" = MaventaToken.GetConnectionSystemId(Approval."Connection Kind" = PartnerKindTok, Approval."Connection Code"));
    end;

    /// <summary>Refuses an approval whose connection was deleted and created again.</summary>
    /// <param name="Approval">The approval.</param>
    procedure CheckConnection(Approval: Record "Maventa Approval ori")
    begin
        if not ConnectionMatches(Approval) then
            Error(ConnectionReplacedErr, Approval."Connection Code");
    end;

    /// <summary>
    /// Closes the Pending and Approved approvals of a connection that is being deleted as Expired. Approvals of the other connection kind,
    /// of an earlier record with the same code and decided or claimed approvals stay unchanged. Called by the setup tables.
    /// </summary>
    /// <param name="Partner">True for a partner connection.</param>
    /// <param name="ConnectionCode">The code of the connection being deleted.</param>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Approval ori", 'RM')]
    procedure CloseForDeletedConnection(Partner: Boolean; ConnectionCode: Code[20])
    var
        Approval: Record "Maventa Approval ori";
        ConnectionSystemId: Guid;
    begin
        ConnectionSystemId := MaventaToken.GetConnectionSystemId(Partner, ConnectionCode);
        Approval.ReadIsolation := IsolationLevel::UpdLock;
        Approval.SetRange("Connection Kind", KindText(Partner));
        Approval.SetRange("Connection Code", ConnectionCode);
        Approval.SetFilter(State, '%1|%2', Approval.State::Pending, Approval.State::Approved);
        if Approval.FindSet(true) then
            repeat
                if IsNullGuid(Approval."Connection SystemId") or (Approval."Connection SystemId" = ConnectionSystemId) then begin
                    Approval.State := Approval.State::Expired;
                    Approval.Modify();
                end;
            until Approval.Next() = 0;
    end;

    local procedure GetPendingForPerson(ApprovalId: Guid; var Approval: Record "Maventa Approval ori")
    begin
        Approval.ReadIsolation := IsolationLevel::UpdLock;
        if not Approval.Get(ApprovalId) then
            Error(NotFoundErr);
        CheckOperationCapability(Approval."Connection Kind" = PartnerKindTok, Approval.Operation);
        if Approval.State <> Approval.State::Pending then
            Error(NotPendingErr, Format(Approval.State));
        if ApprovalClock() > Approval."Expires At" then
            Error(ExpiredErr);
        CheckConnection(Approval);
        if Approval."Credential Revision" <> MaventaToken.GetCredentialRevision(Approval."Connection Kind" = PartnerKindTok, Approval."Connection Code") then
            Error(CredentialChangedErr, Approval."Connection Code");
    end;

    local procedure CheckOperationCapability(Partner: Boolean; Operation: Text[100])
    begin
        if not Partner and (Operation = 'Maventa.Invoice.Receive') then begin
            MaventaToken.CheckReceiveCapability();
            exit;
        end;
        if not Partner and (Operation in ['Maventa.Invoice.Send', 'Maventa.Invoice.Reroute']) then begin
            MaventaToken.CheckSendCapability();
            exit;
        end;
        MaventaToken.CheckCapability(Partner);
    end;

    local procedure KindText(Partner: Boolean): Text[10]
    begin
        if Partner then
            exit(PartnerKindTok);
        exit(CustomerKindTok);
    end;
    /// <summary>Atomically claims Vendor.Link by approval id. A duplicate never claims a second provider write.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Approval ori", 'RM')]
    procedure ConsumeByApprovalId(ApprovalId: Guid; ConnectionCode: Code[20]; CanonicalRequest: Text; TimeoutMs: Integer; var Approval: Record "Maventa Approval ori") SendWrite: Boolean
    begin
        exit(ConsumeOperationByApprovalId(false, 'Maventa.Vendor.Link', ApprovalId, ConnectionCode, CanonicalRequest, TimeoutMs, Approval));
    end;

    /// <summary>Claims a payload-bound operation once; committed outcomes are replayed without another provider write.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Approval ori", 'RM')]
    procedure ConsumeOperationByApprovalId(Partner: Boolean; Operation: Text[100]; ApprovalId: Guid; ConnectionCode: Code[20]; CanonicalRequest: Text; TimeoutMs: Integer; var Approval: Record "Maventa Approval ori") SendWrite: Boolean
    begin
        CheckOperationCapability(Partner, Operation);
        if Partner then
            LockPartner(ConnectionCode);
        Approval.ReadIsolation := IsolationLevel::UpdLock;
        if not Approval.Get(ApprovalId) then
            Error(NotFoundErr);
        if (Approval."Connection Kind" <> KindText(Partner)) or (Approval."Connection Code" <> ConnectionCode) or (Approval.Operation <> Operation) then
            Error(PayloadChangedErr);
        if Approval."Payload SHA256" <> PayloadHash(CanonicalRequest) then
            Error(PayloadChangedErr);
        CheckConnection(Approval);
        if Approval."Credential Revision" <> MaventaToken.GetCredentialRevision(Partner, ConnectionCode) then
            Error(CredentialChangedErr, ConnectionCode);
        case Approval.State of
            Approval.State::Approved:
                begin
                    if Partner and (Operation in ['Maventa.PartnerCompany.Create', 'Maventa.PartnerUser.Create']) then
                        CheckUnresolvedCreate(ConnectionCode, Operation, Approval."Request Id");
                    if ApprovalClock() > Approval."Expires At" then
                        Error(ExpiredErr);
                    Approval.State := Approval.State::Consumed;
                    Approval."Claimed At" := ApprovalClock();
                    Approval.Modify();
                    SendWrite := true;
                end;
            Approval.State::Consumed:
                if ApprovalClock() > Approval."Claimed At" + TimeoutMs + 60000 then begin
                    Approval.State := Approval.State::Unknown;
                    Approval.Modify();
                end;
            Approval.State::Unknown, Approval.State::Completed, Approval.State::Failed:
                ;
            else
                Error(NotApprovedErr, Approval.State.Names().Get(Approval.State.Ordinals().IndexOf(Approval.State.AsInteger())));
        end;
        Commit(); // The claim survives a timeout, session death or response failure.
    end;

    /// <summary>Persists only outcome metadata; a concurrent reconciliation cannot overwrite a terminal outcome.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Approval ori", 'RM')]
    procedure RecordOutcome(ApprovalId: Guid; State: Enum "Maventa Approval State ori"; StatusCode: Integer; var Approval: Record "Maventa Approval ori")
    begin
        RecordOperationOutcome(false, 'Maventa.Vendor.Link', ApprovalId, State, StatusCode, Approval);
    end;

    /// <summary>Records a bound operation outcome without overwriting a terminal result.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Approval ori", 'RM')]
    procedure RecordOperationOutcome(Partner: Boolean; Operation: Text[100]; ApprovalId: Guid; State: Enum "Maventa Approval State ori"; StatusCode: Integer; var Approval: Record "Maventa Approval ori")
    begin
        RecordOperationOutcome(Partner, Operation, ApprovalId, State, StatusCode, '', Approval);
    end;

    /// <summary>Stores the sanitized reason atomically with its HTTP outcome; absent reasons clear prior ones.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Approval ori", 'RM')]
    internal procedure RecordOperationOutcome(Partner: Boolean; Operation: Text[100]; ApprovalId: Guid; State: Enum "Maventa Approval State ori"; StatusCode: Integer; ReasonText: Text[250]; var Approval: Record "Maventa Approval ori")
    begin
        CheckOperationCapability(Partner, Operation);
        Approval.ReadIsolation := IsolationLevel::UpdLock;
        Approval.Get(ApprovalId);
        if (Approval."Connection Kind" <> KindText(Partner)) or (Approval.Operation <> Operation) then
            Error(PayloadChangedErr);
        if not (Approval.State in [Approval.State::Completed, Approval.State::Failed]) then begin
            Approval.State := State;
            Approval."Outcome At" := ApprovalClock();
            Approval."Outcome HTTP Status" := StatusCode;
            Approval."Refusal Reason" := ReasonText;
            Approval.Modify();
        end;
        Commit();
    end;

    /// <summary>Atomically retains the successful reroute read-back with its terminal approval outcome.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Approval ori", 'RM')]
    procedure RecordRerouteOutcome(ApprovalId: Guid; ProviderState: Text; ActionId: Text; StatusCode: Integer; var Approval: Record "Maventa Approval ori")
    begin
        CheckOperationCapability(false, 'Maventa.Invoice.Reroute');
        Approval.ReadIsolation := IsolationLevel::UpdLock;
        Approval.Get(ApprovalId);
        if (Approval."Connection Kind" <> KindText(false)) or (Approval.Operation <> 'Maventa.Invoice.Reroute') then
            Error(PayloadChangedErr);
        if not (Approval.State in [Approval.State::Completed, Approval.State::Failed]) then begin
            Approval."Refusal Reason" := '';
            Approval."Reroute Provider State" := CopyStr(ProviderState, 1, MaxStrLen(Approval."Reroute Provider State"));
            Approval."Reroute Action Key" := CopyStr(ActionId, 1, MaxStrLen(Approval."Reroute Action Key"));
            Approval.State := Approval.State::Completed;
            Approval."Outcome At" := ApprovalClock();
            Approval."Outcome HTTP Status" := StatusCode;
            Approval.Modify();
        end;
        Commit();
    end;

    local procedure CheckUnresolvedCreate(ConnectionCode: Code[20]; Operation: Text[100]; RequestId: Guid)
    var
        OtherApproval: Record "Maventa Approval ori";
    begin
        OtherApproval.ReadIsolation := IsolationLevel::UpdLock;
        OtherApproval.SetRange("Connection Kind", PartnerKindTok);
        OtherApproval.SetRange("Connection Code", ConnectionCode);
        OtherApproval.SetRange(Operation, Operation);
        OtherApproval.SetFilter("Request Id", '<>%1', RequestId);
        OtherApproval.SetFilter(State, '%1|%2', OtherApproval.State::Consumed, OtherApproval.State::Unknown);
        if not OtherApproval.IsEmpty() then
            Error(UnresolvedCreateErr);
    end;

    local procedure LockPartner(ConnectionCode: Code[20])
    var
        PartnerSetup: Record "Maventa Partner Setup ori";
    begin
        PartnerSetup.ReadIsolation := IsolationLevel::UpdLock;
        PartnerSetup.Get(ConnectionCode);
    end;

    local procedure ApprovalClock() Now: DateTime
    begin
        Now := CurrentDateTime();
        OnReadApprovalClock(Now);
    end;

    /// <summary>Internal clock seam for deterministic expiry and crashed-session recovery tests.</summary>
    [InternalEvent(false)]
    local procedure OnReadApprovalClock(var Now: DateTime)
    begin
    end;
}
