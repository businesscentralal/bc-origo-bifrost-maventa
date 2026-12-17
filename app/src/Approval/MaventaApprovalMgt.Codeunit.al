namespace Origo.Bifrost.Maventa;

using System.Security.Encryption;

/// <summary>
/// Creates, approves, refuses and consumes payload-bound Maventa approvals. A pending approval is created only for a validated,
/// immutable canonical request (a JSON object); its SHA-256, connection, operation and credential revision are fixed at creation.
/// Approve and Refuse are person-only: they run from the Maventa Approvals page, check the capability of the connection kind and
/// ask the person to confirm. Consume refuses a changed payload, changed credentials, an expired or unapproved approval.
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
        PayloadChangedErr: Label 'The request does not match the approved payload. Nothing was sent; create the request again.', Comment = 'is-IS=Beiðnin passar ekki við samþykkt gögn. Ekkert var sent; stofnaðu beiðnina aftur.';
        NotApprovedErr: Label 'The request has no valid approval (state %1). A person with the capability for this connection must approve it on the Maventa Approvals page first.', Comment = '%1 = state, is-IS=Beiðnin hefur ekki gilda samþykkt (staða %1). Einstaklingur með heimild fyrir þessa tengingu verður fyrst að samþykkja hana á síðunni Maventa-samþykktir.';
        ConfirmApproveQst: Label 'Approve this Maventa request?\\%1\\Operation: %2, connection: %3. The approval is valid for this exact request only.', Comment = '%1 = summary, %2 = operation, %3 = connection code, is-IS=Samþykkja þessa Maventa-beiðni?\\%1\\Aðgerð: %2, tenging: %3. Samþykktin gildir aðeins fyrir nákvæmlega þessa beiðni.';
        RejectedErr: Label 'The approval was not confirmed. Nothing changed.', Comment = 'is-IS=Samþykktin var ekki staðfest. Engu var breytt.';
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
            if Approval."Payload SHA256" <> Hash then
                Error(DuplicateChangedErr, Format(RequestId, 0, 4), Operation);
            exit(Approval."Approval Id");
        end;

        Approval.Init();
        Approval."Approval Id" := CreateGuid();
        Approval."Connection Kind" := KindText(Partner);
        Approval."Connection Code" := ConnectionCode;
        Approval.Operation := Operation;
        Approval."Request Id" := RequestId;
        Approval.Summary := Summary;
        Approval."Payload SHA256" := Hash;
        Approval."Credential Revision" := Revision;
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
            exit(MaventaToken.HasCustomerCapability());
        exit(false);
    end;

    local procedure GetPendingForPerson(ApprovalId: Guid; var Approval: Record "Maventa Approval ori")
    begin
        Approval.ReadIsolation := IsolationLevel::UpdLock;
        if not Approval.Get(ApprovalId) then
            Error(NotFoundErr);
        MaventaToken.CheckCapability(Approval."Connection Kind" = PartnerKindTok);
        if Approval.State <> Approval.State::Pending then
            Error(NotPendingErr, Format(Approval.State));
        if ApprovalClock() > Approval."Expires At" then
            Error(ExpiredErr);
        if Approval."Credential Revision" <> MaventaToken.GetCredentialRevision(Approval."Connection Kind" = PartnerKindTok, Approval."Connection Code") then
            Error(CredentialChangedErr, Approval."Connection Code");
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
        MaventaToken.CheckCapability(false);
        Approval.ReadIsolation := IsolationLevel::UpdLock;
        if not Approval.Get(ApprovalId) then
            Error(NotFoundErr);
        if (Approval."Connection Kind" <> CustomerKindTok) or (Approval."Connection Code" <> ConnectionCode) or (Approval.Operation <> 'Maventa.Vendor.Link') then
            Error(PayloadChangedErr);
        if Approval."Payload SHA256" <> PayloadHash(CanonicalRequest) then
            Error(PayloadChangedErr);
        if Approval."Credential Revision" <> MaventaToken.GetCredentialRevision(false, ConnectionCode) then
            Error(CredentialChangedErr, ConnectionCode);
        case Approval.State of
            Approval.State::Approved:
                begin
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
        MaventaToken.CheckCapability(false);
        Approval.ReadIsolation := IsolationLevel::UpdLock;
        Approval.Get(ApprovalId);
        if not (Approval.State in [Approval.State::Completed, Approval.State::Failed]) then begin
            Approval.State := State;
            Approval."Outcome At" := ApprovalClock();
            Approval."Outcome HTTP Status" := StatusCode;
            Approval.Modify();
        end;
        Commit();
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
