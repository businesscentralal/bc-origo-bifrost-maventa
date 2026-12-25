namespace Origo.Bifrost.Maventa;

/// <summary>
/// A payload-bound approval of one Maventa provider write. It binds the connection kind and code, the operation, the request id,
/// the SHA-256 of the immutable canonical request and the credential revision, and expires 15 minutes after creation.
/// Only Maventa Approval Mgt ori changes it; product permission sets grant read only, and the Bifrost data-record guard refuses every
/// generic write, so no message, forged source or session approval can authorize a provider write.
/// </summary>
table 10075930 "Maventa Approval ori"
{
    Caption = 'Maventa Approval', Comment = 'is-IS=Maventa-samþykkt';
    DataClassification = SystemMetadata;
    DataPerCompany = true;
    Access = Public;
    Extensible = false;
    LookupPageId = "Maventa Approvals ori";
    DrillDownPageId = "Maventa Approvals ori";

    fields
    {
        field(10077806; "Approval Id"; Guid)
        {
            Caption = 'Approval Id', Comment = 'is-IS=Auðkenni samþykktar';
            ToolTip = 'Specifies the id of the approval.', Comment = 'is-IS=Tilgreinir auðkenni samþykktarinnar.';
            Editable = false;
        }
        field(10077807; "Connection Kind"; Text[10])
        {
            Caption = 'Connection Kind', Comment = 'is-IS=Tegund tengingar';
            ToolTip = 'Specifies whether the approval belongs to a customer or a partner connection.', Comment = 'is-IS=Tilgreinir hvort samþykktin tilheyrir tengingu viðskiptavinar eða samstarfsaðila.';
            Editable = false;
        }
        field(10077808; "Connection Code"; Code[20])
        {
            Caption = 'Connection Code', Comment = 'is-IS=Kóði tengingar';
            ToolTip = 'Specifies the connection the approved request uses.', Comment = 'is-IS=Tilgreinir tenginguna sem samþykkta beiðnin notar.';
            Editable = false;
        }
        field(10077809; Operation; Text[100])
        {
            Caption = 'Operation', Comment = 'is-IS=Aðgerð';
            ToolTip = 'Specifies the Maventa operation the approval allows.', Comment = 'is-IS=Tilgreinir Maventa-aðgerðina sem samþykktin leyfir.';
            Editable = false;
        }
        field(10077810; "Payload SHA256"; Text[64])
        {
            Caption = 'Payload SHA256', Comment = 'is-IS=SHA256 gagna';
            DataClassification = CustomerContent;
            ToolTip = 'Specifies the SHA-256 hash of the approved canonical request. A changed request does not match.', Comment = 'is-IS=Tilgreinir SHA-256-tætigildi samþykktrar beiðni. Breytt beiðni passar ekki.';
            Editable = false;
        }
        field(10077811; State; Enum "Maventa Approval State ori")
        {
            Caption = 'State', Comment = 'is-IS=Staða';
            ToolTip = 'Specifies the state of the approval.', Comment = 'is-IS=Tilgreinir stöðu samþykktarinnar.';
            Editable = false;
        }
        field(10077812; "Expires At"; DateTime)
        {
            Caption = 'Expires At', Comment = 'is-IS=Rennur út';
            ToolTip = 'Specifies when the approval expires: 15 minutes after it was created.', Comment = 'is-IS=Tilgreinir hvenær samþykktin rennur út: 15 mínútum eftir að hún var stofnuð.';
            Editable = false;
        }
        field(10077813; "Approved By"; Guid)
        {
            Caption = 'Approved By', Comment = 'is-IS=Samþykkt af';
            DataClassification = EndUserIdentifiableInformation;
            ToolTip = 'Specifies the user who approved or refused the request.', Comment = 'is-IS=Tilgreinir notandann sem samþykkti eða hafnaði beiðninni.';
            Editable = false;
        }
        field(10077814; "Approved At"; DateTime)
        {
            Caption = 'Approved At', Comment = 'is-IS=Samþykkt þann';
            ToolTip = 'Specifies when the request was approved or refused.', Comment = 'is-IS=Tilgreinir hvenær beiðnin var samþykkt eða henni hafnað.';
            Editable = false;
        }
        field(10077815; "Credential Revision"; Integer)
        {
            Caption = 'Credential Revision', Comment = 'is-IS=Útgáfa auðkenna';
            ToolTip = 'Specifies the credential revision of the connection when the approval was created. Changed credentials do not match.', Comment = 'is-IS=Tilgreinir útgáfu auðkenna tengingarinnar þegar samþykktin var stofnuð. Breytt auðkenni passa ekki.';
            Editable = false;
        }
        field(10077816; "Request Id"; Guid)
        {
            Caption = 'Request Id', Comment = 'is-IS=Auðkenni beiðni';
            ToolTip = 'Specifies the id of the request the approval belongs to.', Comment = 'is-IS=Tilgreinir auðkenni beiðninnar sem samþykktin tilheyrir.';
            Editable = false;
        }
        field(10077817; Summary; Text[250])
        {
            Caption = 'Summary', Comment = 'is-IS=Samantekt';
            DataClassification = CustomerContent;
            ToolTip = 'Specifies what the approved request does, including its effects on other integrations and provider charges.', Comment = 'is-IS=Tilgreinir hvað samþykkta beiðnin gerir, þar á meðal áhrif á aðrar tengingar og gjöld þjónustuveitanda.';
            Editable = false;
        }
        field(10077818; "Canonical Request"; Blob)
        {
            Caption = 'Canonical Request', Comment = 'is-IS=Stöðluð beiðni';
            DataClassification = CustomerContent;
        }
        field(10077819; "Claimed At"; DateTime)
        {
            Caption = 'Claimed At', Comment = 'is-IS=Tekið til vinnslu';
            ToolTip = 'Specifies when the provider write was claimed before sending.', Comment = 'is-IS=Tilgreinir hvenær þjónustubeiðnin var tekin til vinnslu fyrir sendingu.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077820; "Outcome At"; DateTime)
        {
            Caption = 'Outcome At', Comment = 'is-IS=Niðurstaða þann';
            ToolTip = 'Specifies when the last provider outcome was recorded.', Comment = 'is-IS=Tilgreinir hvenær síðasta niðurstaða þjónustubeiðni var skráð.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077821; "Outcome HTTP Status"; Integer)
        {
            Caption = 'Outcome HTTP Status', Comment = 'is-IS=HTTP-staða niðurstöðu';
            ToolTip = 'Specifies the HTTP status only; no provider body is stored.', Comment = 'is-IS=Tilgreinir aðeins HTTP-stöðu; svar þjónustuveitanda er ekki vistað.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077822; "Reroute Provider State"; Text[20])
        {
            Caption = 'Reroute Provider State', Comment = 'is-IS=Staða endurbeiningar hjá þjónustuveitanda';
            ToolTip = 'Specifies the invoice status read after the approved reroute.', Comment = 'is-IS=Tilgreinir stöðu reiknings sem var lesin eftir samþykkta endurbeiningu.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077823; "Reroute Action Key"; Text[100])
        {
            Caption = 'Reroute Action Key', Comment = 'is-IS=Aðgerðarlykill endurbeiningar';
            ToolTip = 'Specifies the newest known action key read after the approved reroute.', Comment = 'is-IS=Tilgreinir nýjasta þekkta aðgerðarlykil sem var lesinn eftir samþykkta endurbeiningu.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077824; "Refusal Reason"; Text[250])
        {
            Caption = 'Refusal Reason', Comment = 'is-IS=Ástæða höfnunar';
            DataClassification = CustomerContent;
            ToolTip = 'Specifies the sanitized reason Maventa gave for refusing the approved call.', Comment = 'is-IS=Tilgreinir hreinsaða ástæðu sem Maventa gaf fyrir höfnun samþykktrar aðgerðar.';
            Editable = false;
        }
        field(10077825; "Connection SystemId"; Guid)
        {
            Caption = 'Connection SystemId', Comment = 'is-IS=Kerfisauðkenni tengingar';
            ToolTip = 'Specifies the connection record the approval belongs to. A connection that was deleted and created again with the same code does not match.', Comment = 'is-IS=Tilgreinir tengingarfærsluna sem samþykktin tilheyrir. Tenging sem var eytt og stofnuð aftur með sama kóða passar ekki.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
    }

    keys
    {
        key(PK; "Approval Id")
        {
            Clustered = true;
        }
        key(Request; "Request Id", Operation, "Connection Kind", "Connection Code")
        {
            Unique = true;
        }
    }
}
