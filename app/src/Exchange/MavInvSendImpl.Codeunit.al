namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>Send an exported posted invoice or credit memo after person approval; reconcile uncertain sends by the saved UUID.</summary>
codeunit 10076417 "Mav Inv Send Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;
    TableNo = "Message Argument ori";

    trigger OnRun()
    begin
        Perform(Rec);
    end;

    var
        EnvelopeLbl: Label '{"subject":{"use":"notUsed","forms":[],"description":"Use data.sourceRecordId for the posted document."},"dataRequired":true,"version":"1.0","contentType":"text/json"}', Comment = 'is-IS={"subject":{"use":"notUsed","forms":[],"description":"Notaðu data.sourceRecordId fyrir bókaða skjalið."},"dataRequired":true,"version":"1.0","contentType":"text/json"}';
        ResponseLbl: Label '{"contentType":"text/json","fields":[{"name":"status","type":"string","description":"Success or Error."},{"name":"result","type":"object","children":[{"name":"exchangeEntryId","type":"string","description":"Durable intent UUID."},{"name":"invoiceId","type":"string","description":"Our persisted provider invoice UUID."},{"name":"state","type":"string","description":"Prepared, Sending, Unknown, Sent or Failed; Sent means accepted, not necessarily delivered."},{"name":"duplicate","type":"boolean","description":"An existing immutable intent was used."},{"name":"approvalId","type":"string","description":"Person approval UUID."},{"name":"approvalRequired","type":"boolean","description":"Preparation response; review on Maventa Approvals."}]}]}', Comment = 'is-IS={"contentType":"text/json","fields":[{"name":"status","type":"string","description":"Success eða Error."},{"name":"result","type":"object","children":[{"name":"exchangeEntryId","type":"string","description":"UUID varanlegrar sendingarbeiðni."},{"name":"invoiceId","type":"string","description":"Vistað UUID reiknings hjá þjónustuveitanda."},{"name":"state","type":"string","description":"Prepared, Sending, Unknown, Sent eða Failed; Sent merkir móttekið, en ekki endilega afhent."},{"name":"duplicate","type":"boolean","description":"Fyrirliggjandi óbreytanleg sendingarbeiðni var notuð."},{"name":"approvalId","type":"string","description":"UUID samþykktar einstaklings."},{"name":"approvalRequired","type":"boolean","description":"Svar við undirbúningi; yfirfarðu á síðunni Maventa-samþykktir."}]}]}';
        ErrorsLbl: Label '[{"code":"BusinessCentralError","when":"Invalid input, changed intent, inaccessible source, foreign staging or invalid approval. Zero provider calls.","fix":"Correct the request and obtain a matching person approval."},{"code":"PermissionDenied","when":"Missing MAV Send ori.","fix":"Assign the send capability."}]', Comment = 'is-IS=[{"code":"BusinessCentralError","when":"Ógilt inntak, breytt sendingarbeiðni, óaðgengilegur uppruni, millivistun annars aðila eða ógild samþykkt. Engin köll á þjónustuveitanda.","fix":"Leiðréttu beiðnina og fáðu samsvarandi samþykki einstaklings."},{"code":"PermissionDenied","when":"Heimildina MAV Send ori vantar.","fix":"Úthlutaðu sendingarheimildinni."}]';
        EffectLbl: Label '{"effect":"write","changes":"Persists immutable source, binary bytes, SHA256, route, approval and UUID before one provider POST. No accounting posting. Rejects Omit Commit before effects.","idempotent":true,"permissionSet":"MAV Send ori","preconditions":["Person approval bound to the exact payload and credential revision.","Scope invoice:send. Provider charges may apply."]}', Comment = 'is-IS={"effect":"write","changes":"Vistar óbreytanlegan uppruna, tvíundargögn, SHA256, leið, samþykkt og UUID áður en eitt POST-kall er sent á þjónustuveitanda. Engin bókhaldsfærsla er bókuð. Sleppa vistun er hafnað áður en nokkuð breytist.","idempotent":true,"permissionSet":"MAV Send ori","preconditions":["Samþykki einstaklings bundið nákvæmum gögnum og útgáfu auðkenna.","Heimildasvið invoice:send. Gjöld þjónustuveitanda geta fallið til."]}';
        MeteringLbl: Label '{"text":"Ordinary chargeable Foundation business type. Provider charges may apply."}', Comment = 'is-IS={"text":"Venjuleg gjaldskyld viðskiptaaðgerð í Foundation. Gjöld þjónustuveitanda geta fallið til."}';
        RelatedLbl: Label '[{"name":"Maventa.Document.Validate","useInsteadWhen":"Validate exported XML first; then stage the identical bytes again for Send."}]', Comment = 'is-IS=[{"name":"Maventa.Document.Validate","useInsteadWhen":"Staðfestu útflutt XML fyrst; settu síðan sömu bæti aftur í millivistun fyrir sendingu."}]';
        WorkflowLbl: Label '{"text":"Stage exported PEPPOL BIS 3.0 XML and prepare without approvalId. Review recipient, document, hash and route on Maventa Approvals, approve, and repeat with approvalId. Use a fresh dispatch id. The frozen bytes and UUID survive timeout. Unknown must first read invoice and actions; only two confirmed 404 answers permit a same-byte retry. Sent replay never posts again. Never retry a live acceptance POST beyond its test cap."}', Comment = 'is-IS={"text":"Settu útflutt PEPPOL BIS 3.0 XML í millivistun og undirbúðu án approvalId. Farðu yfir viðtakanda, skjal, hakkgildi og leið á Maventa-samþykktum, samþykktu og endurtaktu með approvalId. Notaðu nýtt auðkenni afgreiðslu. Óbreytanlegu bætin og UUID haldast við tímamörk. Við Unknown þarf fyrst að lesa reikning og aðgerðir; aðeins tvö staðfest 404-svör leyfa endurtekningu með sömu bætum. Endurtekning á Sent sendir aldrei aftur. Endurtaktu aldrei POST í samþykktarprófi umfram mörk prófsins."}';
        ExamplesLbl: Label '[{"title":"Prepare one exported invoice","request":{"type":"Maventa.Invoice.Send","data":{"connectionCode":"XTEST","sourceRecordId":"112: X-INVOICE","stagingId":"00000000-0000-0000-0000-000000000001","fileName":"invoice.xml","format":"PEPPOLBIS30","recipientAddress":"TEST-RECIPIENT","recipientOperator":"TEST-OPERATOR","disabledRoutes":["email","print"]}}}]', Comment = 'is-IS=[{"title":"Undirbúa einn útfluttan reikning","request":{"type":"Maventa.Invoice.Send","data":{"connectionCode":"XTEST","sourceRecordId":"112: X-INVOICE","stagingId":"00000000-0000-0000-0000-000000000001","fileName":"invoice.xml","format":"PEPPOLBIS30","recipientAddress":"TEST-RECIPIENT","recipientOperator":"TEST-OPERATOR","disabledRoutes":["email","print"]}}}]';
        Parameter1Lbl: Label 'Customer connection, 1-20 characters.', Comment = 'is-IS=Tenging viðskiptavinar, 1–20 stafir.';
        Parameter2Lbl: Label 'Current-company posted sales invoice or credit memo RecordId, invariant format 9.', Comment = 'is-IS=RecordId bókaðs sölureiknings eða kreditreiknings í núverandi fyrirtæki, óháð tungumáli á sniði 9.';
        Parameter3Lbl: Label 'Owned staging UUID; file is consumed into the immutable intent. Replays use the original id.', Comment = 'is-IS=UUID eigin millivistunar; skráin flyst í óbreytanlegu sendingarbeiðnina. Endurtekningar nota upphaflega auðkennið.';
        Parameter4Lbl: Label 'Matching XML file name, max 250; no paths, quotes or controls.', Comment = 'is-IS=Samsvarandi XML-skráarheiti, mest 250 stafir; engar slóðir, gæsalappir eða stýristafir.';
        Parameter5Lbl: Label 'PEPPOLBIS30.', Comment = 'is-IS=Sniðið PEPPOLBIS30.';
        Parameter6Lbl: Label 'Business e-invoice destination, 1-250 characters.', Comment = 'is-IS=Viðtakandi rafræns viðskiptareiknings, 1–250 stafir.';
        Parameter7Lbl: Label 'Business e-invoice operator, 1-250 characters.', Comment = 'is-IS=Þjónustuveitandi rafrænna viðskiptareikninga, 1–250 stafir.';
        Parameter8Lbl: Label 'Zero to three unique values: email, print, einvoice. The exact selection is approved and persisted.', Comment = 'is-IS=Núll til þrjú ólík gildi: email, print, einvoice. Nákvæmt val er samþykkt og vistað.';
        Parameter9Lbl: Label 'Approval UUID returned by preparation; a person approves on Maventa Approvals.', Comment = 'is-IS=UUID samþykktar úr undirbúningi; einstaklingur samþykkir á síðunni Maventa-samþykktir.';
        OverviewLbl: Label 'Send an already exported PEPPOL BIS 3.0 posted sales invoice or credit memo with a payload-bound person approval. No serializer or accounting posting.', Comment = 'is-IS=Senda þegar útfluttan bókaðan PEPPOL BIS 3.0 sölureikning eða kreditreikning með samþykki einstaklings bundnu gögnunum. Engin umbreyting í skrá eða bókhaldsbókun.';
        NotesLbl: Label 'Preparation makes no HTTP call. Staging is owned by the caller and current company, XML kind and document number must match the posted record. Preserve the original request including stagingId for replay. 400/401/403/404/422 write refusals are terminal; 429/500/503/timeouts stay Unknown until reconciliation. Reads retry only 429/500/503/timeouts, bounded to three. No raw provider body or credentials are returned. Licence-path checks are not part of per-PR verification.', Comment = 'is-IS=Undirbúningur gerir ekkert HTTP-kall. Millivistun tilheyrir kallanda og núverandi fyrirtæki; XML-tegund og skjalnúmer verða að passa við bókaða færslu. Geymdu upphaflegu beiðnina ásamt stagingId fyrir endurtekningu. Höfnun á skrifum með 400/401/403/404/422 er endanleg; 429/500/503 og tímamörk halda stöðunni Unknown fram að samræmingu. Lestrar eru aðeins endurteknir við 429/500/503 og tímamörk, mest þrisvar. Hvorki hrátt svar þjónustuveitanda né auðkenni eru skilað. Athuganir á leyfisleiðum eru ekki hluti af sannprófun hverrar breytingabeiðni.';
        OmitCommitErr: Label 'Invoice sending requires a durable intent. Turn off Omit Commit before preparing or sending the document.', Comment = 'is-IS=Sending reiknings krefst varanlegrar sendingarbeiðni. Slökktu á Sleppa vistun áður en skjalið er undirbúið eða sent.';
        DescriptionLbl: Label 'Send an exported posted invoice or credit memo after person approval; reconcile uncertain sends by the saved UUID.', Comment = 'is-IS=Senda útfluttan bókaðan reikning eða kreditreikning eftir samþykki einstaklings; samræma óvissar sendingar með vistuðu auðkenni.';
        CapabilityNextStepLbl: Label 'Assign the customer capability of this type.', Comment = 'is-IS=Úthlutaðu viðskiptavinaheimild fyrir þessa tegund.';
        KeywordsLbl: Label 'Maventa invoice, credit memo, send, approval, reconciliation', Comment = 'is-IS=Maventa-reikningur, kreditreikningur, senda, samþykkt, samræming';

    /// <summary>Checks the actual customer capability before secrets or HTTP.</summary>
    procedure IsEnabled(): Boolean
    var
        TokenMgt: Codeunit "Maventa Token ori";
    begin
        exit(TokenMgt.HasSendCapability());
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
        if Argument."Omit Commit" then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, OmitCommitErr, '', '', '', OmitCommitErr);
            exit;
        end;
        Commit();
        if not Codeunit.Run(Codeunit::"Mav Inv Send Impl ori", Argument) then
            Argument.RespondWithLastError();
    end;

    local procedure Perform(var Argument: Record "Message Argument ori")
    var
        SendMgt: Codeunit "Maventa Send Mgt ori";
        Response: JsonObject;
    begin
        Response.Add('status', 'Success');
        Response.Add('result', SendMgt.Execute(Argument));
        Argument.SetResponseJson(Response);
    end;

    /// <summary>Returns the envelope chapter of the runtime contract.</summary>
    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    begin
        Envelope.ReadFrom(EnvelopeLbl);
        exit(true);
    end;

    /// <summary>Returns the target chapter of the runtime contract.</summary>
    procedure GetTarget(var Target: JsonArray): Boolean
    begin
        Target.ReadFrom('[]');
        exit(true);
    end;

    /// <summary>Returns the parameters chapter of the runtime contract.</summary>
    procedure GetParameters(var Parameters: JsonArray): Boolean
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Parameters.Add(Contract.Parameter('connectionCode', 'string', true, Parameter1Lbl));
        Parameters.Add(Contract.Parameter('sourceRecordId', 'string', true, Parameter2Lbl));
        Parameters.Add(Contract.Parameter('stagingId', 'string', true, Parameter3Lbl));
        Parameters.Add(Contract.Parameter('fileName', 'string', true, Parameter4Lbl));
        Parameters.Add(Contract.Parameter('format', 'string', true, Parameter5Lbl));
        Parameters.Add(Contract.Parameter('recipientAddress', 'string', true, Parameter6Lbl));
        Parameters.Add(Contract.Parameter('recipientOperator', 'string', true, Parameter7Lbl));
        Parameters.Add(Contract.Parameter('disabledRoutes', 'array', true, Parameter8Lbl));
        Parameters.Add(Contract.Parameter('approvalId', 'string', false, Parameter9Lbl));
        exit(true);
    end;

    /// <summary>Returns the response chapter of the runtime contract.</summary>
    procedure GetResponse(var Response: JsonObject): Boolean
    begin
        Response.ReadFrom(ResponseLbl);
        exit(true);
    end;

    /// <summary>Returns the errors chapter of the runtime contract.</summary>
    procedure GetErrors(var Errors: JsonArray): Boolean
    begin
        Errors.ReadFrom(ErrorsLbl);
        exit(true);
    end;

    /// <summary>Returns the effect chapter of the runtime contract.</summary>
    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        Effect.ReadFrom(EffectLbl);
        exit(true);
    end;

    /// <summary>Returns the metering chapter of the runtime contract.</summary>
    procedure GetMetering(var Metering: JsonObject): Boolean
    begin
        Metering.ReadFrom(MeteringLbl);
        exit(true);
    end;

    /// <summary>Returns the related chapter of the runtime contract.</summary>
    procedure GetRelated(var Related: JsonArray): Boolean
    begin
        Related.ReadFrom(RelatedLbl);
        exit(true);
    end;

    /// <summary>Returns the workflow chapter of the runtime contract.</summary>
    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    begin
        Workflow.ReadFrom(WorkflowLbl);
        exit(true);
    end;

    /// <summary>Returns the examples chapter of the runtime contract.</summary>
    procedure GetExamples(var Examples: JsonArray): Boolean
    begin
        Examples.ReadFrom(ExamplesLbl);
        exit(true);
    end;

    /// <summary>Returns the overview chapter of the runtime contract.</summary>
    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := OverviewLbl;
        exit(true);
    end;

    /// <summary>Returns the notes chapter of the runtime contract.</summary>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := NotesLbl;
        exit(true);
    end;

}
