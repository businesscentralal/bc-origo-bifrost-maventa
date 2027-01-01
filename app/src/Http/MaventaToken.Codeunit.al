namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>
/// Secret references, token acquisition and Test Connection for customer (C/) and partner (P/) Maventa connections.
/// Keys and tokens live only in Foundation's Secret Store as SecretText; no procedure returns them. The token cache is bound to
/// the company (per-company table and Company scope), environment, connection kind and code, credential revision and the exact
/// requested scope set, and renews 60 seconds before expiry. The partner capability is checked before any partner secret or HTTP.
/// </summary>
codeunit 10075952 "Maventa Token ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        MaventaHttp: Codeunit "Maventa HTTP ori";
        CustomerPrefixTok: Label 'C', Locked = true;
        PartnerPrefixTok: Label 'P', Locked = true;
        UserSuffixTok: Label 'USER', Locked = true;
        VendorSuffixTok: Label 'VENDOR', Locked = true;
        GlobalScopeTok: Label 'global', Locked = true;
        CompanyWriteScopeTok: Label 'company:write', Locked = true;
        CompanyReadScopeTok: Label 'company:read', Locked = true;
        PublicTokenBodyTok: Label 'grant_type=client_credentials&scope=%1', Locked = true;
        TokenPathTok: Label '/oauth2/token', Locked = true;
        CurrentPathTok: Label '/oauth2/current', Locked = true;
        TokenBodyTok: Label 'grant_type=client_credentials&client_id=%1&client_secret=%2&scope=%3&vendor_api_key=%4', Locked = true;
        UserKeyDescTxt: Label 'Maventa user API key', Comment = 'is-IS=Notandalykill Maventa (API)';
        VendorKeyDescTxt: Label 'Maventa vendor API key', Comment = 'is-IS=Hugbúnaðarlykill Maventa (API)';
        TokenDescTxt: Label 'Maventa access token (cache)', Comment = 'is-IS=Aðgangstóki Maventa (skyndiminni)';
        InvalidCodeErr: Label 'The connection code %1 may contain only letters, digits, hyphens and underscores.', Comment = '%1 = connection code, is-IS=Kóði tengingarinnar %1 má aðeins innihalda bókstafi, tölustafi, bandstrik og undirstrik.';
        ProductionNotAvailableErr: Label 'The Production environment is not available yet. Use Test until the production release of Bifrost Maventa.', Comment = 'is-IS=Raunumhverfið er ekki í boði ennþá. Notaðu Prófun þar til Bifröst Maventa er gefið út fyrir raunumhverfi.';
        CompanyReferenceMissingErr: Label 'Enter the Maventa company reference of connection %1 first.', Comment = '%1 = connection code, is-IS=Sláðu fyrst inn tilvísun Maventa-fyrirtækis fyrir tenginguna %1.';
        KeyMissingErr: Label 'The %1 of connection %2 is not set. Use the action Set User Key or Set Vendor Key and try again.', Comment = '%1 = key description, %2 = connection code, is-IS=%1 tengingarinnar %2 hefur ekki verið skráður. Notaðu aðgerðina Skrá notandalykil eða Skrá hugbúnaðarlykil og reyndu aftur.';
        CustomerNotConfiguredErr: Label 'No Maventa connection %1 is set up in this company. Open Maventa Setup, create the connection and enter its keys.', Comment = '%1 = connection code, is-IS=Engin Maventa-tenging %1 er sett upp í þessu fyrirtæki. Opnaðu Uppsetningu Maventa, stofnaðu tenginguna og skráðu lykla hennar.';
        PartnerNotConfiguredErr: Label 'No Maventa partner connection %1 is set up in this company. Open Maventa Partner Setup, create the partner connection and enter its keys.', Comment = '%1 = connection code, is-IS=Engin Maventa-tenging samstarfsaðila %1 er sett upp í þessu fyrirtæki. Opnaðu Uppsetningu Maventa-samstarfsaðila, stofnaðu tenginguna og skráðu lykla hennar.';
        NoCustomerCapabilityErr: Label 'You need the permission set MAV Admin ori to manage customer Maventa connections.', Comment = 'is-IS=Þú þarft heimildasafnið MAV Admin ori til að sýsla með Maventa-tengingar viðskiptavina.';
        NoPartnerCapabilityErr: Label 'You need the permission set MAV PtnrAdmin ori to manage Maventa partner connections. It is assigned explicitly and is not part of any customer role.', Comment = 'is-IS=Þú þarft heimildasafnið MAV PtnrAdmin ori til að sýsla með Maventa-tengingar samstarfsaðila. Því er úthlutað sérstaklega og það er ekki hluti af hlutverki viðskiptavinar.';
        NotTestEnvironmentErr: Label 'Connection %1 is not in the Test environment. Test Connection runs only against the Maventa test server.', Comment = '%1 = connection code, is-IS=Tengingin %1 er ekki í Prófunarumhverfi. Prófun tengingar keyrir aðeins á prófunarþjóni Maventa.';
        WebhookSignInErr: Label 'Maventa refused the sign-in of connection %1 (HTTP %2, code %3). Check the company ID and API keys. The user who owns the API key needs the right to read and change company settings at Maventa (company:read and company:write).', Comment = '%1 = connection code, %2 = HTTP status, %3 = safe provider code, is-IS=Maventa hafnaði innskráningu tengingarinnar %1 (HTTP %2, kóði %3). Athugaðu fyrirtækisauðkenni og API-lykla. Notandinn sem á API-lykilinn þarf heimild til að lesa og breyta fyrirtækisstillingum hjá Maventa (company:read og company:write).';
        TokenRefusedErr: Label 'Maventa refused the sign-in of connection %1 (HTTP %2, code %3). Check the company reference and both keys, then try again.', Comment = '%1 = connection code, %2 = HTTP status, %3 = sanitized provider code, is-IS=Maventa hafnaði innskráningu tengingarinnar %1 (HTTP %2, kóði %3). Athugaðu tilvísun fyrirtækis og báða lyklana og reyndu svo aftur.';
        TokenInvalidErr: Label 'Maventa returned a sign-in answer without a valid bearer token for connection %1. Nothing was stored. Try again later.', Comment = '%1 = connection code, is-IS=Maventa skilaði innskráningarsvari án gilds aðgangstóka fyrir tenginguna %1. Ekkert var vistað. Reyndu aftur síðar.';
        ScopeMissingErr: Label 'Maventa did not grant the requested scope %1 for connection %2. Nothing was stored. Ask the Maventa account owner to grant the scope to the user key.', Comment = '%1 = scope names, %2 = connection code, is-IS=Maventa veitti ekki umbeðnu heimildina %1 fyrir tenginguna %2. Ekkert var vistað. Biddu eiganda Maventa-reikningsins að veita notandalyklinum heimildina.';
        ScopeExtraErr: Label 'Maventa granted scopes that were not requested (%1) for connection %2. The token was refused and not stored. Check the user key with the Maventa account owner.', Comment = '%1 = documented scope names and a count of unrecognized words (never the provider text), %2 = connection code, is-IS=Maventa veitti heimildir sem ekki var beðið um (%1) fyrir tenginguna %2. Tókanum var hafnað og hann ekki vistaður. Athugaðu notandalykilinn með eiganda Maventa-reikningsins.';
        ScopeUnknownTxt: Label '%1 unrecognized', Comment = '%1 = number of granted scope words that are not documented Maventa scopes, is-IS=%1 óþekkt';
        CurrentRefusedErr: Label 'Maventa refused to read the account of connection %1 (HTTP %2, code %3). Check the scopes of the user key, then try again.', Comment = '%1 = connection code, %2 = HTTP status, %3 = sanitized provider code, is-IS=Maventa neitaði að lesa reikning tengingarinnar %1 (HTTP %2, kóði %3). Athugaðu heimildir notandalykilsins og reyndu svo aftur.';
        CurrentInvalidErr: Label 'Maventa answered the account read of connection %1 without a company. Try again later.', Comment = '%1 = connection code, is-IS=Maventa svaraði lestri reiknings tengingarinnar %1 án fyrirtækis. Reyndu aftur síðar.';
        ConnectionOkMsg: Label 'The connection %1 works. Maventa granted the scope %2 and the account could be read. No key or token is shown.', Comment = '%1 = connection code, %2 = scope names, is-IS=Tengingin %1 virkar. Maventa veitti heimildina %2 og hægt var að lesa reikninginn. Enginn lykill eða tóki er sýndur.';
        BillingReferenceMissingErr: Label 'Billing Company Reference of partner connection %1 is blank. Open Maventa Partner Setup and fill it in; it may be the same company as the partner company.', Comment = '%1 = connection code, is-IS=Tilvísun reikningsfyrirtækis samstarfstengingarinnar %1 er auð. Opnaðu Uppsetningu Maventa-samstarfsaðila og fylltu hana út; hún má vera sama fyrirtæki og fyrirtæki samstarfsaðilans.';
        BillingScopeAloneErr: Label 'The scope billing:reports is available only to partner connections.', Comment = 'is-IS=Heimildin billing:reports er aðeins í boði fyrir samstarfstengingar.';
        BillingScopeTok: Label 'billing:reports', Locked = true;
        NoCodeTxt: Label 'none', Comment = 'is-IS=enginn';

    /// <summary>Refuses a connection code that cannot be part of a secret reference.</summary>
    /// <param name="ConnectionCode">The connection code.</param>
    procedure CheckConnectionCode(ConnectionCode: Code[20])
    var
        i: Integer;
    begin
        for i := 1 to StrLen(ConnectionCode) do
            if not (ConnectionCode[i] in ['A' .. 'Z', '0' .. '9', '-', '_']) then
                Error(InvalidCodeErr, ConnectionCode);
    end;

    /// <summary>Builds the Secret Store code of a connection secret: C/&lt;code&gt;/&lt;suffix&gt; or P/&lt;code&gt;/&lt;suffix&gt;.</summary>
    /// <param name="Partner">True for a partner connection.</param>
    /// <param name="ConnectionCode">The connection code.</param>
    /// <param name="Suffix">USER, VENDOR or TOKEN.</param>
    /// <returns>Code[50]. The secret code.</returns>
    procedure SecretCode(Partner: Boolean; ConnectionCode: Code[20]; Suffix: Text): Code[50]
    var
        Prefix: Text;
    begin
        Prefix := CustomerPrefixTok;
        if Partner then
            Prefix := PartnerPrefixTok;
        exit(CopyStr(Prefix + '/' + ConnectionCode + '/' + UpperCase(Suffix), 1, 50));
    end;

    /// <summary>Registers the three company-scoped secrets of a connection with Foundation's Secret Store.</summary>
    /// <param name="UserCode">The user key secret code.</param>
    /// <param name="VendorCode">The vendor key secret code.</param>
    /// <param name="TokenCode">The token cache secret code.</param>
    procedure RegisterSecrets(UserCode: Code[50]; VendorCode: Code[50]; TokenCode: Code[50])
    var
        SecretStore: Codeunit "Secret Store ori";
        AppId: Guid;
    begin
        AppId := GetAppId();
        SecretStore.Register(AppId, UserCode, UserKeyDescTxt, Enum::"Secret Scope ori"::Company);
        SecretStore.Register(AppId, VendorCode, VendorKeyDescTxt, Enum::"Secret Scope ori"::Company);
        SecretStore.Register(AppId, TokenCode, TokenDescTxt, Enum::"Secret Scope ori"::Company);
    end;

    /// <summary>Clears and unregisters the three secrets of a deleted connection, through the public per-secret API.</summary>
    /// <param name="UserCode">The user key secret code.</param>
    /// <param name="VendorCode">The vendor key secret code.</param>
    /// <param name="TokenCode">The token cache secret code.</param>
    procedure UnregisterSecrets(UserCode: Code[50]; VendorCode: Code[50]; TokenCode: Code[50])
    begin
        UnregisterSecret(UserCode);
        UnregisterSecret(VendorCode);
        UnregisterSecret(TokenCode);
    end;

    local procedure UnregisterSecret(SecretCodeValue: Code[50])
    var
        SecretStore: Codeunit "Secret Store ori";
        AppId: Guid;
    begin
        if SecretCodeValue = '' then
            exit;
        AppId := GetAppId();
        SecretStore.Clear(AppId, SecretCodeValue);
        SecretStore.Unregister(AppId, SecretCodeValue);
    end;

    /// <summary>Clears the cached token value of a connection, when one is stored.</summary>
    /// <param name="TokenCode">The token cache secret code.</param>
    procedure ClearToken(TokenCode: Code[50])
    var
        SecretStore: Codeunit "Secret Store ori";
        AppId: Guid;
    begin
        if TokenCode = '' then
            exit;
        AppId := GetAppId();
        if SecretStore.IsSet(AppId, TokenCode) then
            SecretStore.Clear(AppId, TokenCode);
    end;

    /// <summary>Tells whether a connection secret has a value. The value itself is never returned.</summary>
    /// <param name="SecretCodeValue">The secret code.</param>
    /// <returns>Boolean. True when a value is stored.</returns>
    procedure IsKeySet(SecretCodeValue: Code[50]): Boolean
    var
        SecretStore: Codeunit "Secret Store ori";
    begin
        if SecretCodeValue = '' then
            exit(false);
        exit(SecretStore.IsSet(GetAppId(), SecretCodeValue));
    end;

    /// <summary>Refuses to enable a connection that is not in Test, has no company reference, misses a key or has invalid limits.</summary>
    /// <param name="Environment">The environment.</param>
    /// <param name="CompanyReference">The Maventa company reference.</param>
    /// <param name="UserCode">The user key secret code.</param>
    /// <param name="VendorCode">The vendor key secret code.</param>
    /// <param name="TimeoutMs">The timeout in milliseconds.</param>
    /// <param name="MaxFileBytes">The largest file size in bytes.</param>
    procedure CheckCanEnable(Environment: Enum "Maventa Environment ori"; CompanyReference: Guid; UserCode: Code[50]; VendorCode: Code[50]; TimeoutMs: Integer; MaxFileBytes: Integer)
    begin
        if Environment <> Environment::Test then
            Error(ProductionNotAvailableErr);
        if IsNullGuid(CompanyReference) then
            Error(CompanyReferenceMissingErr, CodeFromSecret(UserCode));
        if not IsKeySet(UserCode) then
            Error(KeyMissingErr, UserKeyDescTxt, CodeFromSecret(UserCode));
        if not IsKeySet(VendorCode) then
            Error(KeyMissingErr, VendorKeyDescTxt, CodeFromSecret(UserCode));
        MaventaHttp.CheckTimeout(TimeoutMs);
        MaventaHttp.CheckMaxFileBytes(MaxFileBytes);
    end;

    /// <summary>Tells whether the current user holds the customer capability (MAV Admin ori): write access to Maventa Setup ori.</summary>
    /// <returns>Boolean. True when the user may manage customer connections.</returns>
    procedure HasCustomerCapability(): Boolean
    var
        MaventaSetup: Record "Maventa Setup ori";
    begin
        exit(MaventaSetup.WritePermission() and MaventaSetup.ReadPermission());
    end;

    /// <summary>Tells whether the current user holds the partner capability (MAV PtnrAdmin ori): write access to Maventa Partner Setup ori.</summary>
    /// <returns>Boolean. True when the user may manage partner connections.</returns>
    procedure HasPartnerCapability(): Boolean
    var
        PartnerSetup: Record "Maventa Partner Setup ori";
    begin
        exit(PartnerSetup.WritePermission() and PartnerSetup.ReadPermission());
    end;

    /// <summary>Refuses when the user lacks the capability of the connection kind. Called before any secret or HTTP access.</summary>
    /// <param name="Partner">True for a partner connection.</param>
    procedure CheckCapability(Partner: Boolean)
    begin
        if Partner then begin
            if not HasPartnerCapability() then
                Error(NoPartnerCapabilityErr);
        end else
            if not HasCustomerCapability() then
                Error(NoCustomerCapabilityErr);
    end;

    /// <summary>Lets a person enter a key of a connection through Foundation's shared masked dialog; raises the credential revision when a value is entered.</summary>
    /// <param name="Partner">True for a partner connection.</param>
    /// <param name="ConnectionCode">The connection code.</param>
    /// <param name="Vendor">True for the vendor key, false for the user key.</param>
    /// <returns>Boolean. True when a value was entered.</returns>
    procedure SetKeyFromDialog(Partner: Boolean; ConnectionCode: Code[20]; Vendor: Boolean): Boolean
    var
        SecretStore: Codeunit "Secret Store ori";
    begin
        CheckCapability(Partner);
        CheckExists(Partner, ConnectionCode);
        if not SecretStore.SetFromDialog(GetAppId(), KeyCode(Partner, ConnectionCode, Vendor)) then
            exit(false);
        BumpRevision(Partner, ConnectionCode);
        exit(true);
    end;

    /// <summary>Stores a key of a connection and raises the credential revision. Internal: used by the setup flow and tests, never by a message.</summary>
    /// <param name="Partner">True for a partner connection.</param>
    /// <param name="ConnectionCode">The connection code.</param>
    /// <param name="Vendor">True for the vendor key, false for the user key.</param>
    /// <param name="Value">The key value.</param>
    [NonDebuggable]
    internal procedure StoreKey(Partner: Boolean; ConnectionCode: Code[20]; Vendor: Boolean; Value: SecretText)
    var
        SecretStore: Codeunit "Secret Store ori";
    begin
        CheckCapability(Partner);
        CheckExists(Partner, ConnectionCode);
        SecretStore.Set(GetAppId(), KeyCode(Partner, ConnectionCode, Vendor), Value);
        BumpRevision(Partner, ConnectionCode);
    end;

    /// <summary>
    /// Copies the user key of a company link and the vendor key of its partner connection into a customer connection, inside Secret
    /// Store. Nothing is returned. Both capabilities are checked before any secret access.
    /// </summary>
    /// <param name="PartnerCode">The partner connection of the link (vendor key).</param>
    /// <param name="UserSecretCode">The user key reference stored on the link.</param>
    /// <param name="ConnectionCode">The customer connection that receives the keys.</param>
    [NonDebuggable]
    internal procedure CopyLinkKeys(PartnerCode: Code[20]; UserSecretCode: Code[50]; ConnectionCode: Code[20])
    var
        SecretStore: Codeunit "Secret Store ori";
        UserKey: SecretText;
        VendorKey: SecretText;
    begin
        CheckCapability(true);
        CheckCapability(false);
        if not SecretStore.TryGet(GetAppId(), UserSecretCode, UserKey) then
            Error(KeyMissingErr, UserKeyDescTxt, ConnectionCode);
        if not SecretStore.TryGet(GetAppId(), KeyCode(true, PartnerCode, true), VendorKey) then
            Error(KeyMissingErr, VendorKeyDescTxt, PartnerCode);
        StoreKey(false, ConnectionCode, false, UserKey);
        StoreKey(false, ConnectionCode, true, VendorKey);
    end;

    /// <summary>
    /// Test Connection: checks the capability, reads the connection and its environment back as Test, acquires a token for the
    /// scope global (cached per credential revision and scope set) and reads GET /oauth2/current. No credential, token or account identifier is returned.
    /// </summary>
    /// <param name="Partner">True for a partner connection.</param>
    /// <param name="ConnectionCode">The connection code.</param>
    /// <returns>Text. A translated result without any credential or identifier.</returns>
    [NonDebuggable]
    procedure TestConnection(Partner: Boolean; ConnectionCode: Code[20]): Text
    var
        Token: SecretText;
        EmptyBody: SecretText;
        Environment: Enum "Maventa Environment ori";
        ResponseText: Text;
        StatusCode: Integer;
        TimeoutMs: Integer;
    begin
        CheckCapability(Partner);
        Environment := ReadBackEnvironment(Partner, ConnectionCode);
        if Environment <> Environment::Test then
            Error(NotTestEnvironmentErr, ConnectionCode);
        TimeoutMs := GetTimeout(Partner, ConnectionCode);
        Token := GetToken(Partner, ConnectionCode, GlobalScopeTok);
        MaventaHttp.Send(Environment, 'GET', CurrentPathTok, EmptyBody, false, Token, true, TimeoutMs, true, '', StatusCode, ResponseText);
        if StatusCode = 401 then begin
            InvalidateToken(Partner, ConnectionCode);
            Token := GetToken(Partner, ConnectionCode, GlobalScopeTok);
            MaventaHttp.Send(Environment, 'GET', CurrentPathTok, EmptyBody, false, Token, true, TimeoutMs, true, '', StatusCode, ResponseText);
        end;
        if (StatusCode < 200) or (StatusCode > 299) then
            Error(CurrentRefusedErr, ConnectionCode, StatusCode, SanitizedCode(ResponseText));
        if not HasCompany(ResponseText) then
            Error(CurrentInvalidErr, ConnectionCode);
        exit(StrSubstNo(ConnectionOkMsg, ConnectionCode, GlobalScopeTok));
    end;

    /// <summary>
    /// Returns a valid access token for the requested scope set: the cached one when it belongs to the same credential revision and exact
    /// scope set and expires more than 60 seconds from now, otherwise a new one from POST /oauth2/token. A missing requested scope or an
    /// unexplained extra scope is refused and nothing is cached; an answer without scope counts as the requested set (RFC 6749, 5.1).
    /// </summary>
    /// <param name="Partner">True for a partner connection.</param>
    /// <param name="ConnectionCode">The connection code.</param>
    /// <param name="Scopes">The requested scopes, separated by spaces.</param>
    /// <returns>SecretText. The bearer token.</returns>
    [NonDebuggable]
    procedure GetToken(Partner: Boolean; ConnectionCode: Code[20]; Scopes: Text): SecretText
    begin
        CheckCapability(Partner);
        exit(AcquireToken(Partner, ConnectionCode, Scopes));
    end;

    /// <summary>Acquires only the fixed read scopes of Connection.Get, after checking the customer read capability.</summary>
    internal procedure GetCustomerReadToken(ConnectionCode: Code[20]): SecretText
    var
        Setup: Record "Maventa Setup ori";
    begin
        if not Setup.ReadPermission() then
            Error(NoCustomerCapabilityErr);
        exit(AcquireToken(false, ConnectionCode, 'global company:read company:write'));
    end;

    /// <summary>Acquires the fixed billing:reports token of a partner connection after checking the partner read capability. client_id is Billing Company Reference.</summary>
    internal procedure GetBillingToken(PartnerCode: Code[20]): SecretText
    var
        CompanyLink: Record "Maventa Company Link ori";
    begin
        if not CompanyLink.ReadPermission() then
            Error(NoPartnerCapabilityErr);
        exit(AcquireToken(true, PartnerCode, BillingScopeTok));
    end;

    /// <summary>Checks the real send capability before intent access or invoice HTTP.</summary>
    internal procedure HasSendCapability(): Boolean
    var
        Exchange: Record "Maventa Exchange Entry ori";
    begin
        exit(Exchange.ReadPermission());
    end;

    /// <summary>Refuses invoice operations unless the caller has the send capability.</summary>
    internal procedure CheckSendCapability()
    begin
        if not HasSendCapability() then
            Error(NoCustomerCapabilityErr);
    end;

    /// <summary>Checks the real receive capability before any cursor, import or provider access.</summary>
    internal procedure HasReceiveCapability(): Boolean
    var
        Cursor: Record "Maventa Poll Cursor ori";
    begin
        exit(Cursor.ReadPermission());
    end;

    /// <summary>Refuses receive operations unless the caller has the receive capability.</summary>
    internal procedure CheckReceiveCapability()
    begin
        if not HasReceiveCapability() then
            Error(NoCustomerCapabilityErr);
    end;

    /// <summary>Obtains the fixed invoice:send scope, also used to read sent invoices during reconciliation.</summary>
    internal procedure GetInvoiceToken(ConnectionCode: Code[20]): SecretText
    begin
        CheckSendCapability();
        exit(AcquireToken(false, ConnectionCode, 'invoice:send'));
    end;

    /// <summary>Acquires a fixed customer read scope after checking the actual customer read capability.</summary>
    /// <param name="ConnectionCode">The customer connection code.</param>
    /// <param name="Scope">lookup, validate, invoice:send invoice:receive, or company:read.</param>
    /// <returns>SecretText. The bearer token.</returns>
    internal procedure GetCustomerScopeToken(ConnectionCode: Code[20]; Scope: Text): SecretText
    var
        Setup: Record "Maventa Setup ori";
    begin
        if not Setup.ReadPermission() then
            Error(NoCustomerCapabilityErr);
        if not (Scope in ['lookup', 'validate', 'invoice:send invoice:receive', 'company:read']) then
            Error(NoCustomerCapabilityErr);
        exit(AcquireToken(false, ConnectionCode, Scope));
    end;

    /// <summary>Acquires only the fixed partner lookup or company-read scope after the real partner-read capability check.</summary>
    internal procedure GetPartnerReadToken(ConnectionCode: Code[20]; Scopes: Text): SecretText
    var
        Link: Record "Maventa Company Link ori";
    begin
        if not Link.ReadPermission() then
            Error(NoPartnerCapabilityErr);
        if not (Scopes in ['partner:lookups', 'company:read']) then
            Error(NoPartnerCapabilityErr);
        exit(AcquireToken(true, ConnectionCode, Scopes));
    end;

    /// <summary>Acquires exactly company:write in the partner context for the batch authorization page action. Requires the real partner capability. Never reachable from a message type.</summary>
    /// <param name="ConnectionCode">The partner connection code.</param>
    /// <returns>SecretText. The bearer token.</returns>
    internal procedure GetPartnerWriteToken(ConnectionCode: Code[20]): SecretText
    begin
        CheckCapability(true);
        exit(AcquireToken(true, ConnectionCode, CompanyWriteScopeTok));
    end;

    /// <summary>
    /// Acquires exactly company:write in the context of one linked company for the single authorization page action: client_id is the
    /// company's provider id and the user key is the one the link names. The token is never cached, so it is never stored under the
    /// partner's token code. Requires the real partner capability. Never reachable from a message type.
    /// </summary>
    /// <param name="ConnectionCode">The partner connection code (vendor key and environment).</param>
    /// <param name="ProviderCompanyId">The provider company id of the link.</param>
    /// <param name="UserSecretCode">The user key reference stored on the link.</param>
    /// <returns>SecretText. The bearer token.</returns>
    [NonDebuggable]
    internal procedure GetLinkWriteToken(ConnectionCode: Code[20]; ProviderCompanyId: Guid; UserSecretCode: Code[50]): SecretText
    begin
        CheckCapability(true);
        exit(AcquireLinkToken(ConnectionCode, ProviderCompanyId, UserSecretCode, CompanyWriteScopeTok));
    end;

    /// <summary>
    /// Acquires exactly company:read in the context of one company with the key of the user that Maventa support added to it. The token
    /// is never cached, so it never mixes with the partner token cache. Requires the partner-read capability.
    /// </summary>
    /// <param name="ConnectionCode">The partner connection code (vendor key and environment).</param>
    /// <param name="ProviderCompanyId">The provider company id.</param>
    /// <param name="UserSecretCode">The user key reference.</param>
    /// <returns>SecretText. The bearer token.</returns>
    [NonDebuggable]
    internal procedure GetLinkReadToken(ConnectionCode: Code[20]; ProviderCompanyId: Guid; UserSecretCode: Code[50]): SecretText
    var
        Link: Record "Maventa Company Link ori";
    begin
        if not Link.ReadPermission() then
            Error(NoPartnerCapabilityErr);
        exit(AcquireLinkToken(ConnectionCode, ProviderCompanyId, UserSecretCode, CompanyReadScopeTok));
    end;

    [NonDebuggable]
    local procedure AcquireLinkToken(ConnectionCode: Code[20]; ProviderCompanyId: Guid; UserSecretCode: Code[50]; Scope: Text): SecretText
    var
        SecretStore: Codeunit "Secret Store ori";
        Token: SecretText;
        UserKey: SecretText;
        VendorKey: SecretText;
        Body: SecretText;
        EmptyToken: SecretText;
        Environment: Enum "Maventa Environment ori";
        CompanyReference: Guid;
        TokenCode: Code[50];
        CachedScopes: Text;
        ResponseText: Text;
        ExpiresAt: DateTime;
        ExpiresIn: Integer;
        StatusCode: Integer;
    begin
        ReadConnection(true, ConnectionCode, Environment, CompanyReference, TokenCode, ExpiresAt, CachedScopes);
        if Environment <> Environment::Test then
            Error(NotTestEnvironmentErr, ConnectionCode);
        if IsNullGuid(ProviderCompanyId) then
            Error(CompanyReferenceMissingErr, ConnectionCode);
        if (UserSecretCode = '') or not SecretStore.TryGet(GetAppId(), UserSecretCode, UserKey) then
            Error(KeyMissingErr, UserKeyDescTxt, ConnectionCode);
        if not SecretStore.TryGet(GetAppId(), KeyCode(true, ConnectionCode, true), VendorKey) then
            Error(KeyMissingErr, VendorKeyDescTxt, ConnectionCode);
        OnBeforeTokenRequest(ProviderCompanyId, UserSecretCode, Scope);
        Body := SecretStrSubstNo(TokenBodyTok, Format(ProviderCompanyId, 0, 4).ToLower(), UserKey, Scope, VendorKey);
        MaventaHttp.Send(Environment, 'POST', TokenPathTok, Body, true, EmptyToken, false, GetTimeout(true, ConnectionCode), true, StrSubstNo(PublicTokenBodyTok, Scope), StatusCode, ResponseText);
        if (StatusCode < 200) or (StatusCode > 299) then
            Error(TokenRefusedErr, ConnectionCode, StatusCode, SanitizedCode(ResponseText));
        if not ParseToken(ResponseText, Scope, ConnectionCode, Token, ExpiresIn) then
            Error(TokenInvalidErr, ConnectionCode);
        exit(Token);
    end;

    /// <summary>Lets mocked tests observe the selected company and secret reference, never a key or bearer token.</summary>
    [InternalEvent(false)]
    local procedure OnBeforeTokenRequest(CompanyReference: Guid; UserSecretCode: Code[50]; Scope: Text)
    begin
    end;

    [NonDebuggable]
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Partner Setup ori", 'RM')]
    local procedure AcquireToken(Partner: Boolean; ConnectionCode: Code[20]; Scopes: Text): SecretText
    var
        SecretStore: Codeunit "Secret Store ori";
        Token: SecretText;
        UserKey: SecretText;
        VendorKey: SecretText;
        Body: SecretText;
        EmptyToken: SecretText;
        Environment: Enum "Maventa Environment ori";
        CompanyReference: Guid;
        TokenCode: Code[50];
        CachedScopes: Text;
        RequestedSet: Text;
        ResponseText: Text;
        ExpiresAt: DateTime;
        ExpiresIn: Integer;
        StatusCode: Integer;
        AppId: Guid;
        Billing: Boolean;
    begin
        AppId := GetAppId();
        RequestedSet := NormalizeScopes(Scopes);
        Billing := RequestedSet = BillingScopeTok;
        ReadConnection(Partner, ConnectionCode, Environment, CompanyReference, TokenCode, ExpiresAt, CachedScopes);
        if Billing then begin
            if not Partner then
                Error(BillingScopeAloneErr);
            CompanyReference := ReadBillingReference(ConnectionCode);
            if IsNullGuid(CompanyReference) then
                Error(BillingReferenceMissingErr, ConnectionCode);
        end;
        if Environment <> Environment::Test then
            Error(NotTestEnvironmentErr, ConnectionCode);
        if (CachedScopes = RequestedSet) and (ExpiresAt > CurrentDateTime() + RenewMarginMs()) then
            if SecretStore.TryGet(AppId, TokenCode, Token) then
                exit(Token);

        if IsNullGuid(CompanyReference) then
            Error(CompanyReferenceMissingErr, ConnectionCode);
        if not SecretStore.TryGet(AppId, KeyCode(Partner, ConnectionCode, false), UserKey) then
            Error(KeyMissingErr, UserKeyDescTxt, ConnectionCode);
        if not SecretStore.TryGet(AppId, KeyCode(Partner, ConnectionCode, true), VendorKey) then
            Error(KeyMissingErr, VendorKeyDescTxt, ConnectionCode);

        OnBeforeTokenRequest(CompanyReference, KeyCode(Partner, ConnectionCode, false), RequestedSet);
        Body := SecretStrSubstNo(TokenBodyTok, Format(CompanyReference, 0, 4).ToLower(), UserKey, RequestedSet.Replace(' ', '+'), VendorKey);
        MaventaHttp.Send(Environment, 'POST', TokenPathTok, Body, true, EmptyToken, false, GetTimeout(Partner, ConnectionCode), true, StrSubstNo(PublicTokenBodyTok, RequestedSet.Replace(' ', '+')), StatusCode, ResponseText);
        if (StatusCode < 200) or (StatusCode > 299) then begin
            if not Partner and (Scopes in ['company:read', 'company:read company:write']) and (StatusCode in [400, 401, 403]) then
                Error(WebhookSignInErr, ConnectionCode, StatusCode, SanitizedCode(ResponseText));
            Error(TokenRefusedErr, ConnectionCode, StatusCode, SanitizedCode(ResponseText));
        end;
        if not ParseToken(ResponseText, RequestedSet, ConnectionCode, Token, ExpiresIn) then
            Error(TokenInvalidErr, ConnectionCode);
        ResponseText := '';

        // The scope set of the token in use is always recorded, so Connection.Get reports the scopes of this token.
        // A token inside the renew margin is not cached; its short expiry keeps the next call from reusing any older token.
        if ExpiresIn > RenewMarginMs() div 1000 then
            SecretStore.Set(AppId, TokenCode, Token);
        SaveTokenMetadata(Partner, ConnectionCode, CurrentDateTime() + ExpiresIn * 1000L, RequestedSet);
        exit(Token);
    end;

    /// <summary>Normalizes a scope set: lower case, split on spaces, duplicates removed, sorted, joined with single spaces.</summary>
    /// <param name="Scopes">The scopes.</param>
    /// <returns>Text. The normalized scope set.</returns>
    procedure NormalizeScopes(Scopes: Text): Text
    var
        Items: List of [Text];
        Sorted: List of [Text];
        Item: Text;
        i: Integer;
        Inserted: Boolean;
        Result: Text;
    begin
        foreach Item in Scopes.ToLower().Replace('+', ' ').Split(' ') do
            if (Item.Trim() <> '') and (not Items.Contains(Item.Trim())) then
                Items.Add(Item.Trim());
        foreach Item in Items do begin
            Inserted := false;
            for i := 1 to Sorted.Count() do
                if (not Inserted) and (Item < Sorted.Get(i)) then begin
                    Sorted.Insert(i, Item);
                    Inserted := true;
                end;
            if not Inserted then
                Sorted.Add(Item);
        end;
        foreach Item in Sorted do
            if Result = '' then
                Result := Item
            else
                Result += ' ' + Item;
        exit(Result);
    end;

    /// <summary>
    /// Checks a granted scope set against the requested one. Each requested scope must be granted; each granted scope must be requested or
    /// a documented alias of a requested scope. Both sets expand the exact global, company and eui aliases documented by AutoXChange 0.85.760.
    /// </summary>
    /// <param name="RequestedSet">The normalized requested set.</param>
    /// <param name="GrantedSet">The normalized granted set.</param>
    /// <param name="Missing">Receives the requested scopes that were not granted.</param>
    /// <param name="Extra">Receives the granted scopes that were not requested.</param>
    /// <returns>Boolean. True when the sets match.</returns>
    procedure CheckGrantedScopes(RequestedSet: Text; GrantedSet: Text; var Missing: Text; var Extra: Text): Boolean
    var
        Requested: List of [Text];
        Granted: List of [Text];
        Item: Text;
    begin
        Missing := '';
        Extra := '';
        if RequestedSet <> '' then
            Requested := RequestedSet.Split(' ');
        if GrantedSet <> '' then
            Granted := GrantedSet.Split(' ');
        foreach Item in Requested do
            if not ContainsAllScopes(ExpandScopes(Item), ExpandScopes(GrantedSet)) then
                Missing := AddWord(Missing, Item);
        Requested := ExpandScopes(RequestedSet).Split(' ');
        Granted := ExpandScopes(GrantedSet).Split(' ');
        foreach Item in Granted do
            if not Requested.Contains(Item) then
                Extra := AddWord(Extra, Item);
        exit((Missing = '') and (Extra = ''));
    end;

    local procedure ContainsAllScopes(RequiredSet: Text; AvailableSet: Text): Boolean
    var
        Available: List of [Text];
        Item: Text;
    begin
        Available := AvailableSet.Split(' ');
        foreach Item in RequiredSet.Split(' ') do
            if not Available.Contains(Item) then
                exit(false);
        exit(true);
    end;

    local procedure ExpandScopes(ScopeSet: Text) Result: Text
    var
        Item: Text;
    begin
        // AutoXChange 0.85.760 /oauth2/token: exact documented aliases, no wildcard grants.
        foreach Item in ScopeSet.Split(' ') do
            case Item of
                'global':
                    Result := AddWord(Result, 'company:read document:receive document:send lookup');
                'company':
                    Result := AddWord(Result, 'company:read company:write');
                'eui':
                    Result := AddWord(Result, 'eui:open company:read company:write lookup receivables:assignments document:send document:receive invoice:receive invoice:send analysis');
                else
                    Result := AddWord(Result, Item);
            end;
        exit(NormalizeScopes(Result));
    end;

    /// <summary>
    /// Returns the documented Maventa scope names from a provider-supplied scope set and only a count of other words,
    /// so a key, token or other value echoed in the scope field never reaches an error, log or telemetry text.
    /// </summary>
    /// <param name="ScopeSet">The provider-supplied scope words.</param>
    /// <returns>Text. Documented names, plus the count of unrecognized words.</returns>
    procedure SafeScopeNames(ScopeSet: Text) Result: Text
    var
        Item: Text;
        Unknown: Integer;
    begin
        foreach Item in ScopeSet.Split(' ') do
            if Item <> '' then
                if IsDocumentedScope(Item) then
                    Result := AddWord(Result, Item)
                else
                    Unknown += 1;
        if Unknown > 0 then
            Result := AddWord(Result, StrSubstNo(ScopeUnknownTxt, Unknown));
    end;

    local procedure IsDocumentedScope(Item: Text): Boolean
    begin
        // AutoXChange 0.85.760 /oauth2/token scope names and aliases.
        exit(Item in ['global', 'company', 'eui', 'company:read', 'company:write', 'document:receive', 'document:send', 'lookup', 'validate',
            'eui:open', 'receivables:assignments', 'invoice:receive', 'invoice:send', 'analysis']);
    end;

    local procedure AddWord(Words: Text; Word: Text): Text
    begin
        if Words = '' then
            exit(Word);
        exit(Words + ' ' + Word);
    end;

    [NonDebuggable]
    local procedure ParseToken(ResponseText: Text; RequestedSet: Text; ConnectionCode: Code[20]; var Token: SecretText; var ExpiresIn: Integer): Boolean
    var
        Answer: JsonObject;
        Value: JsonToken;
        GrantedSet: Text;
        Missing: Text;
        Extra: Text;
    begin
        if not Answer.ReadFrom(ResponseText) then
            exit(false);
        if not Answer.Get('token_type', Value) then
            exit(false);
        if not Value.IsValue() then
            exit(false);
        if Value.AsValue().AsText().ToLower() <> 'bearer' then
            exit(false);
        if not Answer.Get('expires_in', Value) then
            exit(false);
        if not Value.IsValue() then
            exit(false);
        ExpiresIn := Value.AsValue().AsInteger();
        if ExpiresIn <= 0 then
            exit(false);
        GrantedSet := RequestedSet;
        if Answer.Get('scope', Value) then
            if Value.IsValue() then
                if not Value.AsValue().IsNull() then
                    GrantedSet := NormalizeScopes(Value.AsValue().AsText());
        if not CheckGrantedScopes(RequestedSet, GrantedSet, Missing, Extra) then begin
            if Missing <> '' then
                Error(ScopeMissingErr, Missing, ConnectionCode);
            Error(ScopeExtraErr, SafeScopeNames(Extra), ConnectionCode);
        end;
        if not Answer.Get('access_token', Value) then
            exit(false);
        if not Value.IsValue() then
            exit(false);
        if Value.AsValue().IsNull() then
            exit(false);
        if Value.AsValue().AsText() = '' then
            exit(false);
        Token := Value.AsValue().AsText();
        exit(true);
    end;

    /// <summary>
    /// Returns only recognized OAuth error codes. Unknown code/error values and all provider messages are never shown,
    /// because even a short, well-formed code may echo a key or token.
    /// </summary>
    /// <param name="ResponseText">The answer body.</param>
    /// <returns>Text. The sanitized code, or "none".</returns>
    [NonDebuggable]
    procedure SanitizedCode(ResponseText: Text): Text
    var
        Answer: JsonObject;
        Value: JsonToken;
        Candidate: Text;
    begin
        if Answer.ReadFrom(ResponseText) then
            if Answer.Get('code', Value) or Answer.Get('error', Value) then
                if Value.IsValue() then
                    if not Value.AsValue().IsNull() then
                        Candidate := Value.AsValue().AsText();
        case Candidate of
            'invalid_request', 'invalid_client', 'invalid_grant', 'unauthorized_client', 'unsupported_grant_type', 'invalid_scope',
            'invalid_token', 'insufficient_scope', 'server_error', 'temporarily_unavailable':
                exit(Candidate);
        end;
        exit(NoCodeTxt);
    end;

    local procedure HasCompany(ResponseText: Text): Boolean
    var
        Answer: JsonObject;
        Value: JsonToken;
    begin
        if not Answer.ReadFrom(ResponseText) then
            exit(false);
        if not Answer.Get('company', Value) then
            exit(false);
        exit(Value.IsObject());
    end;

    local procedure RenewMarginMs(): Integer
    begin
        exit(60000);
    end;

    local procedure KeyCode(Partner: Boolean; ConnectionCode: Code[20]; Vendor: Boolean): Code[50]
    begin
        if Vendor then
            exit(SecretCode(Partner, ConnectionCode, VendorSuffixTok));
        exit(SecretCode(Partner, ConnectionCode, UserSuffixTok));
    end;

    local procedure CodeFromSecret(SecretCodeValue: Code[50]): Text
    var
        Parts: List of [Text];
    begin
        Parts := Format(SecretCodeValue).Split('/');
        if Parts.Count() >= 2 then
            exit(Parts.Get(2));
        exit(SecretCodeValue);
    end;

    local procedure CheckExists(Partner: Boolean; ConnectionCode: Code[20])
    var
        MaventaSetup: Record "Maventa Setup ori";
        PartnerSetup: Record "Maventa Partner Setup ori";
    begin
        if Partner then begin
            if not PartnerSetup.Get(ConnectionCode) then
                Error(PartnerNotConfiguredErr, ConnectionCode);
        end else
            if not MaventaSetup.Get(ConnectionCode) then
                Error(CustomerNotConfiguredErr, ConnectionCode);
    end;

    /// <summary>Reads the environment of a connection back from the database, so a change in another session is seen before any HTTP.</summary>
    /// <param name="Partner">True for a partner connection.</param>
    /// <param name="ConnectionCode">The connection code.</param>
    /// <returns>Enum "Maventa Environment ori". The stored environment.</returns>
    procedure ReadBackEnvironment(Partner: Boolean; ConnectionCode: Code[20]): Enum "Maventa Environment ori"
    var
        MaventaSetup: Record "Maventa Setup ori";
        PartnerSetup: Record "Maventa Partner Setup ori";
    begin
        if Partner then begin
            PartnerSetup.ReadIsolation := IsolationLevel::ReadCommitted;
            if not PartnerSetup.Get(ConnectionCode) then
                Error(PartnerNotConfiguredErr, ConnectionCode);
            exit(PartnerSetup.Environment);
        end;
        MaventaSetup.ReadIsolation := IsolationLevel::ReadCommitted;
        if not MaventaSetup.Get(ConnectionCode) then
            Error(CustomerNotConfiguredErr, ConnectionCode);
        exit(MaventaSetup.Environment);
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Partner Setup ori", 'R')]
    local procedure ReadBillingReference(ConnectionCode: Code[20]): Guid
    var
        PartnerSetup: Record "Maventa Partner Setup ori";
    begin
        PartnerSetup.ReadIsolation := IsolationLevel::ReadCommitted;
        if not PartnerSetup.Get(ConnectionCode) then
            Error(PartnerNotConfiguredErr, ConnectionCode);
        exit(PartnerSetup."Billing Company Reference");
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Partner Setup ori", 'R')]
    local procedure ReadConnection(Partner: Boolean; ConnectionCode: Code[20]; var Environment: Enum "Maventa Environment ori"; var CompanyReference: Guid; var TokenCode: Code[50]; var ExpiresAt: DateTime; var CachedScopes: Text)
    var
        MaventaSetup: Record "Maventa Setup ori";
        PartnerSetup: Record "Maventa Partner Setup ori";
    begin
        if Partner then begin
            PartnerSetup.ReadIsolation := IsolationLevel::ReadCommitted;
            if not PartnerSetup.Get(ConnectionCode) then
                Error(PartnerNotConfiguredErr, ConnectionCode);
            Environment := PartnerSetup.Environment;
            CompanyReference := PartnerSetup."Partner Company Reference";
            TokenCode := PartnerSetup."Token Secret Code";
            ExpiresAt := PartnerSetup."Token Expires At";
            CachedScopes := PartnerSetup."Token Scopes";
            exit;
        end;
        MaventaSetup.ReadIsolation := IsolationLevel::ReadCommitted;
        if not MaventaSetup.Get(ConnectionCode) then
            Error(CustomerNotConfiguredErr, ConnectionCode);
        Environment := MaventaSetup.Environment;
        CompanyReference := MaventaSetup."Company Reference";
        TokenCode := MaventaSetup."Token Secret Code";
        ExpiresAt := MaventaSetup."Token Expires At";
        CachedScopes := MaventaSetup."Token Scopes";
    end;

    local procedure GetTimeout(Partner: Boolean; ConnectionCode: Code[20]): Integer
    var
        MaventaSetup: Record "Maventa Setup ori";
    begin
        if Partner then
            exit(MaventaHttp.DefaultTimeout());
        MaventaSetup.SetLoadFields("Timeout Milliseconds");
        if MaventaSetup.Get(ConnectionCode) then
            exit(MaventaSetup."Timeout Milliseconds");
        exit(MaventaHttp.DefaultTimeout());
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Setup ori", 'RM')]
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Partner Setup ori", 'RM')]
    local procedure SaveTokenMetadata(Partner: Boolean; ConnectionCode: Code[20]; ExpiresAt: DateTime; ScopeSet: Text)
    var
        MaventaSetup: Record "Maventa Setup ori";
        PartnerSetup: Record "Maventa Partner Setup ori";
    begin
        if Partner then begin
            PartnerSetup.Get(ConnectionCode);
            PartnerSetup."Token Expires At" := ExpiresAt;
            PartnerSetup."Token Scopes" := CopyStr(ScopeSet, 1, MaxStrLen(PartnerSetup."Token Scopes"));
            PartnerSetup.Modify();
            exit;
        end;
        MaventaSetup.Get(ConnectionCode);
        MaventaSetup."Token Expires At" := ExpiresAt;
        MaventaSetup."Token Scopes" := CopyStr(ScopeSet, 1, MaxStrLen(MaventaSetup."Token Scopes"));
        MaventaSetup.Modify();
    end;

    local procedure InvalidateToken(Partner: Boolean; ConnectionCode: Code[20])
    var
        MaventaSetup: Record "Maventa Setup ori";
        PartnerSetup: Record "Maventa Partner Setup ori";
    begin
        if Partner then begin
            PartnerSetup.Get(ConnectionCode);
            PartnerSetup."Token Expires At" := 0DT;
            PartnerSetup.ClearTokenCache();
            PartnerSetup.Modify();
            exit;
        end;
        MaventaSetup.Get(ConnectionCode);
        MaventaSetup."Token Expires At" := 0DT;
        MaventaSetup.ClearTokenCache();
        MaventaSetup.Modify();
    end;

    local procedure BumpRevision(Partner: Boolean; ConnectionCode: Code[20])
    var
        MaventaSetup: Record "Maventa Setup ori";
        PartnerSetup: Record "Maventa Partner Setup ori";
    begin
        if Partner then begin
            PartnerSetup.Get(ConnectionCode);
            PartnerSetup."Credential Revision" += 1;
            PartnerSetup.ClearTokenCache();
            PartnerSetup.Modify();
            exit;
        end;
        MaventaSetup.Get(ConnectionCode);
        MaventaSetup."Credential Revision" += 1;
        MaventaSetup.ClearTokenCache();
        MaventaSetup.Modify();
    end;

    /// <summary>Returns the credential revision of a connection.</summary>
    /// <param name="Partner">True for a partner connection.</param>
    /// <param name="ConnectionCode">The connection code.</param>
    /// <returns>Integer. The credential revision.</returns>
    procedure GetCredentialRevision(Partner: Boolean; ConnectionCode: Code[20]): Integer
    var
        MaventaSetup: Record "Maventa Setup ori";
        PartnerSetup: Record "Maventa Partner Setup ori";
    begin
        if Partner then begin
            if not PartnerSetup.Get(ConnectionCode) then
                Error(PartnerNotConfiguredErr, ConnectionCode);
            exit(PartnerSetup."Credential Revision");
        end;
        if not MaventaSetup.Get(ConnectionCode) then
            Error(CustomerNotConfiguredErr, ConnectionCode);
        exit(MaventaSetup."Credential Revision");
    end;

    /// <summary>Returns the SystemId of a connection record. A connection that is deleted and created again gets a new one.</summary>
    /// <param name="Partner">True for a partner connection.</param>
    /// <param name="ConnectionCode">The connection code; it must exist.</param>
    /// <returns>Guid. The SystemId of the connection record.</returns>
    procedure GetConnectionSystemId(Partner: Boolean; ConnectionCode: Code[20]): Guid
    var
        MaventaSetup: Record "Maventa Setup ori";
        PartnerSetup: Record "Maventa Partner Setup ori";
    begin
        if Partner then begin
            if not PartnerSetup.Get(ConnectionCode) then
                Error(PartnerNotConfiguredErr, ConnectionCode);
            exit(PartnerSetup.SystemId);
        end;
        if not MaventaSetup.Get(ConnectionCode) then
            Error(CustomerNotConfiguredErr, ConnectionCode);
        exit(MaventaSetup.SystemId);
    end;

    local procedure GetAppId(): Guid
    var
        AppInfo: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(AppInfo);
        exit(AppInfo.Id());
    end;
}
