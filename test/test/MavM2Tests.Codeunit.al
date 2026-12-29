namespace Origo.Bifrost.Maventa.Test;

using Origo.Bifrost;
using Origo.Bifrost.Maventa;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;
using System.Utilities;
using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;

/// <summary>M2 public-dispatch tests (receiver, endpoint, operator lookups and Validator) in 1033 and 1039, with real capabilities, synthetic HTTP and no network.</summary>
codeunit 99606 "Mav M2 Tests ori"
{
    Subtype = Test;
    TestPermissions = Restrictive;
    TestHttpRequestPolicy = BlockOutboundRequests;
    EventSubscriberInstance = Manual;

    var
        Assert: Codeunit "Library Assert";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        PermissionsMock: Codeunit "Permissions Mock";
        TokenMgt: Codeunit "Maventa Token ori";
        HttpMgt: Codeunit "Maventa HTTP ori";
        Statuses: List of [Integer];
        Bodies: List of [Text];
        Methods: List of [Text];
        Urls: List of [Text];
        PublicBodies: List of [Text];
        TokenScopes: List of [Text];
        Calls: Integer;
        Bound: Boolean;
        Lcid: Integer;
        ConnectionCode: Code[20];
        TokenTok: Label '{"access_token":"bift-test-token","token_type":"bearer","expires_in":3600}', Locked = true;
        ReceiversTok: Label '[{"eia":"eia-1","identifier":{"scheme":"S","endpoint_id":"endpoint-secret-id"},"network":"PEPPOL","operator":"OP1","document_types":[{"document_type":"D"}],"participant":{"id":"bift-test-secret-leak","name":"Alpha","bid":"bid-secret","country":"IS"},"api_key":"bift-test-secret-leak"},{"eia":"eia-2","identifier":{"endpoint_id":"endpoint-secret-id-2"},"network":"INTERNAL","operator":"OP2","participant":{"name":"Alpha","country":"IS"}}]', Locked = true;
        XmlTok: Label '<?xml version="1.0" encoding="UTF-8"?><Invoice xmlns="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2"><ID>BIFT-1</ID></Invoice>', Locked = true;
        UnknownDocTok: Label '{"code":"UNKNOWN_DOCUMENT","message":"Unable to detect document format"}', Locked = true;

    /// <summary>AC1: receiver candidates of different networks are all returned with the electronic address; the name (never bid) is searched.</summary>
    [Test]
    procedure AC1_ReceiversHappyPath()
    var
        Result: JsonObject;
        Receivers: JsonArray;
        Token: JsonToken;
        Candidate: JsonObject;
        Text: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Enqueue(200, ReceiversTok);
            Result := Success(1, '{"connectionCode":"' + ConnectionCode + '","networks":["PEPPOL","INTERNAL"],"query":"Alpha","countries":["IS"],"page":3,"pageSize":2}');
            Receivers := Result.GetArray('receivers');
            Assert.AreEqual(2, Receivers.Count(), 'Both candidates are returned, none selected.');
            Receivers.Get(0, Token);
            Candidate := Token.AsObject();
            Assert.AreEqual('eia-1', Candidate.GetText('address'), 'Address is eia, not endpoint_id.');
            Assert.AreEqual('PEPPOL', Candidate.GetText('network'), 'Network 1.');
            Assert.AreEqual('Alpha', Candidate.GetText('name'), 'Name from participant.');
            Assert.AreEqual('IS', Candidate.GetText('country'), 'Country from participant.');
            Assert.AreEqual('OP1', Candidate.GetText('operator'), 'Operator passed through.');
            Receivers.Get(1, Token);
            Assert.AreEqual('INTERNAL', Token.AsObject().GetText('network'), 'Network 2 kept distinct.');
            Assert.AreEqual(4, Result.GetInteger('nextPage'), 'Full page: next page is page + 1.');
            Assert.AreEqual(1, Calls, 'One provider call.');
            Assert.AreEqual('GET', Methods.Get(1), 'GET.');
            Assert.AreEqual('https://ax-stage.maventa.com/v1/lookup/receivers?network[]=PEPPOL&network[]=INTERNAL&name=Alpha&country=IS&page=3&per_page=2', Urls.Get(1), 'Exact path and query.');
            Assert.IsFalse(Urls.Get(1).Contains('bid='), 'Never bid for a name search.');
            Assert.AreEqual('grant_type=client_credentials&scope=lookup', TokenScopes.Get(1), 'Scope lookup.');
            Result.WriteTo(Text);
            Assert.IsFalse(Text.Contains('endpoint-secret-id'), 'Identifier details are not exposed.');
            Assert.IsFalse(Text.Contains('bid-secret'), 'Business id not exposed.');
            Assert.IsFalse(Text.Contains('document_types'), 'Document types not exposed.');
            Assert.IsFalse(Result.Contains('status') and (Result.GetText('status') <> 'Success'), 'Success.');
        end;
    end;

    /// <summary>AC1: a short page, or no pageSize, has no nextPage; a page repeating rows is returned unchanged.</summary>
    [Test]
    procedure AC1_ReceiversPaging()
    var
        Result: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Enqueue(200, ReceiversTok);
            Result := Success(1, '{"connectionCode":"' + ConnectionCode + '","networks":["PEPPOL"],"query":"Alpha","pageSize":3}');
            Assert.IsFalse(Result.Contains('nextPage'), 'Short page: no nextPage.');
            Enqueue(200, ReceiversTok);
            Result := Success(1, '{"connectionCode":"' + ConnectionCode + '","networks":["PEPPOL"],"query":"Alpha"}');
            Assert.IsFalse(Result.Contains('nextPage'), 'No pageSize: no nextPage.');
            Assert.AreEqual(2, Result.GetArray('receivers').Count(), 'Rows returned unchanged.');
            Assert.AreEqual('https://ax-stage.maventa.com/v1/lookup/receivers?network[]=PEPPOL&name=Alpha', Urls.Get(2), 'No country when countries is left out.');
            Enqueue(200, ReceiversTok);
            Result := Success(1, '{"connectionCode":"' + ConnectionCode + '","networks":["PEPPOL"],"query":"Alpha","pageSize":2}');
            Assert.AreEqual(2, Result.GetInteger('nextPage'), 'Page defaults to 1.');
            Enqueue(200, '[]');
            Result := Success(1, '{"connectionCode":"' + ConnectionCode + '","networks":["PEPPOL"],"query":"Alpha","pageSize":2,"page":2}');
            Assert.AreEqual(0, Result.GetArray('receivers').Count(), 'An empty page is a successful empty list.');
        end;
    end;

    /// <summary>AC1: every invalid receiver request is refused before any HTTP, in both languages.</summary>
    [Test]
    procedure AC1_ReceiversInvalidInput()
    var
        Payloads: List of [Text];
        Payload: Text;
        Prefix: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Prefix := '{"connectionCode":"' + ConnectionCode + '",';
            Payloads.Add(Prefix + '"query":"Alpha"}');
            Payloads.Add(Prefix + '"networks":[],"query":"Alpha"}');
            Payloads.Add(Prefix + '"networks":["PEPPOL","PEPPOL"],"query":"Alpha"}');
            Payloads.Add(Prefix + '"networks":["FOO"],"query":"Alpha"}');
            Payloads.Add(Prefix + '"networks":["PEPPOL","INTERNAL","EXTERNAL","PEPPOL"],"query":"Alpha"}');
            Payloads.Add(Prefix + '"networks":["PEPPOL"],"query":"abc"}');
            Payloads.Add(Prefix + '"networks":["PEPPOL"]}');
            Payloads.Add(Prefix + '"networks":["PEPPOL"],"query":"Alpha","countries":["is"]}');
            Payloads.Add(Prefix + '"networks":["PEPPOL"],"query":"Alpha","countries":["XX"]}');
            Payloads.Add(Prefix + '"networks":["PEPPOL"],"query":"Alpha","page":0}');
            Payloads.Add(Prefix + '"networks":["PEPPOL"],"query":"Alpha","pageSize":101}');
            Payloads.Add(Prefix + '"networks":["PEPPOL"],"query":"Alpha","pageSize":"5"}');
            Payloads.Add(Prefix + '"networks":["PEPPOL"],"query":"Alpha","bid":"123"}');
            Payloads.Add(Prefix + '"networks":["PEPPOL"],"query":"Alpha","connectionCode|networks":true}');
            Payloads.Add(Prefix + '"networks":["PEPPOL"],"query":"Alpha","networks|query":true}');
            Payloads.Add('{"networks":["PEPPOL"],"query":"Alpha"}');
            Payloads.Add('{"connectionCode":"XNONE","networks":["PEPPOL"],"query":"Alpha"}');
            foreach Payload in Payloads do
                Refused(1, Payload);
            Assert.AreEqual(0, Calls, 'No provider call, not even a token request.');
            Assert.AreEqual(0, TokenScopes.Count(), 'No token request.');
        end;
    end;

    /// <summary>AC3: 400 and 404 are not retried; 429, 503 and timeouts are retried at most three attempts; answers never leak provider text.</summary>
    [Test]
    procedure AC3_ReceiversProviderErrorsAndRetries()
    var
        Result: JsonObject;
        Text: Text;
        Payload: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Payload := '{"connectionCode":"' + ConnectionCode + '","networks":["PEPPOL"],"query":"Alpha"}';
            Enqueue(400, '{"code":"BAD_REQUEST","message":"bift-test-secret-leak"}');
            Text := Refused(1, Payload);
            Assert.AreEqual(1, Calls, '400 is never retried.');
            Assert.IsTrue(Text.Contains('400'), 'HTTP status named.');
            Assert.IsTrue(Text.Contains('BAD_REQUEST'), 'Sanitized code named.');
            Assert.IsFalse(Text.Contains('bift-test-secret-leak'), 'Provider message never repeated.');
            Enqueue(404, '{"code":"lower case code with spaces"}');
            Text := Refused(1, Payload);
            Assert.AreEqual(2, Calls, '404 is never retried.');
            Assert.IsTrue(Text.Contains('none'), 'Unsafe code replaced by none.');
            Enqueue(429, '');
            Enqueue(200, ReceiversTok);
            Result := Success(1, Payload);
            Assert.AreEqual(4, Calls, '429 retried once.');
            Assert.AreEqual(2, Result.GetArray('receivers').Count(), 'Rows after retry.');
            Enqueue(0, '');
            Enqueue(200, ReceiversTok);
            Success(1, Payload);
            Assert.AreEqual(6, Calls, 'A timeout is retried.');
            Enqueue(503, '');
            Enqueue(503, '');
            Enqueue(503, '');
            Refused(1, Payload);
            Assert.AreEqual(9, Calls, 'At most three attempts.');
            Enqueue(200, '{"not":"an array"}');
            Refused(1, Payload);
            Enqueue(200, '[{"network":"PEPPOL"}]');
            Text := Refused(1, Payload);
            Assert.IsFalse(Text.Contains('PEPPOL'), 'No partial result.');
        end;
    end;

    /// <summary>#48 AC2: more than one entry in countries is refused first, with InvalidParameter and a translated next step, without a token request or a call.</summary>
    [Test]
    procedure Issue48_MoreThanOneCountryRefused()
    var
        Payloads: List of [Text];
        NextSteps: List of [Text];
        Errors: List of [Text];
        Payload: Text;
        Prefix: Text;
        Result: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Clear(Payloads);
            Prefix := '{"connectionCode":"' + ConnectionCode + '","networks":["PEPPOL"],"query":"Alpha","countries":';
            Payloads.Add(Prefix + '["IS","NO"]}');
            Payloads.Add(Prefix + '["IS","IS"]}');
            Payloads.Add(Prefix + '["IS","XX"]}');
            Payloads.Add('{"countries":["IS",1],"unknown":true}');
            foreach Payload in Payloads do begin
                Clear(Result);
                Result.ReadFrom(Refused(1, Payload));
                Assert.AreEqual('InvalidParameter', Result.GetText('code'), 'Code: ' + Payload);
                Assert.AreEqual('countries', Result.GetText('parameter'), 'Field: ' + Payload);
                Assert.IsTrue(Result.GetText('error').Contains('countries') and Result.GetText('error').Contains('2'), 'Field and count in the text: ' + Payload);
            end;
            Errors.Add(Result.GetText('error'));
            NextSteps.Add(Result.GetText('nextStep'));
            Clear(Payloads);
            Payloads.Add(Prefix + '[]}');
            Payloads.Add(Prefix + '["XX"]}');
            Payloads.Add(Prefix + '"IS"}');
            foreach Payload in Payloads do begin
                Clear(Result);
                Result.ReadFrom(Refused(1, Payload));
                Assert.AreEqual('BusinessCentralError', Result.GetText('code'), 'Other refusals keep their code: ' + Payload);
            end;
            Assert.AreEqual(0, Calls, 'No provider call.');
            Assert.AreEqual(0, TokenScopes.Count(), 'No token request.');
        end;
        Assert.AreNotEqual('', NextSteps.Get(1), 'Next step.');
        Assert.AreNotEqual(NextSteps.Get(1), NextSteps.Get(2), 'The next step is translated.');
        Assert.AreNotEqual(Errors.Get(1), Errors.Get(2), 'The error is translated.');
    end;

    /// <summary>#48 AC2: the permission check comes before the count of countries.</summary>
    [Test]
    procedure Issue48_PermissionBeforeCountries()
    var
        Result: JsonObject;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            SetRole('MAV PtnrRead ori');
            Clear(Result);
            Result.ReadFrom(Refused(1, '{"connectionCode":"' + ConnectionCode + '","networks":["PEPPOL"],"query":"Alpha","countries":["IS","NO"]}'));
            Assert.AreEqual('PermissionDenied', Result.GetText('code'), 'Permission first.');
            Assert.AreEqual(0, Calls, 'No provider call.');
        end;
    end;

    /// <summary>#48 AC3: HTTP 400 invalid_parameters says that a value was refused and shows Maventa's code and details in full, also for a user with only the Foundation Read role.</summary>
    [Test]
    procedure Issue48_InvalidParametersShowsDetails()
    var
        Texts: List of [Text];
        Payloads: List of [Text];
        Text: Text;
        Kind: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            LowerPermissions.SetExactPermissionSet('BIFROST Read ori');
            LowerPermissions.AddPermissionSet('BIFROST API ori');
            LowerPermissions.AddPermissionSet('Maventa Test ori');
            Clear(Payloads);
            Payloads.Add('{"connectionCode":"' + ConnectionCode + '","networks":["PEPPOL"],"query":"Alpha","countries":["IS"]}');
            Payloads.Add('{"connectionCode":"' + ConnectionCode + '","businessIds":["biz-1"],"country":"IS"}');
            Payloads.Add('{"connectionCode":"' + ConnectionCode + '"}');
            for Kind := 1 to 3 do begin
                Enqueue(400, '{"code":"invalid_parameters","message":"Bad request","details":["[country] is invalid"]}');
                Text := RefusedText(Kind, Payloads.Get(Kind));
                Assert.IsTrue(Text.Contains('invalid_parameters: Bad request; [country] is invalid'), 'Code and details in full: ' + Text);
                Assert.IsTrue(Text.Contains('HTTP 400'), 'Status: ' + Text);
                Assert.AreEqual(Kind, Calls, 'Never retried.');
                Texts.Add(Text);
            end;
        end;
        for Kind := 1 to 3 do
            Assert.AreNotEqual(Texts.Get(Kind), Texts.Get(Kind + 3), 'The error is translated.');
    end;

    /// <summary>#48 AC3: sent values, key-like values and web addresses in Maventa's details never show, whatever the cleaning did to the address first.</summary>
    [Test]
    procedure Issue48_InvalidParametersIsCleaned()
    var
        Queries: List of [Text];
        Query: Text;
        Payload: Text;
        Text: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Payload := '{"connectionCode":"' + ConnectionCode + '","networks":["PEPPOL"],"query":"Alpha","countries":["IS"]}';
            Enqueue(400, '{"code":"invalid_parameters","details":["[country] is invalid","key 0f8fad5b-d9cb-469f-a165-70867728950e","name Alpha","see https://ax-stage.maventa.com/v1/lookup/receivers?name=Alpha;country=IS","or HTTP://validator-stage.maventa.com/doc"]}');
            Text := RefusedText(1, Payload);
            Assert.IsTrue(Text.Contains('invalid_parameters; [country] is invalid; key ***; name ***; see ***; or ***'), 'Cleaned details: ' + Text);
            Assert.IsFalse(Text.Contains('0f8fad5b'), 'No key-like value.');
            Assert.IsFalse(Text.Contains('maventa.com'), 'No address.');
            Assert.IsFalse(Text.Contains('Alpha'), 'No sent value.');
            Assert.IsFalse(Text.Contains('country='), 'No part of the address after a semicolon.');
            // A sent value that is a part of the address or overlaps it must not hide the rest of the address from the cleaning.
            Clear(Queries);
            Queries.Add('http');
            Queries.Add('s://');
            Queries.Add('https:');
            Queries.Add('HTTPS://');
            Queries.Add('://validator');
            Queries.Add('s://validator-stage.maventa.com');
            foreach Query in Queries do begin
                Enqueue(400, '{"code":"invalid_parameters","message":"Read https://validator-stage.maventa.com/msg","details":["see https://validator-stage.maventa.com/doc","or http:\/\/validator-stage.maventa.com\/doc; now"]}');
                Text := RefusedText(1, Payload.Replace('Alpha', Query));
                Assert.IsTrue(Text.EndsWith(': invalid_parameters: Read ***; see ***; or ***; now'), 'Whole addresses are removed for the query ' + Query + ': ' + Text);
            end;
            // The rest of a sent value that contains an address does not show either.
            Enqueue(400, '{"code":"invalid_parameters","details":["name Alpha https://alpha.example/doc Beta is invalid"]}');
            Text := RefusedText(1, Payload.Replace('Alpha', 'Alpha https://alpha.example/doc Beta'));
            Assert.IsTrue(Text.EndsWith(': invalid_parameters; name *** is invalid'), 'The whole sent value is removed: ' + Text);
            // The decision uses the raw code, also when a sent value is part of it and it cannot be shown.
            Enqueue(400, '{"code":"invalid_parameters","details":["[country] is wrong"]}');
            Text := RefusedText(1, Payload.Replace('Alpha', 'parameters'));
            Assert.IsTrue(Text.EndsWith(': [country] is wrong'), 'Details without the code: ' + Text);
            // Nothing readable, and other codes or statuses.
            Enqueue(400, '{"code":"invalid_parameters"}');
            Assert.IsTrue(RefusedText(1, Payload).EndsWith(': invalid_parameters'), 'Code without details.');
            Enqueue(400, '{"code":"OTHER_CODE","details":["[country] is invalid"]}');
            Text := RefusedText(1, Payload);
            Assert.IsTrue(Text.Contains('OTHER_CODE') and not Text.Contains('[country]'), 'Another code keeps the old text: ' + Text);
            Enqueue(404, '{"code":"invalid_parameters","details":["[country] is invalid"]}');
            Text := RefusedText(1, Payload);
            Assert.IsTrue(Text.Contains('404') and not Text.Contains('[country]'), 'Another status keeps the old text: ' + Text);
        end;
    end;

    /// <summary>#48 AC5: the contract says one country, and the endpoint help and description point to the receiver lookup.</summary>
    [Test]
    procedure Issue48_HelpFollowsTheContract()
    var
        Receivers: Codeunit "Mav Receivers Lookup Impl ori";
        Endpoints: Codeunit "Mav Endpoints Lookup Impl ori";
        Chapter: JsonArray;
        Text: Text;
        Original: Integer;
    begin
        Receivers.GetParameters(Chapter);
        Chapter.WriteTo(Text);
        Assert.IsTrue(Text.Contains('Exactly one ISO 3166-1 alpha-2 code'), 'One country.');
        Assert.IsFalse(Text.Contains('up to 50'), 'The old limit is gone.');
        Receivers.GetErrors(Chapter);
        Chapter.WriteTo(Text);
        Assert.IsTrue(Text.Contains('InvalidParameter') and Text.Contains('invalid_parameters'), 'Receiver errors.');
        Endpoints.GetNotes(Text);
        Assert.IsTrue(Text.Contains('does not show whether the company can receive') and Text.Contains('Maventa.Receivers.Lookup'), 'Endpoint notes.');
        Original := GlobalLanguage();
        foreach Lcid in Languages() do begin
            GlobalLanguage(Lcid);
            Assert.IsTrue(Endpoints.GetDescription().Contains('Maventa.Receivers.Lookup'), 'Endpoint description.');
        end;
        GlobalLanguage(Original);
    end;

    /// <summary>AC1: endpoint lookup maps bid and sending, defaults sending to invoice and refuses invalid input before HTTP.</summary>
    [Test]
    procedure AC1_EndpointsHappyAndInvalid()
    var
        Result: JsonObject;
        Rows: JsonArray;
        Token: JsonToken;
        Payloads: List of [Text];
        Payload: Text;
        Prefix: Text;
        Text: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Enqueue(200, '[{"bid":"biz-1","sending":["invoice","other"],"api_key":"bift-test-secret-leak"},{"bid":"biz-2"}]');
            Result := Success(2, '{"connectionCode":"' + ConnectionCode + '","businessIds":["biz-1","biz 2"],"country":"IS"}');
            Rows := Result.GetArray('endpoints');
            Assert.AreEqual(2, Rows.Count(), 'Two rows.');
            Rows.Get(0, Token);
            Assert.AreEqual('biz-1', Token.AsObject().GetText('businessId'), 'bid to businessId.');
            Assert.AreEqual(2, Token.AsObject().GetArray('sending').Count(), 'sending kept.');
            Rows.Get(1, Token);
            Assert.AreEqual(0, Token.AsObject().GetArray('sending').Count(), 'Missing sending is empty.');
            Assert.AreEqual('https://ax-stage.maventa.com/v1/lookup/endpoints?business_ids[]=biz-1&business_ids[]=biz%202&sending[]=invoice&country=IS', Urls.Get(1), 'Exact path, default sending.');
            Result.WriteTo(Text);
            Assert.IsFalse(Text.Contains('bift-test-secret-leak'), 'Unknown provider fields are ignored.');
            Enqueue(200, '[]');
            Result := Success(2, '{"connectionCode":"' + ConnectionCode + '","businessIds":["biz-1"],"sending":["invoice","credit_note"]}');
            Assert.AreEqual(0, Result.GetArray('endpoints').Count(), 'Empty answer is an empty list.');
            Assert.IsTrue(Urls.Get(2).EndsWith('sending[]=invoice&sending[]=credit_note'), 'Explicit sending.');
            Prefix := '{"connectionCode":"' + ConnectionCode + '",';
            Payloads.Add(Prefix + '"businessIds":[]}');
            Payloads.Add(Prefix + '"businessIds":["a","b","c","d","e","f","g","h","i","j","k"]}');
            Payloads.Add(Prefix + '"businessIds":["a"],"country":"xx"}');
            Payloads.Add(Prefix + '"businessIds":["a"],"sending":["bad value"]}');
            Payloads.Add(Prefix + '"businessIds":["a"],"extra":true}');
            Payloads.Add(Prefix + '"country":"IS"}');
            foreach Payload in Payloads do
                Refused(2, Payload);
            Assert.AreEqual(2, Calls, 'Invalid input made no further call.');
            Enqueue(404, '{"code":"NOT_FOUND"}');
            Refused(2, '{"connectionCode":"' + ConnectionCode + '","businessIds":["a"]}');
            Assert.AreEqual(3, Calls, '404 is not retried.');
        end;
    end;

    /// <summary>AC1: the operator list maps operator_id and name only.</summary>
    [Test]
    procedure AC1_OperatorsList()
    var
        Result: JsonObject;
        Token: JsonToken;
        Text: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Enqueue(503, '');
            Enqueue(200, '[{"operator_id":"OP1","name":"Operator One","country":"IS","api_key":"bift-test-secret-leak"}]');
            Result := Success(3, '{"connectionCode":"' + ConnectionCode + '"}');
            Result.GetArray('operators').Get(0, Token);
            Assert.AreEqual('OP1', Token.AsObject().GetText('code'), 'operator_id to code.');
            Assert.AreEqual('Operator One', Token.AsObject().GetText('name'), 'name.');
            Assert.IsFalse(Token.AsObject().Contains('country'), 'Country is dropped.');
            Result.WriteTo(Text);
            Assert.IsFalse(Text.Contains('bift-test-secret-leak'), 'Unknown provider fields ignored.');
            Assert.AreEqual(2, Calls, 'One retry after 503.');
            Assert.AreEqual('https://ax-stage.maventa.com/v1/definitions/operators', Urls.Get(2), 'Exact path.');
            Refused(3, '{"connectionCode":"' + ConnectionCode + '","extra":1}');
            Enqueue(200, '[{"name":"x"}]');
            Refused(3, '{"connectionCode":"' + ConnectionCode + '"}');
        end;
    end;

    /// <summary>AC2 and AC3: OK, WARNING and ERROR stay distinct; assertions come only from the Validator; the staged file is consumed.</summary>
    [Test]
    procedure AC23_ValidateResultsAndConsumption()
    var
        Result: JsonObject;
        StagingId: Guid;
        Token: JsonToken;
        Text: Text;
        Outcome: Text;
        State: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            State := BusinessState();
            foreach Outcome in ValidatorOutcomes() do begin
                StagingId := Stage(XmlTok, 'invoice.xml', 'application/xml');
                Enqueue(200, ValidatorBody(Outcome));
                Result := Success(4, ValidatePayload(StagingId, 'invoice.xml'));
                Assert.AreEqual(Outcome, Result.GetText('result'), 'Result mirrors the provider.');
                if Outcome = 'OK' then
                    Assert.AreEqual(0, Result.GetArray('assertions').Count(), 'No assertion is made up.')
                else begin
                    Result.GetArray('assertions').Get(0, Token);
                    Assert.AreEqual('WARNING', Token.AsObject().GetText('severity'), 'status to severity.');
                    Assert.AreEqual('rule-1', Token.AsObject().GetText('code'), 'test to code.');
                    Assert.AreEqual('Title one', Token.AsObject().GetText('message'), 'title to message.');
                    Assert.AreEqual('/Invoice/ID', Token.AsObject().GetText('location'), 'location.');
                    Assert.IsFalse(Token.AsObject().Contains('id'), 'Provider id dropped.');
                    Assert.IsFalse(Token.AsObject().Contains('phasein'), 'phasein dropped.');
                end;
                Assert.AreEqual('UBL', Result.GetText('detectedFormat'), 'Detected format.');
                Assert.IsFalse(BlobExists(StagingId), 'The staged file is consumed after an answer.');
                Result.WriteTo(Text);
                Assert.IsFalse(Text.Contains('bift-test-secret-leak'), 'Unknown provider fields ignored.');
                Assert.AreEqual(State, BusinessState(), 'A validation creates no invoice, business record or approval.');
            end;
            Assert.AreEqual(3, Calls, 'One provider call per validation.');
            Assert.AreEqual('POST', Methods.Get(1), 'POST.');
            Assert.AreEqual('https://validator-stage.maventa.com/v1/validate', Urls.Get(1), 'Validator host and path.');
            Assert.AreEqual('content-type=multipart/form-data;part=file', PublicBodies.Get(1), 'Multipart with part file.');
            Assert.AreEqual('grant_type=client_credentials&scope=validate', TokenScopes.Get(1), 'Scope validate.');
        end;
    end;

    /// <summary>AC3: 400 UNKNOWN_DOCUMENT is a structured refusal, never OK, never retried, with a next step.</summary>
    [Test]
    procedure AC3_ValidateUnknownDocumentRefusal()
    var
        StagingId: Guid;
        State: Text;
        Text: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            State := BusinessState();
            StagingId := Stage('<Incomplete/>', 'incomplete.xml', 'application/xml');
            Assert.IsTrue(BlobExists(StagingId), 'The staged file exists before the call.');
            Enqueue(400, UnknownDocTok);
            Text := Refused(4, ValidatePayload(StagingId, 'incomplete.xml'));
            Assert.AreEqual(BlobExistsAfterRefusal(), BlobExists(StagingId), 'Staged file restored by the dispatch rollback after the provider refusal.');
            Assert.AreEqual(State, BusinessState(), 'No invoice, business record or approval after the refusal.');
            Assert.AreEqual(1, Calls, 'Exactly one provider call, never retried.');
            Assert.IsTrue(Text.Contains('UNKNOWN_DOCUMENT'), 'Code named.');
            Assert.IsTrue(Text.Contains('400'), 'Status named.');
            Assert.IsFalse(Text.Contains('"result":"OK"'), 'Never OK.');
            Assert.IsFalse(Text.Contains('Unable to detect document format'), 'Provider message not repeated.');
            Enqueue(400, '{"code":"OTHER_CODE","message":"bift-test-secret-leak"}');
            StagingId := Stage('<Incomplete/>', 'incomplete.xml', 'application/xml');
            Text := Refused(4, ValidatePayload(StagingId, 'incomplete.xml'));
            Assert.AreEqual(2, Calls, 'Other 400 is not retried.');
            Assert.IsFalse(Text.Contains('bift-test-secret-leak'), 'No provider text.');
            Assert.AreEqual(State, BusinessState(), 'No business state after the other 400 refusal.');
        end;
    end;

    /// <summary>AC2: every staging, type, size and XML refusal happens before HTTP; refusals before the take leave the blob.</summary>
    [Test]
    procedure AC2_ValidatePreHttpRefusals()
    var
        Setup: Record "Maventa Setup ori";
        StagingId: Guid;
        State: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            State := BusinessState();
            StagingId := Stage(XmlTok, 'invoice.xml', 'application/xml');
            Refused(4, ValidatePayload(StagingId, 'invoice.pdf'));
            Refused(4, ValidatePayload(StagingId, '.xml'));
            Refused(4, '{"connectionCode":"' + ConnectionCode + '","stagingId":"not-a-guid","fileName":"a.xml"}');
            Refused(4, '{"connectionCode":"' + ConnectionCode + '","stagingId":"00000000-0000-0000-0000-000000000000","fileName":"a.xml"}');
            Refused(4, '{"connectionCode":"' + ConnectionCode + '","stagingId":"' + LowerCase(Format(StagingId, 0, 4)) + '","fileName":"a.xml","extra":1}');
            Refused(4, ValidatePayload(CreateGuid(), 'invoice.xml'));
            Refused(4, '{"connectionCode":"XNONE","stagingId":"' + LowerCase(Format(StagingId, 0, 4)) + '","fileName":"a.xml"}');
            Assert.IsTrue(BlobExists(StagingId), 'A refusal before the take leaves the staged file.');
            Refused(4, ValidatePayload(Stage('<a>', 'broken.xml', 'application/xml'), 'broken.xml'));
            Refused(4, ValidatePayload(Stage('plain text', 'text.xml', 'text/plain'), 'text.xml'));
            Refused(4, ValidatePayload(Stage('', 'empty.xml', 'application/xml'), 'empty.xml'));
            SetRole('MAV Admin ori');
            Setup.Get(ConnectionCode);
            Setup."Max File Bytes" := 20;
            Setup.Modify();
            Commit();
            SetRole('BIFROST MAVRead ori');
            Refused(4, ValidatePayload(Stage(XmlTok, 'big.xml', 'application/xml'), 'big.xml'));
            Assert.AreEqual(0, Calls, 'No provider call, not even a token request.');
            Assert.AreEqual(0, TokenScopes.Count(), 'No token request.');
            Assert.AreEqual(State, BusinessState(), 'No business state after the refusals.');
        end;
    end;

    /// <summary>AC3: Validator 429, 503 and timeouts are retried boundedly; 404 and an invalid answer are refusals; no secret leaks.</summary>
    [Test]
    procedure AC3_ValidateRetriesAndInvalidAnswers()
    var
        Result: JsonObject;
        Text: Text;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            Enqueue(429, '');
            Enqueue(0, '');
            Enqueue(200, ValidatorBody('OK'));
            Result := Success(4, ValidatePayload(Stage(XmlTok, 'a.xml', 'application/xml'), 'a.xml'));
            Assert.AreEqual('OK', Result.GetText('result'), 'Result after retries.');
            Assert.AreEqual(3, Calls, 'Three attempts.');
            Enqueue(503, '');
            Enqueue(503, '');
            Enqueue(503, '');
            Refused(4, ValidatePayload(Stage(XmlTok, 'a.xml', 'application/xml'), 'a.xml'));
            Assert.AreEqual(6, Calls, 'Bounded at three attempts.');
            Enqueue(404, '{"code":"NOT_FOUND"}');
            Refused(4, ValidatePayload(Stage(XmlTok, 'a.xml', 'application/xml'), 'a.xml'));
            Assert.AreEqual(7, Calls, '404 is not retried.');
            Enqueue(200, '{"result":"MAYBE"}');
            Text := Refused(4, ValidatePayload(Stage(XmlTok, 'a.xml', 'application/xml'), 'a.xml'));
            Assert.IsFalse(Text.Contains('MAYBE'), 'Unknown result is not echoed.');
            Enqueue(200, 'not json bift-test-secret-leak');
            Text := Refused(4, ValidatePayload(Stage(XmlTok, 'a.xml', 'application/xml'), 'a.xml'));
            Assert.IsFalse(Text.Contains('bift-test-secret-leak'), 'Body not echoed.');
        end;
    end;

    /// <summary>Permission boundary: the read capability grants all four types; no Maventa set or partner-only sets refuse with zero HTTP.</summary>
    [Test]
    procedure Permission_ReadGrantsAndOthersDeny()
    var
        Role: Text;
        Roles: List of [Text];
        Kind: Integer;
    begin
        foreach Lcid in Languages() do begin
            Initialize();
            SetRole('BIFROST MAVRead ori');
            Enqueue(200, ReceiversTok);
            Enqueue(200, '[]');
            Enqueue(200, '[]');
            Enqueue(200, ValidatorBody('OK'));
            Success(1, '{"connectionCode":"' + ConnectionCode + '","networks":["PEPPOL"],"query":"Alpha"}');
            Success(2, '{"connectionCode":"' + ConnectionCode + '","businessIds":["a"]}');
            Success(3, '{"connectionCode":"' + ConnectionCode + '"}');
            Success(4, ValidatePayload(Stage(XmlTok, 'a.xml', 'application/xml'), 'a.xml'));
            Assert.AreEqual(4, Calls, 'Reader made the four calls.');
            Roles.Add('MAV PtnrRead ori');
            Roles.Add('MAV PtnrAdmin ori');
            Roles.Add('NONE');
            foreach Role in Roles do begin
                if Role = 'NONE' then begin
                    LowerPermissions.SetExactPermissionSet('BIFROST API ori');
                    LowerPermissions.AddPermissionSet('Maventa Test ori');
                end else
                    SetRole(CopyStr(Role, 1, 20));
                for Kind := 1 to 4 do
                    Refused(Kind, '{"connectionCode":"' + ConnectionCode + '","networks":["PEPPOL"],"query":"Alpha","businessIds":["a"],"stagingId":"' + LowerCase(Format(CreateGuid(), 0, 4)) + '","fileName":"a.xml"}');
            end;
            Assert.AreEqual(4, Calls, 'Denied callers made no HTTP call.');
        end;
    end;

    /// <summary>Help: descriptions, keywords and selection text are translated; every contract chapter exists and is clean.</summary>
    [Test]
    procedure Help_TranslatedAndContractChapters()
    var
        Receivers: Codeunit "Mav Receivers Lookup Impl ori";
        Endpoints: Codeunit "Mav Endpoints Lookup Impl ori";
        Operators: Codeunit "Mav Operators List Impl ori";
        Validate: Codeunit "Mav Doc Validate Impl ori";
        English: List of [Text];
        Icelandic: List of [Text];
        Original: Integer;
        Index: Integer;
        Overview: Text;
        Notes: Text;
        Json: JsonObject;
        JsonList: JsonArray;
    begin
        Original := GlobalLanguage();
        GlobalLanguage(1033);
        English.Add(Receivers.GetDescription());
        English.Add(Receivers.GetKeywords());
        English.Add(Endpoints.GetDescription());
        English.Add(Endpoints.GetKeywords());
        English.Add(Operators.GetDescription());
        English.Add(Operators.GetKeywords());
        English.Add(Validate.GetDescription());
        English.Add(Validate.GetKeywords());
        GlobalLanguage(1039);
        Icelandic.Add(Receivers.GetDescription());
        Icelandic.Add(Receivers.GetKeywords());
        Icelandic.Add(Endpoints.GetDescription());
        Icelandic.Add(Endpoints.GetKeywords());
        Icelandic.Add(Operators.GetDescription());
        Icelandic.Add(Operators.GetKeywords());
        Icelandic.Add(Validate.GetDescription());
        Icelandic.Add(Validate.GetKeywords());
        GlobalLanguage(Original);
        for Index := 1 to English.Count() do begin
            Assert.AreNotEqual('', English.Get(Index), 'English text ' + Format(Index));
            Assert.AreNotEqual(English.Get(Index), Icelandic.Get(Index), 'Icelandic text must be translated ' + Format(Index));
        end;
        Assert.IsTrue(Receivers.GetEnvelope(Json) and Receivers.GetResponse(Json) and Receivers.GetEffect(Json) and Receivers.GetMetering(Json) and Receivers.GetWorkflow(Json), 'Receivers object chapters.');
        Assert.IsTrue(Receivers.GetParameters(JsonList) and Receivers.GetErrors(JsonList) and Receivers.GetRelated(JsonList) and Receivers.GetExamples(JsonList), 'Receivers array chapters.');
        Assert.IsTrue(Receivers.GetOverview(Overview) and Receivers.GetNotes(Notes), 'Receivers text chapters.');
        Assert.IsTrue(Endpoints.GetEnvelope(Json) and Endpoints.GetResponse(Json) and Endpoints.GetEffect(Json) and Endpoints.GetMetering(Json) and Endpoints.GetWorkflow(Json), 'Endpoints object chapters.');
        Assert.IsTrue(Endpoints.GetParameters(JsonList) and Endpoints.GetErrors(JsonList) and Endpoints.GetRelated(JsonList) and Endpoints.GetExamples(JsonList), 'Endpoints array chapters.');
        Assert.IsTrue(Operators.GetEnvelope(Json) and Operators.GetResponse(Json) and Operators.GetEffect(Json) and Operators.GetMetering(Json) and Operators.GetWorkflow(Json), 'Operators object chapters.');
        Assert.IsTrue(Operators.GetParameters(JsonList) and Operators.GetErrors(JsonList) and Operators.GetRelated(JsonList) and Operators.GetExamples(JsonList), 'Operators array chapters.');
        Assert.IsTrue(Validate.GetEnvelope(Json) and Validate.GetResponse(Json) and Validate.GetEffect(Json) and Validate.GetMetering(Json) and Validate.GetWorkflow(Json), 'Validate object chapters.');
        Assert.IsTrue(Validate.GetParameters(JsonList) and Validate.GetErrors(JsonList) and Validate.GetRelated(JsonList) and Validate.GetExamples(JsonList), 'Validate array chapters.');
        Assert.IsTrue(Validate.GetOverview(Overview) and Validate.GetNotes(Notes), 'Validate text chapters.');
        Assert.IsTrue(Notes.Contains('UNKNOWN_DOCUMENT'), 'Validate notes explain the refusal.');
        Assert.IsFalse(Validate.GetTarget(JsonList), 'No target chapter.');
    end;

    /// <summary>Host rules: the Validator has its own fixed host; neither host accepts the other, credentials in the address or a backslash.</summary>
    [Test]
    procedure Http_ValidatorHostIsFixed()
    var
        Environment: Enum "Maventa Environment ori";
    begin
        Assert.AreEqual('https://validator-stage.maventa.com', HttpMgt.ValidatorBaseUrl(Environment::Test), 'Test Validator host.');
        Assert.AreEqual('https://validator.maventa.com', HttpMgt.ValidatorBaseUrl(Environment::Production), 'Production Validator host.');
        Assert.IsTrue(HttpMgt.IsAllowedValidatorUrl(Environment::Test, 'https://validator-stage.maventa.com/v1/validate'), 'Validator allowed.');
        Assert.IsFalse(HttpMgt.IsAllowedValidatorUrl(Environment::Test, 'https://ax-stage.maventa.com/v1/validate'), 'AutoXChange host refused for the Validator.');
        Assert.IsFalse(HttpMgt.IsAllowedUrl(Environment::Test, 'https://validator-stage.maventa.com/v1/validate'), 'Validator host refused for AutoXChange.');
        Assert.IsFalse(HttpMgt.IsAllowedValidatorUrl(Environment::Test, 'https://validator-stage.maventa.com/@evil'), 'No @.');
        Assert.IsFalse(HttpMgt.IsAllowedValidatorUrl(Environment::Test, 'https://validator-stage.maventa.com.evil.test/v1/validate'), 'No look-alike host.');
        Assert.IsFalse(HttpMgt.IsAllowedValidatorUrl(Environment::Test, 'http://validator-stage.maventa.com/v1/validate'), 'HTTPS only.');
    end;

    /// <summary>Whether the staged blob is expected to exist after a provider refusal: the dispatch rollback restores the taken blob (ruling 7809409641, point 3); Foundation retention removes it later.</summary>
    local procedure BlobExistsAfterRefusal(): Boolean
    begin
        exit(true);
    end;

    /// <summary>Counts the business records and Maventa approvals that a read must never create.</summary>
    local procedure BusinessState() State: Text
    var
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        PurchInvHeader: Record "Purch. Inv. Header";
        GLEntry: Record "G/L Entry";
        Approval: Record "Maventa Approval ori";
    begin
        SetRole('MAV Admin ori');
        LowerPermissions.AddPermissionSet('D365 READ');
        State := StrSubstNo('%1|%2|%3|%4|%5|%6', SalesHeader.Count(), PurchaseHeader.Count(), SalesInvoiceHeader.Count(), PurchInvHeader.Count(), GLEntry.Count(), Approval.Count());
        SetRole('BIFROST MAVRead ori');
    end;

    local procedure Languages() Values: List of [Integer]
    begin
        Values.Add(1033);
        Values.Add(1039);
    end;

    local procedure ValidatorOutcomes() Values: List of [Text]
    begin
        Values.Add('OK');
        Values.Add('WARNING');
        Values.Add('ERROR');
    end;

    local procedure ValidatorBody(Outcome: Text): Text
    begin
        if Outcome = 'OK' then
            exit('{"request_id":"r","result":"OK","document_format":"UBL","assertions":[],"api_key":"bift-test-secret-leak"}');
        exit('{"request_id":"r","result":"' + Outcome + '","document_format":"UBL","assertions":[{"id":"bift-test-secret-leak","status":"WARNING","title":"Title one","location":"/Invoice/ID","test":"rule-1","phasein":false}]}');
    end;

    local procedure ValidatePayload(StagingId: Guid; FileName: Text): Text
    begin
        exit('{"connectionCode":"' + ConnectionCode + '","stagingId":"' + LowerCase(Format(StagingId, 0, 4)) + '","fileName":"' + FileName + '"}');
    end;

    local procedure Stage(Content: Text; FileName: Text; ContentType: Text): Guid
    var
        BlobStaging: Codeunit "Blob Staging ori";
        TempBlob: Codeunit "Temp Blob";
        OutStr: OutStream;
        InStr: InStream;
    begin
        TempBlob.CreateOutStream(OutStr, TextEncoding::UTF8);
        OutStr.WriteText(Content);
        TempBlob.CreateInStream(InStr, TextEncoding::UTF8);
        exit(BlobStaging.Create(InStr, CopyStr(FileName, 1, 250), CopyStr(ContentType, 1, 100), 'X-M2-TEST'));
    end;

    local procedure BlobExists(StagingId: Guid): Boolean
    var
        BlobStaging: Codeunit "Blob Staging ori";
    begin
        exit(BlobStaging.Exists(StagingId));
    end;

    local procedure Initialize()
    begin
        if not Bound then
            Bound := BindSubscription(this);
        Clear(Statuses);
        Clear(Bodies);
        Clear(Methods);
        Clear(Urls);
        Clear(PublicBodies);
        Clear(TokenScopes);
        Calls := 0;
        SetRole('MAV Admin ori');
        CreateCustomer();
        SetRole('BIFROST MAVRead ori');
    end;

    local procedure SetRole(Role: Code[20])
    begin
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Permission mocking must be active.');
        LowerPermissions.SetExactPermissionSet(Role);
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('Maventa Test ori');
    end;

    local procedure CreateCustomer()
    var
        Setup: Record "Maventa Setup ori";
    begin
        ConnectionCode := CopyStr('X' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 20);
        Setup.Init();
        Setup.Code := ConnectionCode;
        Setup.Insert(true);
        Setup.Validate("Company Reference", CreateGuid());
        Setup.Modify(true);
        TokenMgt.StoreKey(false, ConnectionCode, false, SecretText.SecretStrSubstNo('bift-test-user-key'));
        TokenMgt.StoreKey(false, ConnectionCode, true, SecretText.SecretStrSubstNo('bift-test-vendor-key'));
        Setup.Get(ConnectionCode);
        Setup.Validate(Enabled, true);
        Setup.Modify(true);
        Commit();
    end;

    local procedure Enqueue(Status: Integer; Body: Text)
    begin
        Statuses.Add(Status);
        Bodies.Add(Body);
    end;

    local procedure Success(Kind: Integer; Payload: Text) Result: JsonObject
    var
        Text: Text;
    begin
        Text := Dispatch(Kind, Payload);
        Assert.IsTrue(Result.ReadFrom(Text), 'JSON response: ' + Text);
        Assert.AreEqual('Success', Result.GetText('status'), Text);
    end;

    local procedure Refused(Kind: Integer; Payload: Text) Text: Text
    var
        Before: Integer;
        Result: JsonObject;
    begin
        Before := Calls;
        Text := Dispatch(Kind, Payload);
        Assert.IsTrue(Result.ReadFrom(Text), 'JSON response: ' + Text);
        Assert.AreEqual('Error', Result.GetText('status'), 'A structured refusal: ' + Text);
        Assert.IsTrue(Before <= Calls, 'Calls never decrease.');
    end;

    local procedure RefusedText(Kind: Integer; Payload: Text): Text
    var
        Result: JsonObject;
    begin
        Result.ReadFrom(Refused(Kind, Payload));
        Assert.AreEqual('BusinessCentralError', Result.GetText('code'), 'The error code stays.');
        exit(Result.GetText('error'));
    end;

    local procedure Dispatch(Kind: Integer; Payload: Text) ResponseText: Text
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContent: BigText;
        ContentType: Text[100];
        MessageId: Guid;
        EmptyTask: Guid;
        ResponseTime: Duration;
        MessageType: Enum "Message Type ori";
    begin
        case Kind of
            1:
                MessageType := MessageType::"Maventa.Receivers.Lookup";
            2:
                MessageType := MessageType::"Maventa.Endpoints.Lookup";
            3:
                MessageType := MessageType::"Maventa.Operators.List";
            4:
                MessageType := MessageType::"Maventa.Document.Validate";
        end;
        RequestContent.AddText(Payload);
        Dispatcher.EnqueueAndProcess(MessageType, Enum::"Message Version ori"::"1.0", '', 'X-M2-TEST', 'text/json', RequestContent, EmptyTask, Lcid, MessageId, ResponseContent, ContentType, ResponseTime);
        ResponseContent.GetSubText(ResponseText, 1);
        Assert.IsFalse(ResponseText.Contains('bift-test-token'), 'Token never returned.');
        Assert.IsFalse(ResponseText.Contains('bift-test-user-key'), 'User key never returned.');
        Assert.IsFalse(ResponseText.Contains('bift-test-vendor-key'), 'Vendor key never returned.');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Maventa HTTP ori", OnBeforeSendRequest, '', false, false)]
    local procedure MockSend(Method: Text; Url: Text; PublicBodyPart: Text; HasToken: Boolean; var Sent: Boolean; var StatusCode: Integer; var Body: Text; var RetryAfter: Text; var Handled: Boolean)
    begin
        Handled := true;
        RetryAfter := '0';
        if Url.EndsWith('/oauth2/token') then begin
            TokenScopes.Add(PublicBodyPart);
            Sent := true;
            StatusCode := 200;
            Body := TokenTok;
            exit;
        end;
        Calls += 1;
        Assert.IsTrue(Calls <= Statuses.Count(), 'Unexpected provider call: ' + Method + ' ' + Url);
        Assert.IsTrue(HasToken, 'Provider reads carry the bearer token.');
        Methods.Add(Method);
        Urls.Add(Url);
        PublicBodies.Add(PublicBodyPart);
        Sent := Statuses.Get(Calls) <> 0;
        StatusCode := Statuses.Get(Calls);
        Body := Bodies.Get(Calls);
    end;
}
