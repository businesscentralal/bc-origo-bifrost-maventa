namespace Origo.Bifrost.Maventa;

/// <summary>One prepared, person-confirmed Maventa company authorization per linked company. Rows are written only by Prepare and the page actions.</summary>
table 10075931 "Maventa Auth Request ori"
{
    Caption = 'Maventa Authorization Request', Comment = 'is-IS=Maventa-auðkenningarbeiðni';
    DataClassification = SystemMetadata;
    Access = Internal;
    Extensible = false;
    InherentPermissions = X;
    InherentEntitlements = X;

    fields
    {
        field(10077806; "Request Id"; Guid)
        {
            Caption = 'Request Id', Comment = 'is-IS=Auðkenni beiðni';
            ToolTip = 'Specifies the authorization request that prepared this row.', Comment = 'is-IS=Tilgreinir auðkenningarbeiðnina sem undirbjó þessa línu.';
            DataClassification = SystemMetadata;
        }
        field(10077807; "Partner Code"; Code[20])
        {
            Caption = 'Partner Code', Comment = 'is-IS=Kóði samstarfsaðila';
            ToolTip = 'Specifies the partner connection used for the authorization.', Comment = 'is-IS=Tilgreinir samstarfsaðilatenginguna sem notuð er við auðkenninguna.';
            DataClassification = SystemMetadata;
        }
        field(10077808; "Link Id"; Guid)
        {
            Caption = 'Link Id', Comment = 'is-IS=Auðkenni tengingar';
            ToolTip = 'Specifies the local Maventa company link.', Comment = 'is-IS=Tilgreinir staðbundnu Maventa-fyrirtækjatenginguna.';
            DataClassification = SystemMetadata;
        }
        field(10077809; "Identity Check Reference"; Text[250])
        {
            Caption = 'Identity Check Reference', Comment = 'is-IS=Tilvísun auðkennisathugunar';
            ToolTip = 'Specifies the reference the app built from its own customer records. It never contains the registration number.', Comment = 'is-IS=Tilgreinir tilvísunina sem forritið bjó til úr eigin gögnum um viðskiptamenn. Hún inniheldur aldrei kennitöluna.';
            DataClassification = EndUserIdentifiableInformation;
        }
        field(10077810; State; Enum "Maventa Approval State ori")
        {
            Caption = 'State', Comment = 'is-IS=Staða';
            ToolTip = 'Specifies whether the row is pending, confirmed by a person, completed, refused or unknown.', Comment = 'is-IS=Tilgreinir hvort línan bíður, hefur verið staðfest af einstaklingi, er lokið, var hafnað eða er óviss.';
            DataClassification = SystemMetadata;
        }
        field(10077811; "Confirmed By"; Guid)
        {
            Caption = 'Confirmed By', Comment = 'is-IS=Staðfest af';
            ToolTip = 'Specifies the user who confirmed the authorization.', Comment = 'is-IS=Tilgreinir notandann sem staðfesti auðkenninguna.';
            DataClassification = EndUserIdentifiableInformation;
        }
        field(10077812; "Confirmed At"; DateTime)
        {
            Caption = 'Confirmed At', Comment = 'is-IS=Staðfest þann';
            ToolTip = 'Specifies when the authorization was confirmed.', Comment = 'is-IS=Tilgreinir hvenær auðkenningin var staðfest.';
            DataClassification = SystemMetadata;
        }
        field(10077813; "Contact Email"; Text[254])
        {
            Caption = 'Contact Email', Comment = 'is-IS=Netfang tengiliðar';
            ToolTip = 'Specifies the validated contact e-mail sent as auth_email. No signing by e-mail is offered for Icelandic companies.', Comment = 'is-IS=Tilgreinir staðfest netfang tengiliðar sem er sent sem auth_email. Undirritun með tölvupósti er ekki í boði fyrir íslensk fyrirtæki.';
            DataClassification = EndUserIdentifiableInformation;
        }
        field(10077814; Locale; Code[2])
        {
            Caption = 'Locale', Comment = 'is-IS=Tungumál';
            ToolTip = 'Specifies the locale stored at preparation. Authorization always uses EN.', Comment = 'is-IS=Tilgreinir tungumálið sem var vistað við undirbúning. Auðkenning notar alltaf EN.';
            DataClassification = SystemMetadata;
        }
        field(10077815; "Provider State"; Text[30])
        {
            Caption = 'Provider State', Comment = 'is-IS=Staða hjá þjónustuveitanda';
            ToolTip = 'Specifies the last company state read from Maventa: UNVERIFIED, VERIFIED or UNKNOWN.', Comment = 'is-IS=Tilgreinir síðustu stöðu fyrirtækis sem lesin var frá Maventa: UNVERIFIED, VERIFIED eða UNKNOWN.';
            DataClassification = SystemMetadata;
        }
        field(10077816; "Registry Acknowledged"; Boolean)
        {
            Caption = 'Registry Acknowledged', Comment = 'is-IS=Staðfest í skrá';
            ToolTip = 'Specifies that the person verified that this Registration Number belongs to this company in the Icelandic company and VAT registry. Any change to the company, customer or Registration Number clears it.', Comment = 'is-IS=Tilgreinir að einstaklingurinn hafi staðfest í fyrirtækjaskrá og virðisaukaskattsskrá að þessi kennitala tilheyri þessu fyrirtæki. Allar breytingar á fyrirtækinu, viðskiptamanninum eða kennitölunni hreinsa hana.';
            DataClassification = SystemMetadata;
        }
        field(10077817; "Acknowledged By"; Code[50])
        {
            Caption = 'Acknowledged By', Comment = 'is-IS=Yfirlýsing gefin af';
            ToolTip = 'Specifies the user who ticked the acknowledgement of this row. Acknowledgement Method shows which one.', Comment = 'is-IS=Tilgreinir notandann sem hakaði við yfirlýsinguna í þessari línu. Aðferð staðfestingar sýnir hvor hún er.';
            DataClassification = EndUserIdentifiableInformation;
        }
        field(10077818; "Acknowledged At"; DateTime)
        {
            Caption = 'Acknowledged At', Comment = 'is-IS=Yfirlýsing gefin þann';
            ToolTip = 'Specifies when the acknowledgement of this row was ticked.', Comment = 'is-IS=Tilgreinir hvenær hakað var við yfirlýsinguna í þessari línu.';
            DataClassification = SystemMetadata;
        }
        field(10077819; "Acknowledgement Key"; Text[64])
        {
            Caption = 'Acknowledgement Key', Comment = 'is-IS=Lykill staðfestingar';
            ToolTip = 'Specifies a hash of the company, customer and Registration Number that were acknowledged. It never contains the registration number itself.', Comment = 'is-IS=Tilgreinir tætigildi fyrirtækisins, viðskiptamannsins og kennitölunnar sem voru staðfest. Það inniheldur aldrei kennitöluna sjálfa.';
            DataClassification = SystemMetadata;
        }
        field(10077820; "Preparation Key"; Text[64])
        {
            Caption = 'Preparation Key', Comment = 'is-IS=Lykill undirbúnings';
            ToolTip = 'Specifies the binding to the prepared payload, company and credential revision. No secret value is stored.', Comment = 'is-IS=Tilgreinir bindingu við undirbúin gögn, fyrirtæki og útgáfu auðkenna. Ekkert leynilegt gildi er vistað.';
            DataClassification = SystemMetadata;
        }
        field(10077821; "Expires At"; DateTime)
        {
            Caption = 'Expires At', Comment = 'is-IS=Rennur út';
            ToolTip = 'Specifies when the authorization request expires, 15 minutes after preparation. Prepare a new request after expiry or a credential change.', Comment = 'is-IS=Tilgreinir hvenær auðkenningarbeiðnin rennur út, 15 mínútum eftir undirbúning. Undirbúðu nýja beiðni eftir að hún rennur út eða auðkennum er breytt.';
            DataClassification = SystemMetadata;
        }
        field(10077825; "Refusal Reason"; Text[250])
        {
            Caption = 'Refusal Reason', Comment = 'is-IS=Ástæða höfnunar';
            DataClassification = CustomerContent;
            ToolTip = 'Specifies the sanitized reason Maventa gave for refusing the approved call.', Comment = 'is-IS=Tilgreinir hreinsaða ástæðu sem Maventa gaf fyrir höfnun samþykktrar aðgerðar.';
            Editable = false;
        }
        field(10077826; "Outcome HTTP Status"; Integer)
        {
            Caption = 'Outcome HTTP Status', Comment = 'is-IS=HTTP-staða niðurstöðu';
            ToolTip = 'Specifies the HTTP status of the last approved provider call.', Comment = 'is-IS=Tilgreinir HTTP-stöðu síðustu samþykktu aðgerðar hjá þjónustuveitanda.';
            Editable = false;
        }
        field(10077822; "Acknowledgement Method"; Enum "Maventa Ack Method ori")
        {
            Caption = 'Acknowledgement Method', Comment = 'is-IS=Aðferð staðfestingar';
            ToolTip = 'Specifies what the person acknowledged: verified in the registry, or an invented test company that is not in the registry (Maventa Test environment only).', Comment = 'is-IS=Tilgreinir hvað einstaklingurinn staðfesti: athugað í skrá, eða tilbúið prófunarfyrirtæki sem er ekki í skránni (aðeins í prófunarumhverfi Maventa).';
            DataClassification = SystemMetadata;
        }
    }

    keys
    {
        key(PK; "Request Id", "Link Id")
        {
            Clustered = true;
        }
        key(ByLink; "Link Id", State)
        {
        }
    }
}
