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
            ToolTip = 'Specifies the Maventa locale: FI, NO, SE, EN, NL or DK.', Comment = 'is-IS=Tilgreinir tungumál Maventa: FI, NO, SE, EN, NL eða DK.';
            DataClassification = SystemMetadata;
        }
        field(10077815; "Provider State"; Text[30])
        {
            Caption = 'Provider State', Comment = 'is-IS=Staða hjá þjónustuveitanda';
            ToolTip = 'Specifies the last company state read from Maventa: UNVERIFIED, VERIFIED or UNKNOWN.', Comment = 'is-IS=Tilgreinir síðustu stöðu fyrirtækis sem lesin var frá Maventa: UNVERIFIED, VERIFIED eða UNKNOWN.';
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
