namespace Origo.Bifrost.Maventa;

using Microsoft.Sales.Customer;
using Origo.Bifrost;
using System.Utilities;

/// <summary>Validates partner requests and owns their typed provider mapping and durable onboarding recovery.</summary>
codeunit 10075959 "Maventa Partner Mgt ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    trigger OnRun()
    begin
        if StagedLink then
            InsertCompanyLink(StagedSetup, StagedRequest, StagedProviderId, StagedApprovalId)
        else
            StoreStagedUserKey();
    end;

    var
        StagedSetup: Record "Maventa Partner Setup ori";
        TokenMgt: Codeunit "Maventa Token ori";
        Http: Codeunit "Maventa HTTP ori";
        Refusal: Codeunit "Maventa Refusal ori";
        ApprovalMgt: Codeunit "Maventa Approval Mgt ori";
        Parts: Codeunit "Maventa Contract Parts ori";
        StagedUserKey: SecretText;
        StagedReference: Code[50];
        StagedRequest: JsonObject;
        StagedProviderId: Guid;
        StagedApprovalId: Guid;
        StagedLink: Boolean;
        InputErr: Label 'The partner request has a missing, unknown or invalid field. Check the contract and prepare the request again.', Comment = 'is-IS=Í beiðni samstarfsaðila vantar reit eða reitur er óþekktur eða ógildur. Athugaðu samninginn og undirbúðu beiðnina aftur.';
        SetupErr: Label 'An enabled Test partner connection with its keys is required in this Business Central company.', Comment = 'is-IS=Virk prófunartenging samstarfsaðila með lyklum þarf að vera í þessu Business Central-fyrirtæki.';
        ProviderErr: Label 'Maventa refused the partner operation (HTTP %1, code %2). Check the connection and reconcile before trying another create.', Comment = '%1 = HTTP status, %2 = sanitized code, is-IS=Maventa hafnaði aðgerð samstarfsaðila (HTTP %1, kóði %2). Athugaðu tenginguna og stemmdu af áður en önnur stofnun er reynd.';
        AnswerErr: Label 'The Maventa answer did not match the contract. Reconcile this request before creating another.', Comment = 'is-IS=Svar Maventa samræmdist ekki samningnum. Stemdu þessa beiðni af áður en önnur er stofnuð.';
        CapabilityErr: Label 'Assign the explicit Maventa partner capability for this operation.', Comment = 'is-IS=Úthlutaðu sérstakri Maventa-samstarfsaðilaheimild fyrir þessa aðgerð.';
        NotFreeErr: Label 'This company is not confirmed FREE, or is already reachable. List reachable companies and use the confirmed local linking action instead.', Comment = 'is-IS=Ekki hefur verið staðfest að fyrirtækið sé laust eða það er þegar aðgengilegt. Sýndu aðgengileg fyrirtæki og notaðu staðfesta staðbundna tengiaðgerð í staðinn.';
        ExistingErr: Label 'A company link or onboarding already exists. Reconcile the existing intent; do not create another.', Comment = 'is-IS=Fyrirtækjatenging eða skráning er þegar til. Stemdu fyrirliggjandi beiðni af; stofnaðu ekki aðra.';
        SecretErr: Label 'The secure user reference is missing or belongs to another connection. Resolve it before preparing company creation.', Comment = 'is-IS=Örugga notandatilvísun vantar eða hún tilheyrir annarri tengingu. Leystu það áður en stofnun fyrirtækis er undirbúin.';
        PendingLbl: Label 'Approve the exact draft on Maventa Approvals, then call again with the same payload and approvalId. This type always commits.', Comment = 'is-IS=Samþykktu nákvæmlega þessi drög á síðunni Maventa-samþykktir og kallaðu aftur með sömu gögnum og approvalId. Þessi tegund framkvæmir alltaf Commit.';
        UnknownLbl: Label 'The create outcome is unknown. Reconcile the existing approval; never repeat the provider write. Resolve a user key on Maventa Approvals.', Comment = 'is-IS=Niðurstaða stofnunar er óviss. Stemdu fyrirliggjandi samþykkt af; endurtaktu aldrei stofnun hjá þjónustuveitanda. Leystu notandalykil á síðunni Maventa-samþykktir.';
        FailedLbl: Label 'The create was refused. Check the connection and prepare a new onboardingId only after correcting the cause.', Comment = 'is-IS=Stofnun var hafnað. Athugaðu tenginguna og undirbúðu nýtt onboardingId aðeins eftir að orsökin hefur verið leiðrétt.';
        StatusLbl: Label 'The company link was stored. Call again with the same approvalId to read its actual state.', Comment = 'is-IS=Fyrirtækjatengingin var vistuð. Kallaðu aftur með sama approvalId til að lesa raunverulega stöðu hennar.';
        UserSecretLbl: Label 'Maventa created-user API key', Comment = 'is-IS=API-lykill stofnaðs Maventa-notanda';
        PersonErr: Label 'Only a person with the partner administration capability can resolve or adopt a company from the app page.', Comment = 'is-IS=Aðeins einstaklingur með stjórnunarheimild samstarfsaðila getur leyst beiðni eða tengt fyrirtæki af síðu forritsins.';
        AdoptQst: Label 'Link this reachable Maventa company to the selected local customer? No company is created or authorized.', Comment = 'is-IS=Tengja þetta aðgengilega Maventa-fyrirtæki við valinn staðbundinn viðskiptamann? Ekkert fyrirtæki er stofnað eða auðkennt.';
        FreeMsg: Label 'No Maventa company exists for this customer yet. Create it with the person-approved Maventa.PartnerUser.Create and Maventa.PartnerCompany.Create on Maventa Approvals, then return here.', Comment = 'is-IS=Ekkert Maventa-fyrirtæki er til fyrir þennan viðskiptamann ennþá. Stofnaðu það með Maventa.PartnerUser.Create og Maventa.PartnerCompany.Create sem einstaklingur samþykkir á síðunni Maventa-samþykktir og komdu svo aftur hingað.';
        SupportMsg: Label 'The company is already registered at Maventa and your partner key cannot reach it. Maventa partner support must add a user by hand:\1. Create a Maventa user with Maventa.PartnerUser.Create: prepare it, approve it on Maventa Approvals, then execute it.\2. Contact Maventa partner support yourself with the user''s e-mail, the company name and the registration number. Then choose Mark Request Sent on Maventa Company Links.\3. When support sends the company UUID, enter it on Maventa Company Links and choose Link with Company UUID.\The app sends nothing to Maventa support.', Comment = 'is-IS=Fyrirtækið er þegar skráð hjá Maventa og samstarfsaðilalykillinn nær ekki til þess. Þjónustuver samstarfsaðila Maventa þarf að bæta notanda við handvirkt:\1. Stofnaðu Maventa-notanda með Maventa.PartnerUser.Create: undirbúðu, samþykktu á síðunni Maventa-samþykktir og framkvæmdu.\2. Hafðu sjálf(ur) samband við þjónustuverið og sendu netfang notandans, heiti fyrirtækisins og kennitölu þess. Veldu svo Merkja beiðni senda á síðunni Maventa-fyrirtækjatengingar.\3. Þegar þjónustuverið sendir UUID fyrirtækisins skaltu slá það inn á síðunni Maventa-fyrirtækjatengingar og velja Tengja með UUID fyrirtækis.\Forritið sendir ekkert til þjónustuvers Maventa.';
        AmbiguousErr: Label 'Maventa returned more than one reachable company for this customer. Nothing was linked. Contact Maventa partner support.', Comment = 'is-IS=Maventa skilaði fleiri en einu aðgengilegu fyrirtæki fyrir þennan viðskiptamann. Ekkert var tengt. Hafðu samband við þjónustuver samstarfsaðila Maventa.';
        LinkedMsg: Label 'The existing Maventa company was linked to the customer. Prepare and confirm its authorization next.', Comment = 'is-IS=Fyrirliggjandi Maventa-fyrirtæki var tengt viðskiptamanninum. Undirbúðu og staðfestu auðkenningu þess næst.';
        AuthorizedMsg: Label 'The existing Maventa company was linked to the customer. It is already authorized; Maventa authorizes a company once, so do not authorize it again.', Comment = 'is-IS=Fyrirliggjandi Maventa-fyrirtæki var tengt viðskiptamanninum. Það er þegar auðkennt; Maventa auðkennir fyrirtæki aðeins einu sinni, svo ekki auðkenna það aftur.';
        LinkedUnknownMsg: Label 'The existing Maventa company was linked to the customer, but Maventa did not report whether it is authorized. Refresh the status before you authorize anything.', Comment = 'is-IS=Fyrirliggjandi Maventa-fyrirtæki var tengt viðskiptamanninum en Maventa tilgreindi ekki hvort það er auðkennt. Uppfærðu stöðuna áður en eitthvað er auðkennt.';
        KennitalaErr: Label 'The customer has no valid ten-digit registration number. Correct the customer card. Nothing was changed.', Comment = 'is-IS=Viðskiptamaðurinn hefur ekki gilda tíu tölustafa kennitölu. Leiðréttu viðskiptamannaspjaldið. Engu var breytt.';
        CompanyIdErr: Label 'Enter the company UUID exactly as Maventa partner support sent it. Nothing was changed.', Comment = 'is-IS=Sláðu inn UUID fyrirtækisins nákvæmlega eins og þjónustuver samstarfsaðila Maventa sendi það. Engu var breytt.';
        MismatchErr: Label 'The company behind this UUID could not be confirmed to have the registration number of the customer. Nothing was linked. Check the UUID and the customer card.', Comment = 'is-IS=Ekki tókst að staðfesta að fyrirtækið að baki þessu UUID hafi kennitölu viðskiptamannsins. Ekkert var tengt. Athugaðu UUID-ið og viðskiptamannaspjaldið.';
        UserSelectErr: Label 'Select a completed Maventa user of this partner connection, with its key stored. Create one with Maventa.PartnerUser.Create.', Comment = 'is-IS=Veldu fullgerðan Maventa-notanda þessarar samstarfsaðilatengingar með vistaðan lykil. Stofnaðu notanda með Maventa.PartnerUser.Create.';
        WaitingExistsErr: Label 'A request for this customer is already marked as sent, or the customer is already linked. See the row on Maventa Company Links.', Comment = 'is-IS=Beiðni fyrir þennan viðskiptamann er þegar merkt send eða viðskiptamaðurinn er þegar tengdur. Sjá línuna á síðunni Maventa-fyrirtækjatengingar.';
        MarkSentQst: Label 'Have you sent the request to Maventa partner support yourself? The app sends nothing; the row only records that you did.', Comment = 'is-IS=Hefurðu sjálf(ur) sent beiðnina til þjónustuvers samstarfsaðila Maventa? Forritið sendir ekkert; línan skráir aðeins að þú hafir gert það.';
        LinkIdQst: Label 'Link the company of this UUID to the selected customer? Its registration number is checked first. No company is created or authorized.', Comment = 'is-IS=Tengja fyrirtækið að baki þessu UUID við valinn viðskiptamann? Kennitalan er athuguð fyrst. Ekkert fyrirtæki er stofnað eða auðkennt.';
        NotCreatedQst: Label 'Have you confirmed with Maventa that no user was created? Closing this intent allows a new create. Cancel unless confirmed.', Comment = 'is-IS=Hefurðu staðfest við Maventa að enginn notandi hafi verið stofnaður? Lokun þessarar beiðni leyfir nýja stofnun. Hættu við nema það hafi verið staðfest.';
        LinkUnverifiedErr: Label 'A connection can be set up only for a company link whose owner is verified. Nothing was changed.', Comment = 'is-IS=Aðeins er hægt að setja upp tengingu fyrir fyrirtækjatengingu með staðfestan eiganda. Engu var breytt.';
        LinkOtherCompanyErr: Label 'The company link belongs to another Business Central company. Nothing was changed.', Comment = 'is-IS=Fyrirtækjatengingin tilheyrir öðru Business Central-fyrirtæki. Engu var breytt.';
        LinkNoKeyErr: Label 'The company link has no stored user key. Nothing was changed.', Comment = 'is-IS=Fyrirtækjatengingin er ekki með vistaðan notandalykil. Engu var breytt.';
        LinkNotCreatedErr: Label 'The key of this company link does not belong to a Maventa user that this app created with Maventa.PartnerUser.Create. Nothing was changed.', Comment = 'is-IS=Lykill þessarar fyrirtækjatengingar tilheyrir ekki Maventa-notanda sem forritið stofnaði með Maventa.PartnerUser.Create. Engu var breytt.';
        LinkEnvironmentErr: Label 'The company link, its partner connection and the customer connection must all be in the Test environment. Nothing was changed.', Comment = 'is-IS=Fyrirtækjatengingin, samstarfsaðilatengingin og viðskiptavinatengingin verða allar að vera í Prófunarumhverfi. Engu var breytt.';
        LinkNoVendorKeyErr: Label 'The vendor key of partner connection %1 is not set. Nothing was changed.', Comment = '%1 = connection code, is-IS=Hugbúnaðarlykill samstarfsaðilatengingarinnar %1 hefur ekki verið skráður. Engu var breytt.';
        NewCodeMissingErr: Label 'No customer connection has the Maventa company of this link. Enter a new code in Connection Code and try again.', Comment = 'is-IS=Engin viðskiptavinatenging er með Maventa-fyrirtæki þessarar tengingar. Sláðu inn nýjan kóða í Kóði tengingar og reyndu aftur.';
        CodeTakenErr: Label 'The connection %1 already exists with another or no company reference. Enter a new code.', Comment = '%1 = connection code, is-IS=Tengingin %1 er þegar til með annarri eða engri tilvísun fyrirtækis. Sláðu inn nýjan kóða.';
        PickConnectionErr: Label 'Select one of the connections of this company. Nothing was changed.', Comment = 'is-IS=Veldu eina af tengingum þessa fyrirtækis. Engu var breytt.';
        CreateConnectionQst: Label 'Create the customer connection %1 for this company and copy the stored keys into it?', Comment = '%1 = connection code, is-IS=Stofna viðskiptavinatenginguna %1 fyrir þetta fyrirtæki og afrita vistuðu lyklana í hana?';
        ReplaceKeysQst: Label 'The connection %1 already has a key. Replace its keys with the keys of this company link? Saved tokens and open approvals are cleared.', Comment = '%1 = connection code, is-IS=Tengingin %1 er þegar með lykil. Skipta lyklum hennar út fyrir lykla þessarar fyrirtækjatengingar? Vistaðir tókar og opin samþykki eru hreinsuð.';
        CompanyReadRefusedErr: Label 'Maventa refused to read the company with the key of this link (HTTP %1, code %2).', Comment = '%1 = HTTP status, %2 = sanitized provider code, is-IS=Maventa neitaði að lesa fyrirtækið með lykli þessarar tengingar (HTTP %1, kóði %2).';
        CompanyReadInvalidErr: Label 'Maventa answered the company read without a company ID.', Comment = 'is-IS=Maventa svaraði lestri fyrirtækisins án auðkennis fyrirtækis.';
        CompanyDiffersErr: Label 'The key of this link reads another Maventa company than the link names.', Comment = 'is-IS=Lykill þessarar tengingar les annað Maventa-fyrirtæki en tengingin tilgreinir.';
        ConnectionKeptErr: Label '%1 The connection %2 was not changed.', Comment = '%1 = reason, %2 = connection code, is-IS=%1 Tengingunni %2 var ekki breytt.';
        ConnectionDisabledMsg: Label 'The connection %1 was created, but it is disabled and has no keys. %2', Comment = '%1 = connection code, %2 = reason, is-IS=Tengingin %1 var stofnuð en er óvirk og án lykla. %2';
        ConnectionChangedErr: Label 'The company link or the connection changed while Maventa was read. Nothing was changed. Try again.', Comment = 'is-IS=Fyrirtækjatengingin eða tengingin breyttist meðan lesið var hjá Maventa. Engu var breytt. Reyndu aftur.';
        ConnectionReadyMsg: Label 'The connection %1 is set up and enabled.', Comment = '%1 = connection code, is-IS=Tengingin %1 er uppsett og virk.';
        ConnectionNeedsAuthMsg: Label 'The connection %1 is set up and enabled. The company still needs authorization at Maventa.', Comment = '%1 = connection code, is-IS=Tengingin %1 er uppsett og virk. Fyrirtækið þarf enn auðkenningu hjá Maventa.';

    /// <summary>Adopts exactly one reachable RESERVED company after a person confirms; existing provider resources are unchanged.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Company Link ori", 'RI')]
    procedure Adopt(PartnerCode: Code[20]; CustomerNo: Code[20]; Country: Code[2]; BusinessId: Text): Guid
    var
        Setup: Record "Maventa Partner Setup ori";
        Customer: Record Customer;
        Link: Record "Maventa Company Link ori";
        Request: JsonObject;
        Availability: JsonObject;
        BusinessIds: JsonArray;
        Companies: JsonArray;
        Match: JsonObject;
        Item: JsonToken;
        Seen: List of [Guid];
        ProviderState: Text[30];
        OnboardingId: Guid;
        ApprovalId: Guid;
        ProviderId: Guid;
    begin
        CheckPerson();
        if (BusinessId = '') or (StrLen(BusinessId) > 30) then
            Error(InputErr);
        Request.Add('partnerCode', PartnerCode);
        Request.Add('country', Country);
        BusinessIds.Add(BusinessId);
        Request.Add('businessIds', BusinessIds);
        Validate(Request, 0, PartnerCode, OnboardingId, ApprovalId);
        RequireConnection(PartnerCode, true, Setup);
        if not Customer.Get(CustomerNo) then
            Error(InputErr);
        Availability := Lookup(PartnerCode, Country, BusinessIds);
        if Availability.GetArray('companies').GetObject(0).GetText('availability') <> 'RESERVED' then begin
            Message(FreeMsg);
            exit;
        end;
        Companies := Reachable(Setup, BusinessId, Country);
        foreach Item in Companies do begin
            if not Item.IsObject() then
                Error(AnswerErr);
            Match := Item.AsObject();
            if RequireText(Match, 'bid', 30, true) <> BusinessId then
                Error(AnswerErr);
            ProviderId := ProviderGuid(Match);
            if not Seen.Contains(ProviderId) then
                Seen.Add(ProviderId);
        end;
        if Seen.Count() = 0 then begin
            Message(SupportMsg);
            exit;
        end;
        if Seen.Count() > 1 then
            Error(AmbiguousErr);
        if not Confirm(AdoptQst, false) then
            exit;
        Link."Partner Code" := PartnerCode;
        Link."Provider Company Id" := Seen.Get(1);
        if not TryReadState(Setup, Link, ProviderState) then
            Error(AnswerErr);
        OnAfterAdoptStateRead(PartnerCode, Seen.Get(1));

        // Take the lock only after the provider read, which commits: the duplicate check and the write stay in one transaction.
        LockPartner(PartnerCode);
        Link.Reset();
        Link.ReadIsolation := IsolationLevel::UpdLock;
        Link.SetRange("Partner Code", PartnerCode);
        Link.SetRange(Environment, Setup.Environment);
        Link.SetRange("Provider Company Id", Seen.Get(1));
        if Link.FindFirst() then begin
            if (Link."Customer No." <> CustomerNo) or (Link."Business Id" <> BusinessId) then
                Error(ExistingErr);
            StoreReadState(Link, ProviderState);
            exit(Link."Link Id");
        end;
        if not FindWaiting(Setup, CustomerNo, Link) then
            InitLink(Setup, CustomerNo, Link);
        Link."Provider Company Id" := Seen.Get(1);
        Link.Country := Country;
        Link."Business Id" := CopyStr(BusinessId, 1, 30);
        Link."User Secret Code" := Setup."User Secret Code";
        Link."Owner Verified" := true;
        Link.Adopted := true;
        Link."Provider State" := ProviderState;
        SaveVerified(Link);
        exit(Link."Link Id");
    end;

    /// <summary>Tells the person what the company state of a newly linked company means. A null id shows nothing.</summary>
    /// <param name="LinkId">The link returned by Adopt or LinkWithCompanyId.</param>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Company Link ori", 'R')]
    procedure ShowLinked(LinkId: Guid)
    var
        Link: Record "Maventa Company Link ori";
    begin
        if IsNullGuid(LinkId) then
            exit;
        Link.Get(LinkId);
        case Link."Provider State" of
            'VERIFIED':
                Message(AuthorizedMsg);
            'UNVERIFIED':
                Message(LinkedMsg);
            else
                Message(LinkedUnknownMsg);
        end;
    end;

    /// <summary>Records that a person has sent the takeover request to Maventa partner support. Nothing is sent by the app.</summary>
    /// <param name="PartnerCode">The partner connection.</param>
    /// <param name="CustomerNo">The customer.</param>
    /// <param name="UserApprovalId">The completed Maventa.PartnerUser.Create whose e-mail was sent to support.</param>
    /// <returns>Guid. The waiting link, or a null id when the person cancels.</returns>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Company Link ori", 'RI')]
    procedure MarkRequestSent(PartnerCode: Code[20]; CustomerNo: Code[20]; UserApprovalId: Guid): Guid
    var
        Setup: Record "Maventa Partner Setup ori";
        Link: Record "Maventa Company Link ori";
        Kennitala: Text;
        Email: Text;
        Reference: Code[50];
    begin
        CheckPerson();
        RequireConnection(PartnerCode, true, Setup);
        Kennitala := CustomerKennitala(CustomerNo);
        SupportUser(Setup, UserApprovalId, Reference, Email);
        if not Confirm(MarkSentQst, false) then
            exit;
        LockPartner(PartnerCode);
        FilterCustomer(Setup, CustomerNo, Link);
        if not Link.IsEmpty() then
            Error(WaitingExistsErr);
        Link.Reset();
        InitLink(Setup, CustomerNo, Link);
        Link.Country := 'IS';
        Link."Business Id" := CopyStr(Kennitala, 1, 30);
        Link."Support Requested At" := CurrentDateTime();
        Link."Support User Email" := CopyStr(Email, 1, MaxStrLen(Link."Support User Email"));
        Link.Insert(true);
        exit(Link."Link Id");
    end;

    /// <summary>
    /// Links the company whose UUID Maventa partner support sent, using the key of the created user. The company must be listed for that
    /// user with the registration number of the customer; otherwise nothing changes. No company is created or authorized.
    /// </summary>
    /// <param name="PartnerCode">The partner connection.</param>
    /// <param name="CustomerNo">The customer.</param>
    /// <param name="UserApprovalId">The completed Maventa.PartnerUser.Create that support added to the company.</param>
    /// <param name="CompanyIdText">The company UUID from support.</param>
    /// <returns>Guid. The link, or a null id when the person cancels.</returns>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Company Link ori", 'RIM')]
    procedure LinkWithCompanyId(PartnerCode: Code[20]; CustomerNo: Code[20]; UserApprovalId: Guid; CompanyIdText: Text): Guid
    var
        Setup: Record "Maventa Partner Setup ori";
        Link: Record "Maventa Company Link ori";
        ProviderId: Guid;
        Kennitala: Text;
        Email: Text;
        Reference: Code[50];
        ProviderState: Text[30];
    begin
        CheckPerson();
        RequireConnection(PartnerCode, true, Setup);
        if not Evaluate(ProviderId, DelChr(CompanyIdText, '<>', ' ')) then
            Error(CompanyIdErr);
        if IsNullGuid(ProviderId) then
            Error(CompanyIdErr);
        Kennitala := CustomerKennitala(CustomerNo);
        SupportUser(Setup, UserApprovalId, Reference, Email);
        if not Confirm(LinkIdQst, false) then
            exit;
        Commit();
        CheckCompanyIdentity(Setup, ProviderId, Reference, Kennitala);
        Link."Partner Code" := PartnerCode;
        Link."Provider Company Id" := ProviderId;
        Link."User Secret Code" := Reference;
        Link."Own User Identity" := true;
        if not TryReadState(Setup, Link, ProviderState) then
            Error(AnswerErr);

        // Recheck the selections and take the locks only after the provider reads.
        if CustomerKennitala(CustomerNo) <> Kennitala then
            Error(MismatchErr);
        SupportUser(Setup, UserApprovalId, Reference, Email);
        LockPartner(PartnerCode);
        Link.Reset();
        Link.ReadIsolation := IsolationLevel::UpdLock;
        Link.SetRange("Partner Code", PartnerCode);
        Link.SetRange(Environment, Setup.Environment);
        Link.SetRange("Provider Company Id", ProviderId);
        if Link.FindFirst() then begin
            if (Link."Customer No." <> CustomerNo) or (Link."BC Company Id" <> CompanyProperty.Id()) then
                Error(ExistingErr);
            StoreReadState(Link, ProviderState);
            exit(Link."Link Id");
        end;
        if not FindWaiting(Setup, CustomerNo, Link) then
            InitLink(Setup, CustomerNo, Link);
        Link."Provider Company Id" := ProviderId;
        Link.Country := 'IS';
        Link."Business Id" := CopyStr(Kennitala, 1, 30);
        Link."User Secret Code" := Reference;
        Link."Own User Identity" := true;
        Link."Owner Verified" := true;
        Link.Adopted := true;
        Link."Provider State" := ProviderState;
        SaveVerified(Link);
        exit(Link."Link Id");
    end;

    local procedure CheckCompanyIdentity(Setup: Record "Maventa Partner Setup ori"; ProviderId: Guid; Reference: Code[50]; Kennitala: Text)
    var
        Companies: JsonArray;
        Item: JsonToken;
        Company: JsonObject;
        AccessToken: SecretText;
        Body: Text;
        Status: Integer;
        ListedId: Guid;
    begin
        AccessToken := TokenMgt.GetLinkReadToken(Setup.Code, ProviderId, Reference);
        Commit();
        if not TryRead(Setup.Environment, '/v1/companies?bid=' + Encode(Kennitala) + '&country=IS', AccessToken, Status, Body) then
            Error(ProviderErr, Status, 'none');
        if Status <> 200 then
            Error(ProviderErr, Status, TokenMgt.SanitizedCode(Body));
        if not Companies.ReadFrom(Body) then
            Error(MismatchErr);
        if Companies.Count() = 0 then
            Error(MismatchErr);
        foreach Item in Companies do begin
            if not Item.IsObject() then
                Error(MismatchErr);
            Company := Item.AsObject();
            if Parts.TextProperty(Company, 'bid') <> Kennitala then
                Error(MismatchErr);
            if not TryProviderGuid(Company, ListedId) then
                Error(MismatchErr);
            if ListedId <> ProviderId then
                Error(MismatchErr);
        end;
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Approval ori", 'R')]
    local procedure SupportUser(Setup: Record "Maventa Partner Setup ori"; UserApprovalId: Guid; var Reference: Code[50]; var Email: Text)
    var
        Approval: Record "Maventa Approval ori";
        SecretStore: Codeunit "Secret Store ori";
        Draft: JsonObject;
        DraftStream: InStream;
        DraftText: Text;
    begin
        if not Approval.Get(UserApprovalId) then
            Error(UserSelectErr);
        if (Approval."Connection Kind" <> ApprovalMgt.PartnerKind()) or (Approval."Connection Code" <> Setup.Code) or
           (Approval.Operation <> TypeName(3)) or (Approval.State <> Approval.State::Completed)
        then
            Error(UserSelectErr);
        Reference := UserReference(Approval."Request Id");
        if not SecretStore.IsSet(AppId(), Reference) then
            Error(UserSelectErr);
        Approval.CalcFields("Canonical Request");
        Approval."Canonical Request".CreateInStream(DraftStream, TextEncoding::UTF8);
        DraftStream.ReadText(DraftText);
        if not Draft.ReadFrom(DraftText) then
            Error(UserSelectErr);
        Email := Parts.TextProperty(Draft, 'email');
    end;

    /// <summary>Returns the e-mail of a selectable created user, or refuses the selection.</summary>
    /// <param name="PartnerCode">The partner connection.</param>
    /// <param name="UserApprovalId">The user-create approval.</param>
    /// <returns>Text. The e-mail.</returns>
    procedure SupportUserEmail(PartnerCode: Code[20]; UserApprovalId: Guid) Email: Text
    var
        Setup: Record "Maventa Partner Setup ori";
        Reference: Code[50];
    begin
        RequireConnection(PartnerCode, true, Setup);
        SupportUser(Setup, UserApprovalId, Reference, Email);
    end;

    local procedure CustomerKennitala(CustomerNo: Code[20]) Kennitala: Text
    var
        Customer: Record Customer;
        AuthMgt: Codeunit "Maventa Auth Mgt ori";
    begin
        Customer.SetLoadFields("Registration Number");
        if not Customer.Get(CustomerNo) then
            Error(InputErr);
        if not AuthMgt.TryNormalize(Customer."Registration Number", Kennitala) then
            Error(KennitalaErr);
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Partner Setup ori", 'R')]
    local procedure LockPartner(PartnerCode: Code[20])
    var
        Setup: Record "Maventa Partner Setup ori";
    begin
        // Serializes the duplicate check and the write of company links of one partner connection.
        Setup.ReadIsolation := IsolationLevel::UpdLock;
        Setup.Get(PartnerCode);
    end;

    local procedure FilterCustomer(Setup: Record "Maventa Partner Setup ori"; CustomerNo: Code[20]; var Link: Record "Maventa Company Link ori")
    begin
        Link.SetRange("Partner Code", Setup.Code);
        Link.SetRange(Environment, Setup.Environment);
        Link.SetRange("BC Company Id", CompanyProperty.Id());
        Link.SetRange("Customer No.", CustomerNo);
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Company Link ori", 'R')]
    local procedure FindWaiting(Setup: Record "Maventa Partner Setup ori"; CustomerNo: Code[20]; var Link: Record "Maventa Company Link ori") Found: Boolean
    begin
        Link.Reset();
        Link.ReadIsolation := IsolationLevel::UpdLock;
        FilterCustomer(Setup, CustomerNo, Link);
        Link.SetFilter("Support Requested At", '<>%1', 0DT);
        Found := Link.FindFirst();
        Link.Reset();
    end;

    local procedure InitLink(Setup: Record "Maventa Partner Setup ori"; CustomerNo: Code[20]; var Link: Record "Maventa Company Link ori")
    begin
        Clear(Link);
        Link.Init();
        Link."Link Id" := CreateGuid();
        Link."Partner Code" := Setup.Code;
        Link.Environment := Setup.Environment;
        Link."BC Company Id" := CompanyProperty.Id();
        Link."Customer No." := CustomerNo;
    end;

    /// <summary>The state just read replaces the cached one of an existing link, which gates authorization. The identity is kept.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Company Link ori", 'RM')]
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Auth Request ori", 'RM')]
    local procedure StoreReadState(var Link: Record "Maventa Company Link ori"; ProviderState: Text[30])
    var
        AuthRequest: Record "Maventa Auth Request ori";
    begin
        Link."Provider State" := ProviderState;
        Link.Modify(true);
        AuthRequest.SetRange("Link Id", Link."Link Id");
        AuthRequest.ModifyAll("Provider State", ProviderState);
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Company Link ori", 'RIM')]
    local procedure SaveVerified(var Link: Record "Maventa Company Link ori")
    var
        Existing: Record "Maventa Company Link ori";
    begin
        Clear(Link."Support Requested At");
        Clear(Link."Support User Email");
        if Existing.Get(Link."Link Id") then
            Link.Modify(true)
        else
            Link.Insert(true);
    end;

    /// <summary>Resolves only an Unknown User.Create from the person-only approvals page. No message exposes this operation.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Approval ori", 'RM')]
    procedure ResolveUser(ApprovalId: Guid; StoreKey: Boolean)
    var
        Approval: Record "Maventa Approval ori";
        SecretStore: Codeunit "Secret Store ori";
        Reference: Code[50];
    begin
        CheckPerson();
        Approval.ReadIsolation := IsolationLevel::UpdLock;
        Approval.Get(ApprovalId);
        if (Approval."Connection Kind" <> ApprovalMgt.PartnerKind()) or (Approval.Operation <> TypeName(3)) or (Approval.State <> Approval.State::Unknown) then
            Error(InputErr);
        Reference := UserReference(Approval."Request Id");
        if StoreKey then begin
            SecretStore.Register(AppId(), Reference, UserSecretLbl, Enum::"Secret Scope ori"::Company);
            if not SecretStore.SetFromDialog(AppId(), Reference) then
                exit;
            if not SecretStore.IsSet(AppId(), Reference) then
                Error(SecretErr);
            ApprovalMgt.RecordOperationOutcome(true, TypeName(3), ApprovalId, Approval.State::Completed, Approval."Outcome HTTP Status", Approval);
        end else begin
            if not Confirm(NotCreatedQst, false) then
                exit;
            ApprovalMgt.RecordOperationOutcome(true, TypeName(3), ApprovalId, Approval.State::Failed, Approval."Outcome HTTP Status", Approval);
        end;
    end;

    /// <summary>
    /// Sets up the customer connection of a linked company for a person: fills or creates it with the link's company, copies the
    /// link's user key and the partner vendor key inside Secret Store and enables it. The company is read with the link's key
    /// before anything is written. No key is shown, returned or logged.
    /// </summary>
    /// <param name="LinkId">The company link.</param>
    /// <param name="NewCode">The code of the connection to create when no connection has the company of the link.</param>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Company Link ori", 'R')]
    procedure SetUpConnection(LinkId: Guid; NewCode: Code[20])
    var
        Partner: Record "Maventa Partner Setup ori";
        Link: Record "Maventa Company Link ori";
        CurrentLink: Record "Maventa Company Link ori";
        Connection: Record "Maventa Setup ori";
        Revision: Integer;
        IsNew: Boolean;
        CompanyRead: Boolean;
        ReadError: Text;
    begin
        CheckPerson();
        TokenMgt.CheckCapability(false);
        CheckSetUpLink(LinkId, Link, Partner);
        if not FindTargetConnection(Link, NewCode, Connection, IsNew) then
            exit;
        if IsNew then begin
            if not Confirm(CreateConnectionQst, false, Connection.Code) then
                exit;
        end else
            if TokenMgt.IsKeySet(Connection."User Secret Code") or TokenMgt.IsKeySet(Connection."Vendor Secret Code") then
                if not Confirm(ReplaceKeysQst, false, Connection.Code) then
                    exit;
        Revision := Connection."Credential Revision";

        // Read first, write after: nothing is stored until the key of the link has read the company of the link.
        CompanyRead := TryReadLinkCompany(Partner, Link);
        if not CompanyRead then begin
            ReadError := GetLastErrorText();
            if not IsNew then
                Error(ConnectionKeptErr, ReadError, Connection.Code);
        end;

        CheckSetUpLink(LinkId, CurrentLink, Partner);
        if (CurrentLink."Provider Company Id" <> Link."Provider Company Id") or (CurrentLink."User Secret Code" <> Link."User Secret Code") then
            Error(ConnectionChangedErr);
        if IsNew then begin
            Connection.Environment := Link.Environment;
            Connection."Company Reference" := Link."Provider Company Id";
            Connection.Insert(true);
        end else begin
            Connection.ReadIsolation := IsolationLevel::UpdLock;
            Connection.Get(Connection.Code);
            if (Connection."Credential Revision" <> Revision) or (Connection."Company Reference" <> Link."Provider Company Id") or
               (Connection.Environment <> Link.Environment)
            then
                Error(ConnectionChangedErr);
        end;
        if not CompanyRead then begin
            Message(ConnectionDisabledMsg, Connection.Code, ReadError);
            exit;
        end;

        TokenMgt.CopyLinkKeys(Partner.Code, Link."User Secret Code", Connection.Code);
        Connection.Get(Connection.Code);
        Connection.Validate(Enabled, true);
        Connection.Modify(true);
        if Link."Provider State" = 'VERIFIED' then
            Message(ConnectionReadyMsg, Connection.Code)
        else
            Message(ConnectionNeedsAuthMsg, Connection.Code);
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Company Link ori", 'R')]
    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Partner Setup ori", 'R')]
    local procedure CheckSetUpLink(LinkId: Guid; var Link: Record "Maventa Company Link ori"; var Partner: Record "Maventa Partner Setup ori")
    begin
        Link.ReadIsolation := IsolationLevel::ReadCommitted;
        if not Link.Get(LinkId) then
            Error(LinkUnverifiedErr);
        if Link."BC Company Id" <> CompanyProperty.Id() then
            Error(LinkOtherCompanyErr);
        if not Link."Owner Verified" or IsNullGuid(Link."Provider Company Id") then
            Error(LinkUnverifiedErr);
        if not TokenMgt.IsKeySet(Link."User Secret Code") then
            Error(LinkNoKeyErr);
        if not Partner.Get(Link."Partner Code") then
            Error(SetupErr);
        if (Link.Environment <> Partner.Environment) or (Link.Environment <> Link.Environment::Test) then
            Error(LinkEnvironmentErr);
        RequireConnection(Link."Partner Code", true, Partner);
        if (Link."User Secret Code" = Partner."User Secret Code") or not IsCreatedUserKey(Link) then
            Error(LinkNotCreatedErr);
        if not TokenMgt.IsKeySet(Partner."Vendor Secret Code") then
            Error(LinkNoVendorKeyErr, Partner.Code);
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Approval ori", 'R')]
    local procedure IsCreatedUserKey(Link: Record "Maventa Company Link ori"): Boolean
    var
        Approval: Record "Maventa Approval ori";
    begin
        Approval.SetLoadFields("Request Id");
        Approval.SetRange("Connection Kind", ApprovalMgt.PartnerKind());
        Approval.SetRange("Connection Code", Link."Partner Code");
        Approval.SetRange(Operation, TypeName(3));
        Approval.SetRange(State, Approval.State::Completed);
        if Approval.FindSet() then
            repeat
                if UserReference(Approval."Request Id") = Link."User Secret Code" then
                    exit(true);
            until Approval.Next() = 0;
    end;

    local procedure FindTargetConnection(Link: Record "Maventa Company Link ori"; NewCode: Code[20]; var Connection: Record "Maventa Setup ori"; var IsNew: Boolean): Boolean
    var
        Matches: Record "Maventa Setup ori";
    begin
        Matches.FilterGroup(2);
        Matches.SetRange("Company Reference", Link."Provider Company Id");
        Matches.FilterGroup(0);
        case Matches.Count() of
            0:
                begin
                    if NewCode = '' then
                        Error(NewCodeMissingErr);
                    TokenMgt.CheckConnectionCode(NewCode);
                    if Connection.Get(NewCode) then
                        Error(CodeTakenErr, NewCode);
                    Connection.Init();
                    Connection.Code := NewCode;
                    IsNew := true;
                    exit(true);
                end;
            1:
                Matches.FindFirst();
            else begin
                if Page.RunModal(Page::"Maventa Setup ori", Matches) <> Action::LookupOK then
                    exit(false);
                if Matches."Company Reference" <> Link."Provider Company Id" then
                    Error(PickConnectionErr);
            end;
        end;
        Connection.Get(Matches.Code);
        if Connection.Environment <> Link.Environment then
            Error(LinkEnvironmentErr);
        exit(true);
    end;

    [TryFunction]
    local procedure TryReadLinkCompany(Partner: Record "Maventa Partner Setup ori"; Link: Record "Maventa Company Link ori")
    var
        Answer: JsonObject;
        Company: JsonToken;
        AccessToken: SecretText;
        EmptyBody: SecretText;
        Body: Text;
        Status: Integer;
        CompanyId: Guid;
    begin
        AccessToken := TokenMgt.GetLinkReadToken(Partner.Code, Link."Provider Company Id", Link."User Secret Code");
        Http.Send(Partner.Environment, 'GET', '/oauth2/current', EmptyBody, false, AccessToken, true, Http.DefaultTimeout(), true, '', Status, Body);
        if Status <> 200 then
            Error(CompanyReadRefusedErr, Status, TokenMgt.SanitizedCode(Body));
        if not Answer.ReadFrom(Body) then
            Error(CompanyReadInvalidErr);
        if not Answer.Get('company', Company) then
            Error(CompanyReadInvalidErr);
        if not Company.IsObject() then
            Error(CompanyReadInvalidErr);
        if not Evaluate(CompanyId, Parts.TextProperty(Company.AsObject(), 'id')) then
            Error(CompanyReadInvalidErr);
        if CompanyId <> Link."Provider Company Id" then
            Error(CompanyDiffersErr);
    end;

    local procedure CheckPerson()
    begin
        if not GuiAllowed() then
            Error(PersonErr);
        TokenMgt.CheckCapability(true);
    end;

    /// <summary>Executes the validated operation. Company creation is also callable by the customer administration page.</summary>
    procedure Execute(Operation: Integer; Request: JsonObject) Result: JsonObject
    var
        PartnerCode: Code[20];
        OnboardingId: Guid;
        ApprovalId: Guid;
    begin
        if not IsEnabled(Operation >= 2) then
            Error(CapabilityErr);
        Validate(Request, Operation, PartnerCode, OnboardingId, ApprovalId);
        case Operation of
            0:
                exit(Lookup(PartnerCode, Request.GetText('country'), Request.GetArray('businessIds')));
            1:
                exit(ListCompanies(PartnerCode, RequireText(Request, 'businessId', 250, false), RequireText(Request, 'country', 2, false)));
            2, 3:
                exit(Create(Operation, Request, PartnerCode, OnboardingId, ApprovalId));
        end;
        Error(InputErr);
    end;

    local procedure Create(Operation: Integer; Request: JsonObject; PartnerCode: Code[20]; OnboardingId: Guid; ApprovalId: Guid) Result: JsonObject
    var
        Setup: Record "Maventa Partner Setup ori";
        Approval: Record "Maventa Approval ori";
        SecretStore: Codeunit "Secret Store ori";
        Canonical: Text;
        OperationName: Text[100];
        Reference: Code[50];
        SendWrite: Boolean;
    begin
        RequireConnection(PartnerCode, true, Setup);
        OperationName := TypeName(Operation);
        Canonical := CanonicalRequest(Request, Operation);
        Reference := UserReference(OnboardingId);
        if IsNullGuid(ApprovalId) then begin
            if Operation = 2 then
                CheckCompanyDraft(Setup, Request, OnboardingId);
            ApprovalId := ApprovalMgt.CreatePending(true, PartnerCode, OperationName, OnboardingId, CopyStr(OperationName, 1, 250), Canonical);
            Result.Add('approvalId', LowerCase(Format(ApprovalId, 0, 4)));
            Result.Add('status', 'PendingApproval');
            Result.Add('nextStep', PendingLbl);
            exit;
        end;
        // Read the bound state first, so terminal replay never repeats the FREE preflight.
        Approval.Get(ApprovalId);
        if (Approval."Request Id" <> OnboardingId) or (Approval."Connection Kind" <> ApprovalMgt.PartnerKind()) or
           (Approval."Connection Code" <> PartnerCode) or (Approval.Operation <> OperationName) or
           (Approval."Payload SHA256" <> ApprovalMgt.PayloadHash(Canonical)) then
            Error(InputErr);
        ApprovalMgt.CheckConnection(Approval); // Before the preflight, so a replaced connection makes no provider call.
        if (Operation = 2) and (Approval.State = Approval.State::Approved) then
            CheckCompanyDraft(Setup, Request, OnboardingId);
        SendWrite := ApprovalMgt.ConsumeOperationByApprovalId(true, OperationName, ApprovalId, PartnerCode, Canonical, Http.DefaultTimeout(), Approval);
        if SendWrite then
            if Operation = 3 then
                CreateUser(Setup, Request, Reference, Approval)
            else
                CreateCompany(Setup, Request, Approval);
        if (Operation = 3) and (Approval.State = Approval.State::Unknown) then
            if SecretStore.IsSet(AppId(), Reference) then
                ApprovalMgt.RecordOperationOutcome(true, OperationName, ApprovalId, Approval.State::Completed, Approval."Outcome HTTP Status", Approval);
        if (Operation = 2) and (Approval.State = Approval.State::Unknown) then
            ReconcileCompany(Setup, Request, Approval);
        if Operation = 3 then begin
            Result.Add('userReference', Reference);
            Result.Add('secretStored', SecretStore.IsSet(AppId(), Reference));
            Result.Add('created', Approval.State = Approval.State::Completed);
            if (Approval.State = Approval.State::Completed) and not SecretStore.IsSet(AppId(), Reference) then begin
                Result.Add('status', 'Unknown');
                Result.Add('nextStep', UnknownLbl);
                exit;
            end;
        end else
            if Approval.State = Approval.State::Completed then
                exit(CompanyResult(Setup, Approval));
        if Approval.State = Approval.State::Completed then
            exit;
        if (Approval."Outcome HTTP Status" >= 400) and (Approval."Outcome HTTP Status" <= 499) then begin
            Result.Add('httpStatus', Approval."Outcome HTTP Status");
            Result.Add('reason', Refusal.Display(Approval."Refusal Reason", Approval."Outcome HTTP Status", SendWrite));
        end;
        case Approval.State of
            Approval.State::Consumed:
                begin
                    Result.Add('status', 'InProgress');
                    Result.Add('nextStep', UnknownLbl);
                end;
            Approval.State::Failed:
                begin
                    Result.Add('status', 'Failed');
                    Result.Add('nextStep', FailedLbl);
                end;
            else begin
                Result.Add('status', 'Unknown');
                Result.Add('nextStep', UnknownLbl);
            end;
        end;
    end;

    [NonDebuggable]
    local procedure CreateUser(Setup: Record "Maventa Partner Setup ori"; Request: JsonObject; Reference: Code[50]; var Approval: Record "Maventa Approval ori")
    var
        Body: SecretText;
        Answer: JsonObject;
        KeyValue: SecretText;
        ResponseText: Text;
        Status: Integer;
        Stored: Boolean;
        ReasonText: Text[250];
    begin
        // All failures after the committed claim remain Unknown; the key is never returned or logged.
        if TryUserWrite(Setup, Request, Body, Status, ResponseText) then
            if Status = 201 then
                if Answer.ReadFrom(ResponseText) then
                    if Parts.TextProperty(Answer, 'user_api_key') <> '' then begin
                        KeyValue := Parts.TextProperty(Answer, 'user_api_key');
                        Clear(Answer);
                        Clear(ResponseText);
                        Stored := TryStoreUserKey(Reference, KeyValue);
                    end;
        ReasonText := Refusal.Reason(ResponseText, Status, Request, '', false);
        Clear(Body);
        Clear(KeyValue);
        Clear(Answer);
        Clear(ResponseText);
        if Stored then
            ApprovalMgt.RecordOperationOutcome(true, TypeName(3), Approval."Approval Id", Approval.State::Completed, Status, Approval)
        else
            ApprovalMgt.RecordOperationOutcome(true, TypeName(3), Approval."Approval Id", FailureState(Status), Status, ReasonText, Approval);
    end;

    [TryFunction]
    [NonDebuggable]
    local procedure TryUserWrite(Setup: Record "Maventa Partner Setup ori"; Request: JsonObject; var Body: SecretText; var Status: Integer; var ResponseText: Text)
    var
        SecretStore: Codeunit "Secret Store ori";
        VendorKey: SecretText;
        Payload: JsonObject;
    begin
        if not SecretStore.TryGet(AppId(), Setup."Vendor Secret Code", VendorKey) then
            Error(SetupErr);
        Payload.Add('vendor_api_key', '');
        Payload.Add('email', Request.GetText('email'));
        Payload.Add('first_name', RequireText(Request, 'firstName', 50, false));
        Payload.Add('last_name', RequireText(Request, 'lastName', 50, false));
        Payload.WriteWithSecretsTo('$.vendor_api_key', VendorKey, Body);
        Clear(Payload);
        Clear(VendorKey);
        Http.SendCreate(Setup.Environment, '/v1/users', Body, 'application/json', '', Status, ResponseText);
    end;

    [NonDebuggable]
    local procedure TryStoreUserKey(Reference: Code[50]; KeyValue: SecretText) Stored: Boolean
    var
        StorageRunner: Codeunit "Maventa Partner Mgt ori";
    begin
        StorageRunner.StageUserKey(Reference, KeyValue);
        Stored := StorageRunner.Run();
        Clear(StorageRunner);
    end;

    /// <summary>Stages an in-memory secret for a separate atomic storage transaction; no provider call or message exposes it.</summary>
    [NonDebuggable]
    internal procedure StageUserKey(Reference: Code[50]; KeyValue: SecretText)
    begin
        TokenMgt.CheckCapability(true);
        StagedReference := Reference;
        StagedUserKey := KeyValue;
    end;

    [NonDebuggable]
    local procedure StoreStagedUserKey()
    var
        SecretStore: Codeunit "Secret Store ori";
        Refuse: Boolean;
    begin
        TokenMgt.CheckCapability(true);
        if (StagedReference = '') or StagedUserKey.IsEmpty() then
            Error(SecretErr);
        OnBeforeStoreUserKey(Refuse);
        if Refuse then
            Error(SecretErr);
        SecretStore.Register(AppId(), StagedReference, UserSecretLbl, Enum::"Secret Scope ori"::Company);
        SecretStore.Set(AppId(), StagedReference, StagedUserKey);
        if not SecretStore.IsSet(AppId(), StagedReference) then
            Error(SecretErr);
        Clear(StagedUserKey);
        Clear(StagedReference);
    end;

    /// <summary>Derives the stable company-scoped secret reference before the provider write.</summary>
    procedure UserReference(OnboardingId: Guid): Code[50]
    begin
        exit(CopyStr('P/U/' + UpperCase(DelChr(Format(OnboardingId, 0, 4), '=', '-')), 1, 50));
    end;

    local procedure CheckCompanyDraft(Setup: Record "Maventa Partner Setup ori"; Request: JsonObject; OnboardingId: Guid)
    var
        Customer: Record Customer;
        Link: Record "Maventa Company Link ori";
        UserApproval: Record "Maventa Approval ori";
        SecretStore: Codeunit "Secret Store ori";
        Reference: Code[50];
        BusinessIds: JsonArray;
        Availability: JsonObject;
        Company: JsonObject;
        ReachableCompanies: JsonArray;
    begin
        if not Customer.Get(Request.GetText('customerNo')) then
            Error(InputErr);
        Reference := CopyStr(Request.GetText('userReference'), 1, 50);
        if Reference <> Setup."User Secret Code" then begin
            UserApproval.SetRange("Connection Kind", ApprovalMgt.PartnerKind());
            UserApproval.SetRange("Connection Code", Setup.Code);
            UserApproval.SetRange(Operation, TypeName(3));
            UserApproval.SetRange(State, UserApproval.State::Completed);
            if UserApproval.FindSet() then
                repeat
                    if UserReference(UserApproval."Request Id") = Reference then
                        break;
                until UserApproval.Next() = 0;
            if UserReference(UserApproval."Request Id") <> Reference then
                Error(SecretErr);
        end;
        if not SecretStore.IsSet(AppId(), Reference) then
            Error(SecretErr);
        Link.SetRange("Partner Code", Setup.Code);
        Link.SetRange(Environment, Setup.Environment);
        Link.SetRange("Business Id", Request.GetText('businessId'));
        if not Link.IsEmpty() then
            Error(ExistingErr);
        Link.SetRange("Business Id");
        Link.SetRange("Onboarding Id", OnboardingId);
        if not Link.IsEmpty() then
            Error(ExistingErr);
        BusinessIds.Add(Request.GetText('businessId'));
        Availability := Lookup(Setup.Code, Request.GetText('country'), BusinessIds);
        Company := Availability.GetArray('companies').GetObject(0);
        if Company.GetText('availability') <> 'FREE' then
            Error(NotFreeErr);
        ReachableCompanies := Reachable(Setup, Request.GetText('businessId'), Request.GetText('country'));
        if ReachableCompanies.Count() <> 0 then
            Error(NotFreeErr);
    end;

    local procedure CreateCompany(Setup: Record "Maventa Partner Setup ori"; Request: JsonObject; var Approval: Record "Maventa Approval ori")
    var
        ProviderId: Guid;
        Status: Integer;
        ResponseText: Text;
        ReasonText: Text[250];
    begin
        if TryCompanyWrite(Setup, Request, Status, ResponseText) then
            if Status = 201 then
                if TryCompanyId(ResponseText, ProviderId) then
                    if TryInsertLink(Setup, Request, ProviderId, Approval."Approval Id") then begin
                        Commit();
                        ApprovalMgt.RecordOperationOutcome(true, TypeName(2), Approval."Approval Id", Approval.State::Completed, Status, Approval);
                        exit;
                    end;
        ReasonText := Refusal.Reason(ResponseText, Status, Request, '', false);
        Clear(ResponseText);
        ApprovalMgt.RecordOperationOutcome(true, TypeName(2), Approval."Approval Id", FailureState(Status), Status, ReasonText, Approval);
    end;

    [TryFunction]
    [NonDebuggable]
    local procedure TryCompanyWrite(Setup: Record "Maventa Partner Setup ori"; Request: JsonObject; var Status: Integer; var ResponseText: Text)
    var
        SecretStore: Codeunit "Secret Store ori";
        VendorKey: SecretText;
        UserKey: SecretText;
        Body: SecretText;
        PublicBody: Text;
        Boundary: Text;
        FieldName: Text;
        ProviderName: Text;
        NewLine: Text[2];
        CR: Char;
        LF: Char;
    begin
        if not SecretStore.TryGet(AppId(), Setup."Vendor Secret Code", VendorKey) then
            Error(SetupErr);
        if not SecretStore.TryGet(AppId(), CopyStr(Request.GetText('userReference'), 1, 50), UserKey) then
            Error(SecretErr);
        CR := 13;
        LF := 10;
        NewLine := Format(CR) + Format(LF);
        Boundary := 'maventa-' + DelChr(Format(CreateGuid(), 0, 4), '=', '-');
        foreach FieldName in FieldNames(2) do begin
            ProviderName := CompanyProviderField(FieldName);
            if ProviderName <> '' then
                PublicBody += MultipartPart(Boundary, ProviderName, RequireText(Request, FieldName, 254, false), NewLine);
        end;
        Body := SecretStrSubstNo('%1%2%3%4%5%6%7', PublicBody,
            MultipartHeader(Boundary, 'vendor_api_key', NewLine), VendorKey, NewLine,
            MultipartHeader(Boundary, 'user_api_key', NewLine), UserKey, NewLine + '--' + Boundary + '--' + NewLine);
        Clear(VendorKey);
        Clear(UserKey);
        Http.SendCreate(Setup.Environment, '/v1/companies', Body, 'multipart/form-data; boundary=' + Boundary, '', Status, ResponseText);
        Clear(Body);
    end;

    local procedure MultipartPart(Boundary: Text; Name: Text; Value: Text; NewLine: Text): Text
    begin
        exit(MultipartHeader(Boundary, Name, NewLine) + Value + NewLine);
    end;

    local procedure MultipartHeader(Boundary: Text; Name: Text; NewLine: Text): Text
    begin
        exit('--' + Boundary + NewLine + 'Content-Disposition: form-data; name="' + Name + '"' + NewLine + NewLine);
    end;

    local procedure CompanyProviderField(FieldName: Text): Text
    begin
        case FieldName of
            'businessId': exit('bid');
            'postCode': exit('post_code');
            'postOffice': exit('post_office');
            'contactEmail': exit('email');
            'name', 'address1', 'address2', 'city', 'state', 'country': exit(FieldName);
        end;
    end;

    [TryFunction]
    local procedure TryCompanyId(ResponseText: Text; var ProviderId: Guid)
    var
        Answer: JsonObject;
    begin
        if not Answer.ReadFrom(ResponseText) then
            Error(AnswerErr);
        ProviderId := ProviderGuid(Answer);
    end;

    local procedure TryInsertLink(Setup: Record "Maventa Partner Setup ori"; Request: JsonObject; ProviderId: Guid; ApprovalId: Guid) Inserted: Boolean
    var
        InsertRunner: Codeunit "Maventa Partner Mgt ori";
    begin
        InsertRunner.StageCompanyLink(Setup, Request, ProviderId, ApprovalId);
        Inserted := InsertRunner.Run();
        Clear(InsertRunner);
    end;

    /// <summary>Stages a validated link for an atomic local insert transaction after provider acceptance.</summary>
    internal procedure StageCompanyLink(Setup: Record "Maventa Partner Setup ori"; Request: JsonObject; ProviderId: Guid; ApprovalId: Guid)
    begin
        TokenMgt.CheckCapability(true);
        StagedSetup := Setup;
        StagedRequest := Request;
        StagedProviderId := ProviderId;
        StagedApprovalId := ApprovalId;
        StagedLink := true;
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Company Link ori", 'RI')]
    local procedure InsertCompanyLink(Setup: Record "Maventa Partner Setup ori"; Request: JsonObject; ProviderId: Guid; ApprovalId: Guid)
    var
        Link: Record "Maventa Company Link ori";
        Customer: Record Customer;
        OnboardingId: Guid;
    begin
        TokenMgt.CheckCapability(true);
        OnboardingId := RequireGuid(Request, 'onboardingId', true);
        if not Customer.Get(Request.GetText('customerNo')) then
            Error(InputErr);
        Link.ReadIsolation := IsolationLevel::UpdLock;
        Link.SetRange("Partner Code", Setup.Code);
        Link.SetRange("Onboarding Id", OnboardingId);
        if Link.FindFirst() then begin
            if (Link."Provider Company Id" <> ProviderId) or (Link."Created By Run" <> ApprovalId) then
                Error(ExistingErr);
            exit;
        end;
        LockPartner(Setup.Code);
        Link.Reset();
        Link.SetRange("Partner Code", Setup.Code);
        Link.SetRange(Environment, Setup.Environment);
        Link.SetRange("Provider Company Id", ProviderId);
        if not Link.IsEmpty() then
            Error(ExistingErr);
        Link.Init();
        Link."Link Id" := CreateGuid();
        Link."Partner Code" := Setup.Code;
        Link.Environment := Setup.Environment;
        Link."Provider Company Id" := ProviderId;
        Link."BC Company Id" := CompanyProperty.Id();
        Link."Customer No." := Customer."No.";
        Link.Country := CopyStr(Request.GetText('country'), 1, 2);
        Link."Business Id" := CopyStr(RequireText(Request, 'businessId', 30, true), 1, 30);
        Link."Contact Email" := CopyStr(Request.GetText('contactEmail'), 1, 254);
        Link."User Secret Code" := CopyStr(Request.GetText('userReference'), 1, 50);
        Link."Onboarding Id" := OnboardingId;
        Link."Created By Run" := ApprovalId;
        Link.Adopted := false;
        Link."Owner Verified" := true;
        Link.Insert(true);
    end;

    local procedure ReconcileCompany(Setup: Record "Maventa Partner Setup ori"; Request: JsonObject; var Approval: Record "Maventa Approval ori")
    var
        Companies: JsonArray;
        Match: JsonObject;
        Item: JsonToken;
        ProviderId: Guid;
        Seen: List of [Guid];
        BusinessIds: JsonArray;
        Availability: JsonObject;
    begin
        if not TryReachable(Setup, Request, Companies) then
            exit;
        foreach Item in Companies do begin
            if not Item.IsObject() then
                exit;
            Match := Item.AsObject();
            if Parts.TextProperty(Match, 'bid') <> Request.GetText('businessId') then
                exit;
            if not TryProviderGuid(Match, ProviderId) then
                exit;
            if not Seen.Contains(ProviderId) then
                Seen.Add(ProviderId);
        end;
        if Seen.Count() = 1 then begin
            if TryInsertLink(Setup, Request, Seen.Get(1), Approval."Approval Id") then begin
                Commit();
                ApprovalMgt.RecordOperationOutcome(true, TypeName(2), Approval."Approval Id", Approval.State::Completed, Approval."Outcome HTTP Status", Approval);
            end;
            exit;
        end;
        if Seen.Count() <> 0 then
            exit;
        BusinessIds.Add(Request.GetText('businessId'));
        if TryLookup(Setup.Code, Request.GetText('country'), BusinessIds, Availability) then
            if Availability.GetArray('companies').GetObject(0).GetText('availability') = 'FREE' then
                ApprovalMgt.RecordOperationOutcome(true, TypeName(2), Approval."Approval Id", Approval.State::Failed, Approval."Outcome HTTP Status", Approval);
    end;

    local procedure TryReachable(Setup: Record "Maventa Partner Setup ori"; Request: JsonObject; var Companies: JsonArray): Boolean
    begin
        exit(TryReadArray(Setup, '/v1/companies?bid=' + Encode(Request.GetText('businessId')) + '&country=' + Encode(Request.GetText('country')), 'company:read', Companies));
    end;

    [TryFunction]
    local procedure TryProviderGuid(Answer: JsonObject; var ProviderId: Guid)
    begin
        ProviderId := ProviderGuid(Answer);
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Partner Setup ori", 'R')]
    local procedure TryLookup(PartnerCode: Code[20]; Country: Text; BusinessIds: JsonArray; var Availability: JsonObject): Boolean
    var
        Setup: Record "Maventa Partner Setup ori";
        Answer: JsonArray;
        Company: JsonObject;
        Companies: JsonArray;
        Item: JsonToken;
        BusinessId: Text;
        State: Text;
    begin
        Setup.Get(PartnerCode);
        BusinessIds.Get(0, Item);
        BusinessId := Item.AsValue().AsText();
        if not TryReadArray(Setup, '/v1/partner/lookups/companies?bids[]=' + Encode(BusinessId) + '&country=' + Encode(Country), 'partner:lookups', Answer) then
            exit(false);
        if Answer.Count() <> 1 then
            exit(false);
        Answer.Get(0, Item);
        if not Item.IsObject() then
            exit(false);
        Company := Item.AsObject();
        if Parts.TextProperty(Company, 'company_bid') <> BusinessId then
            exit(false);
        State := Parts.TextProperty(Company, 'company_status');
        if not (State in ['FREE', 'RESERVED']) then
            exit(false);
        Clear(Company);
        Company.Add('businessId', BusinessId);
        Company.Add('availability', State);
        Companies.Add(Company);
        Availability.Add('companies', Companies);
        exit(true);
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Company Link ori", 'RM')]
    local procedure CompanyResult(Setup: Record "Maventa Partner Setup ori"; Approval: Record "Maventa Approval ori") Result: JsonObject
    var
        Link: Record "Maventa Company Link ori";
        State: Text[30];
    begin
        Link.SetRange("Partner Code", Setup.Code);
        Link.SetRange(Environment, Setup.Environment);
        Link.SetRange("Onboarding Id", Approval."Request Id");
        Link.SetRange("Created By Run", Approval."Approval Id");
        if not Link.FindFirst() then begin
            Result.Add('status', 'Unknown');
            Result.Add('nextStep', UnknownLbl);
            exit;
        end;
        Result.Add('linkId', LowerCase(Format(Link."Link Id", 0, 4)));
        Result.Add('created', true);
        if TryReadState(Setup, Link, State) then begin
            Link."Provider State" := State;
            Link.Modify();
            Result.Add('state', State);
        end
        else begin
            Result.Add('status', 'Unknown');
            Result.Add('nextStep', StatusLbl);
        end;
    end;

    local procedure TryReadState(Setup: Record "Maventa Partner Setup ori"; Link: Record "Maventa Company Link ori"; var ProviderState: Text[30]): Boolean
    var
        Answer: JsonObject;
        AccessToken: SecretText;
        Body: Text;
        Status: Integer;
        State: Text;
    begin
        if Link."Own User Identity" or
           ((Link."User Secret Code" <> '') and (Link."User Secret Code" <> Setup."User Secret Code"))
        then
            AccessToken := TokenMgt.GetLinkReadToken(Setup.Code, Link."Provider Company Id", Link."User Secret Code")
        else
            AccessToken := TokenMgt.GetPartnerReadToken(Setup.Code, 'company:read');
        Commit();
        if not TryRead(Setup.Environment, '/v1/companies/' + LowerCase(Format(Link."Provider Company Id", 0, 4)) + '/status', AccessToken, Status, Body) then
            exit(false);
        if Status <> 200 then
            exit(false);
        if not Answer.ReadFrom(Body) then
            exit(false);
        State := UpperCase(Parts.TextProperty(Answer, 'company_state'));
        if not (State in ['UNVERIFIED', 'VERIFIED', 'UNKNOWN']) then
            exit(false);
        ProviderState := CopyStr(State, 1, 30);
        exit(true);
    end;

    local procedure TryReadArray(Setup: Record "Maventa Partner Setup ori"; Path: Text; Scopes: Text; var Answer: JsonArray): Boolean
    var
        AccessToken: SecretText;
        Body: Text;
        Status: Integer;
    begin
        AccessToken := TokenMgt.GetPartnerReadToken(Setup.Code, Scopes);
        Commit();
        if not TryRead(Setup.Environment, Path, AccessToken, Status, Body) then
            exit(false);
        if Status <> 200 then
            exit(false);
        exit(Answer.ReadFrom(Body));
    end;

    local procedure FailureState(Status: Integer): Enum "Maventa Approval State ori"
    begin
        if Status in [400, 401, 403, 404, 409, 422] then
            exit(Enum::"Maventa Approval State ori"::Failed);
        exit(Enum::"Maventa Approval State ori"::Unknown);
    end;

    local procedure CanonicalRequest(Request: JsonObject; Operation: Integer) Canonical: Text
    var
        Payload: JsonObject;
        Value: JsonToken;
        FieldName: Text;
    begin
        foreach FieldName in FieldNames(Operation) do
            if FieldName <> 'approvalId' then
                if Request.Get(FieldName, Value) then
                    Payload.Add(FieldName, Value);
        Payload.WriteTo(Canonical);
    end;

    /// <summary>Returns the stable published type name.</summary>
    procedure TypeName(Operation: Integer): Text[100]
    begin
        case Operation of
            0: exit('Maventa.PartnerCompanies.Lookup');
            1: exit('Maventa.PartnerCompanies.List');
            2: exit('Maventa.PartnerCompany.Create');
            3: exit('Maventa.PartnerUser.Create');
        end;
        Error(InputErr);
    end;

    local procedure AppId(): Guid
    var
        Info: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(Info);
        exit(Info.Id());
    end;

    /// <summary>Internal failure seam contains no key or payload; public dispatch tests prove durable partial failure.</summary>
    [InternalEvent(false)]
    local procedure OnAfterAdoptStateRead(PartnerCode: Code[20]; ProviderId: Guid)
    begin
    end;

    [InternalEvent(false)]
    local procedure OnBeforeStoreUserKey(var Refuse: Boolean)
    begin
    end;

    /// <summary>Checks the actual capability before provider data or secrets are read.</summary>
    procedure IsEnabled(WriteOperation: Boolean): Boolean
    var
        Link: Record "Maventa Company Link ori";
    begin
        if WriteOperation then
            exit(TokenMgt.HasPartnerCapability());
        exit(Link.ReadPermission());
    end;

    /// <summary>Validates the complete external schema before any provider call or business effect.</summary>
    procedure Validate(Request: JsonObject; Operation: Integer; var PartnerCode: Code[20]; var OnboardingId: Guid; var ApprovalId: Guid)
    var
        Value: JsonToken;
        Item: JsonToken;
        BusinessIds: JsonArray;
        PropertyName: Text;
        Allowed: List of [Text];
        Country: Text;
    begin
        Allowed := FieldNames(Operation);
        foreach PropertyName in Request.Keys() do
            if not Allowed.Contains(PropertyName) then
                Error(InputErr);
        PartnerCode := CopyStr(RequireText(Request, 'partnerCode', 20, true), 1, 20);
        if PartnerCode <> RequireText(Request, 'partnerCode', 20, true) then
            Error(InputErr);
        TokenMgt.CheckConnectionCode(PartnerCode);
        if Operation <> 3 then begin
            Country := RequireText(Request, 'country', 2, Operation <> 1);
            if Country <> '' then
                if (StrLen(Country) <> 2) or (Country <> UpperCase(Country)) or (DelChr(Country, '=', 'ABCDEFGHIJKLMNOPQRSTUVWXYZ') <> '') then
                    Error(InputErr);
        end;
        if Operation = 0 then begin
            if not Request.Get('businessIds', Value) then
                Error(InputErr);
            if not Value.IsArray() then
                Error(InputErr);
            BusinessIds := Value.AsArray();
            if (BusinessIds.Count() < 1) or (BusinessIds.Count() > 10) then
                Error(InputErr);
            foreach Item in BusinessIds do
                CheckText(Item, 250, true);
        end;
        if Operation = 1 then
            RequireText(Request, 'businessId', 250, false);
        Clear(OnboardingId);
        Clear(ApprovalId);
        if Operation < 2 then
            exit;
        OnboardingId := RequireGuid(Request, 'onboardingId', true);
        ApprovalId := RequireGuid(Request, 'approvalId', false);
        if Operation = 3 then begin
            CheckEmail(RequireText(Request, 'email', 254, true));
            RequireText(Request, 'firstName', 50, false);
            RequireText(Request, 'lastName', 50, false);
            exit;
        end;
        RequireText(Request, 'customerNo', 20, true);
        RequireText(Request, 'userReference', 50, true);
        RequireText(Request, 'businessId', 30, true);
        if not (Country in ['FI', 'SE', 'NO', 'DK', 'NL', 'EE', 'BE', 'IT', 'DE', 'LV', 'PL', 'FR', 'IS', 'SK']) then
            Error(InputErr);
        if StrLen(RequireText(Request, 'name', 100, true)) < 3 then
            Error(InputErr);
        RequireText(Request, 'address1', 100, true);
        RequireText(Request, 'address2', 100, false);
        RequireText(Request, 'postCode', 20, true);
        RequireText(Request, 'postOffice', 50, true);
        RequireText(Request, 'city', 50, true);
        RequireText(Request, 'state', 50, false);
        CheckEmail(RequireText(Request, 'contactEmail', 254, true));
    end;

    /// <summary>Returns only typed availability for the requested identifiers. RESERVED never proves ownership.</summary>
    procedure Lookup(PartnerCode: Code[20]; Country: Text; BusinessIds: JsonArray) Result: JsonObject
    var
        Setup: Record "Maventa Partner Setup ori";
        Answer: JsonArray;
        Companies: JsonArray;
        Item: JsonToken;
        Requested: JsonToken;
        Company: JsonObject;
        SafeCompany: JsonObject;
        Found: Dictionary of [Text, Text];
        Query: Text;
        BusinessId: Text;
        Availability: Text;
    begin
        RequireConnection(PartnerCode, false, Setup);
        foreach Requested in BusinessIds do begin
            if Query <> '' then
                Query += '&';
            Query += 'bids[]=' + Encode(Requested.AsValue().AsText());
        end;
        Answer := ReadArray(Setup, '/v1/partner/lookups/companies?' + Query + '&country=' + Encode(Country), 'partner:lookups');
        foreach Item in Answer do begin
            if not Item.IsObject() then
                Error(AnswerErr);
            Company := Item.AsObject();
            BusinessId := Parts.TextProperty(Company, 'company_bid');
            Availability := Parts.TextProperty(Company, 'company_status');
            if not (Availability in ['FREE', 'RESERVED']) or Found.ContainsKey(BusinessId) then
                Error(AnswerErr);
            Found.Add(BusinessId, Availability);
        end;
        foreach Requested in BusinessIds do begin
            BusinessId := Requested.AsValue().AsText();
            if not Found.Get(BusinessId, Availability) then
                Error(AnswerErr);
            Clear(SafeCompany);
            SafeCompany.Add('businessId', BusinessId);
            SafeCompany.Add('availability', Availability);
            Companies.Add(SafeCompany);
        end;
        Result.Add('companies', Companies);
    end;

    /// <summary>Lists only provider companies backed by a locally permitted link in the current company.</summary>
    procedure ListCompanies(PartnerCode: Code[20]; BusinessId: Text; Country: Text) Result: JsonObject
    var
        Setup: Record "Maventa Partner Setup ori";
        Link: Record "Maventa Company Link ori";
        Answer: JsonArray;
        Companies: JsonArray;
        Item: JsonToken;
        Company: JsonObject;
        SafeCompany: JsonObject;
        Seen: List of [Guid];
        ProviderId: Guid;
        CompanyName: Text;
    begin
        RequireConnection(PartnerCode, false, Setup);
        Answer := Reachable(Setup, BusinessId, Country);
        foreach Item in Answer do begin
            if not Item.IsObject() then
                Error(AnswerErr);
            Company := Item.AsObject();
            ProviderId := ProviderGuid(Company);
            if not Seen.Contains(ProviderId) then begin
                Seen.Add(ProviderId);
                Link.SetRange("Partner Code", PartnerCode);
                Link.SetRange(Environment, Setup.Environment);
                Link.SetRange("Provider Company Id", ProviderId);
                Link.SetRange("BC Company Id", CompanyProperty.Id());
                Link.SetRange("Owner Verified", true);
                if Country <> '' then
                    Link.SetRange(Country, Country);
                if BusinessId <> '' then
                    Link.SetRange("Business Id", BusinessId);
                if Link.FindFirst() then begin
                    CompanyName := Parts.TextProperty(Company, 'name');
                    if (CompanyName = '') or (StrLen(CompanyName) > 250) then
                        Error(AnswerErr);
                    Clear(SafeCompany);
                    SafeCompany.Add('linkId', LowerCase(Format(Link."Link Id", 0, 4)));
                    SafeCompany.Add('name', CompanyName);
                    SafeCompany.Add('country', Link.Country);
                    SafeCompany.Add('cachedState', Link."Provider State");
                    Companies.Add(SafeCompany);
                end;
            end;
        end;
        Result.Add('companies', Companies);
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Maventa Partner Setup ori", 'R')]
    local procedure RequireConnection(PartnerCode: Code[20]; WriteOperation: Boolean; var Setup: Record "Maventa Partner Setup ori")
    begin
        if not IsEnabled(WriteOperation) then
            Error(CapabilityErr);
        if not Setup.Get(PartnerCode) then
            Error(SetupErr);
        if not Setup.Enabled or (Setup.Environment <> Setup.Environment::Test) then
            Error(SetupErr);
    end;

    local procedure Reachable(Setup: Record "Maventa Partner Setup ori"; BusinessId: Text; Country: Text): JsonArray
    begin
        exit(ReadArray(Setup, '/v1/companies?bid=' + Encode(BusinessId) + '&country=' + Encode(Country), 'company:read'));
    end;

    local procedure ReadArray(Setup: Record "Maventa Partner Setup ori"; Path: Text; Scopes: Text) Answer: JsonArray
    var
        Body: Text;
        Status: Integer;
    begin
        Read(Setup, Path, Scopes, Status, Body);
        if not Answer.ReadFrom(Body) then
            Error(AnswerErr);
    end;

    local procedure Read(Setup: Record "Maventa Partner Setup ori"; Path: Text; Scopes: Text; var Status: Integer; var Body: Text)
    var
        AccessToken: SecretText;
    begin
        AccessToken := TokenMgt.GetPartnerReadToken(Setup.Code, Scopes);
        Commit(); // Never hold token-cache writes across provider reads.
        if not TryRead(Setup.Environment, Path, AccessToken, Status, Body) then
            Error(ProviderErr, Status, 'none');
        if Status <> 200 then
            Error(ProviderErr, Status, TokenMgt.SanitizedCode(Body));
    end;

    [TryFunction]
    local procedure TryRead(Environment: Enum "Maventa Environment ori"; Path: Text; AccessToken: SecretText; var Status: Integer; var Body: Text)
    var
        EmptyBody: SecretText;
    begin
        Http.Send(Environment, 'GET', Path, EmptyBody, false, AccessToken, true, Http.DefaultTimeout(), true, '', Status, Body);
    end;

    local procedure RequireText(Request: JsonObject; Name: Text; MaxLength: Integer; Required: Boolean): Text
    var
        Value: JsonToken;
    begin
        if not Request.Get(Name, Value) then begin
            if Required then
                Error(InputErr);
            exit('');
        end;
        CheckText(Value, MaxLength, Required);
        exit(Value.AsValue().AsText());
    end;

    local procedure CheckText(Value: JsonToken; MaxLength: Integer; Required: Boolean)
    var
        Serialized: Text;
        TextValue: Text;
    begin
        if not Value.IsValue() then
            Error(InputErr);
        Value.WriteTo(Serialized);
        if not Serialized.StartsWith('"') then
            Error(InputErr);
        TextValue := Value.AsValue().AsText();
        if (StrLen(TextValue) > MaxLength) or (Required and (TextValue = '')) or (TextValue <> TextValue.Trim()) then
            Error(InputErr);
    end;

    local procedure RequireGuid(Request: JsonObject; Name: Text; Required: Boolean) Value: Guid
    var
        GuidText: Text;
    begin
        GuidText := RequireText(Request, Name, 36, Required);
        if GuidText = '' then
            exit;
        if not Evaluate(Value, GuidText) then
            Error(InputErr);
        if IsNullGuid(Value) or (LowerCase(GuidText) <> LowerCase(Format(Value, 0, 4))) then
            Error(InputErr);
    end;

    local procedure ProviderGuid(Answer: JsonObject) Value: Guid
    var
        IdText: Text;
    begin
        IdText := Parts.TextProperty(Answer, 'id');
        if not Evaluate(Value, IdText) then
            Error(AnswerErr);
        if IsNullGuid(Value) or (LowerCase(IdText) <> LowerCase(Format(Value, 0, 4))) then
            Error(AnswerErr);
    end;

    local procedure CheckEmail(Value: Text)
    begin
        if (StrPos(Value, '@') < 2) or Value.EndsWith('@') or (StrPos(Value, ' ') > 0) then
            Error(InputErr);
    end;

    local procedure Encode(Value: Text): Text
    var
        Uri: Codeunit Uri;
    begin
        exit(Uri.EscapeDataString(Value));
    end;

    local procedure FieldNames(Operation: Integer) Names: List of [Text]
    var
        Name: Text;
        Fields: Text;
    begin
        Fields := 'partnerCode';
        case Operation of
            0:
                Fields += ',country,businessIds';
            1:
                Fields += ',country,businessId';
            2:
                Fields += ',onboardingId,approvalId,customerNo,userReference,country,businessId,name,address1,address2,postCode,postOffice,city,state,contactEmail';
            3:
                Fields += ',onboardingId,approvalId,email,firstName,lastName';
        end;
        foreach Name in Fields.Split(',') do
            Names.Add(Name);
    end;
}
