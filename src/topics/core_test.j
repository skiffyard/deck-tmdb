# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.29.0

# tmdb - white-box tests for the core topic.
# Spliced into tmdb_test.j via include - run with:
#   jennifer test src/tmdb_test.j

func testClientDefaults() {
    def c as Client init client("eyJhbGciOiJIUzI1NiJ9.token");
    testing.assertEqual($c.token, "eyJhbGciOiJIUzI1NiJ9.token");
    testing.assertEqual($c.apiKey, "");
    testing.assertEqual($c.userToken, "");
    testing.assertEqual($c.language, DEFAULT_LANGUAGE);
    testing.assertEqual($c.region, "");
    testing.assertFalse($c.includeAdult);
    testing.assertEqual($c.timeoutMs, DEFAULT_TIMEOUT_MS);
    testing.assertEqual($c.retries, DEFAULT_RETRIES);
    testing.assertEqual($c.backoffMs, DEFAULT_BACKOFF_MS);
    testing.assertFalse($c.verbose);
}

func testClientTrimsTheToken() {
    testing.assertEqual(client("  abc  ").token, "abc");
}

func testClientRefusesABlankToken() {
    testing.assertThrows("clientWithBlankToken", "tmdb");
}

func clientWithBlankToken() {
    client("   ");
}

func testClientFromApiKey() {
    def c as Client init clientFromApiKey("0123456789abcdef0123456789abcdef");
    testing.assertEqual($c.apiKey, "0123456789abcdef0123456789abcdef");
    testing.assertEqual($c.token, "");
    testing.assertFalse(hasBearer($c));
    testing.assertThrows("apiKeyClientWithBlankKey", "tmdb");
}

func apiKeyClientWithBlankKey() {
    clientFromApiKey("");
}

func testBuildersReturnCopies() {
    def c as Client init client("t");
    def other as Client init withLanguage($c, "de-DE");
    testing.assertEqual($c.language, DEFAULT_LANGUAGE);
    testing.assertEqual($other.language, "de-DE");
}

func testWithLanguageAcceptsBothShapes() {
    testing.assertEqual(withLanguage(client("t"), "de").language, "de");
    testing.assertEqual(withLanguage(client("t"), "pt-BR").language, "pt-BR");
    testing.assertEqual(withLanguage(client("t"), "  fr-FR  ").language, "fr-FR");
}

func testWithLanguageRefusesRubbish() {
    testing.assertThrows("languageWithTooManyParts", "tmdb");
    testing.assertThrows("languageWithBadRegion", "tmdb");
    testing.assertThrows("languageThatIsBlank", "tmdb");
}

func languageWithTooManyParts() {
    withLanguage(client("t"), "de-DE-x");
}

func languageWithBadRegion() {
    withLanguage(client("t"), "de-DEU");
}

func languageThatIsBlank() {
    withLanguage(client("t"), "  ");
}

func testWithRegionUppercasesAndAllowsUnset() {
    testing.assertEqual(withRegion(client("t"), "de").region, "DE");
    testing.assertEqual(withRegion(withRegion(client("t"), "DE"), "").region, "");
    testing.assertThrows("regionWithThreeLetters", "tmdb");
}

func regionWithThreeLetters() {
    withRegion(client("t"), "DEU");
}

func testWithUserTokenAndPredicates() {
    def c as Client init client("app");
    testing.assertTrue(hasBearer($c));
    testing.assertFalse(hasUser($c));
    def signedIn as Client init withUserToken($c, "  user  ");
    testing.assertTrue(hasUser($signedIn));
    testing.assertEqual($signedIn.userToken, "user");
    testing.assertEqual(activeToken($signedIn), "user");
    testing.assertEqual(activeToken($c), "app");
    testing.assertFalse(hasUser(withUserToken($signedIn, "")));
}

func testWithAdultAndVerbose() {
    testing.assertTrue(withAdult(client("t"), true).includeAdult);
    testing.assertTrue(isVerbose(setVerbose(client("t"), true)));
    testing.assertFalse(isVerbose(client("t")));
}

func testTimeoutRetriesAndBackoff() {
    testing.assertEqual(withTimeout(client("t"), 3000).timeoutMs, 3000);
    # 0 means "restore the default", not "no timeout"
    testing.assertEqual(withTimeout(client("t"), 0).timeoutMs, DEFAULT_TIMEOUT_MS);
    testing.assertEqual(withRetries(client("t"), 0).retries, 0);
    testing.assertEqual(withRetries(client("t"), 7).retries, 7);
    testing.assertEqual(withBackoff(client("t"), 0).backoffMs, DEFAULT_BACKOFF_MS);
    testing.assertEqual(withBackoff(client("t"), 2500).backoffMs, 2500);
    testing.assertThrows("negativeTimeout", "tmdb");
    testing.assertThrows("negativeRetries", "tmdb");
    testing.assertThrows("negativeBackoff", "tmdb");
}

func negativeTimeout() {
    withTimeout(client("t"), -1);
}

func negativeRetries() {
    withRetries(client("t"), -1);
}

func negativeBackoff() {
    withBackoff(client("t"), -1);
}

func testRequestTimeout() {
    testing.assertEqual(client("t").requestTimeoutMs, DEFAULT_REQUEST_TIMEOUT_MS);
    testing.assertEqual(withRequestTimeout(client("t"), 90000).requestTimeoutMs, 90000);
    testing.assertEqual(
        withRequestTimeout(client("t"), 0).requestTimeoutMs,
        DEFAULT_REQUEST_TIMEOUT_MS);
    testing.assertEqual(
        withRequestTimeout(client("t"), math.MAX_INT).requestTimeoutMs,
        math.MAX_INT);
    testing.assertEqual(
        withRequestTimeout(client("t"), 9223372036854).requestTimeoutMs,
        9223372036854);
    testing.assertThrows("negativeRequestTimeout", "tmdb");
    testing.assertThrows("requestTimeoutPastTheRange", "tmdb");
    # a field set by hand is checked before anything is sent
    testing.assertThrows("requestTimeoutSetByHand", "tmdb");
    testing.assertThrows("writeTimeoutSetByHand", "tmdb");
}

func negativeRequestTimeout() {
    withRequestTimeout(client("t"), -1);
}

func requestTimeoutPastTheRange() {
    withRequestTimeout(client("t"), 9223372036855);
}

func requestTimeoutSetByHand() {
    def c as Client init unsendableClient();
    $c.requestTimeoutMs = -5;
    try {
        call($c, "/3/x", {});
    } catch (e) {
        testing.assertContains($e.message, "request timeout");
        throw $e;
    }
}

func writeTimeoutSetByHand() {
    def c as Client init unsendableClient();
    $c.requestTimeoutMs = 9223372036855;
    try {
        callPost($c, "/4/x", json.map());
    } catch (e) {
        testing.assertContains($e.message, "request timeout");
        throw $e;
    }
}

func testRequestHeadersCarryTheActiveToken() {
    def headers as map of string to string init requestHeaders(client("app"));
    testing.assertEqual($headers["Accept"], "application/json");
    testing.assertEqual($headers["Authorization"], "Bearer app");
    testing.assertEqual(
        requestHeaders(withUserToken(client("app"), "user"))["Authorization"],
        "Bearer user");
    # a key-authenticated client sends no Authorization at all
    testing.assertFalse(maps.has(requestHeaders(clientFromApiKey("k")), "Authorization"));
}

func testRequestPolicyMirrorsTheClient() {
    def c as Client init withBackoff(withRetries(withTimeout(client("t"), 1234), 5), 999);
    def policy as http.Options init requestPolicy($c);
    testing.assertEqual($policy.timeoutMs, 1234);
    testing.assertEqual($policy.maxRetries, 5);
    testing.assertEqual($policy.backoffMs, 999);
    testing.assertEqual($policy.maxBytes, MAX_RESPONSE_BYTES);
    testing.assertEqual($policy.maxRedirects, 3);
}

func testRestClientIsBoundToTheApiHost() {
    def r as rest.Client init restClient(client("t"));
    testing.assertEqual($r.baseUrl, API_BASE);
    testing.assertEqual($r.headers["Authorization"], "Bearer t");
}

func testWithCredentialOnlyAddsTheLegacyKey() {
    testing.assertFalse(maps.has(withCredential(client("t"), {}), "api_key"));
    testing.assertEqual(withCredential(clientFromApiKey("k"), {})["api_key"], "k");
    # a bearer token wins; the key is not sent alongside it
    def both as Client init withUserToken(clientFromApiKey("k"), "user");
    testing.assertFalse(maps.has(withCredential($both, {}), "api_key"));
    # the caller's parameters survive
    testing.assertEqual(withCredential(clientFromApiKey("k"), {"page": "2"})["page"], "2");
}

func testWithCredentialDoesNotMutateTheCallersMap() {
    def params as map of string to string init {"page": "1"};
    withCredential(clientFromApiKey("k"), $params);
    testing.assertFalse(maps.has($params, "api_key"));
}

func testIsSecret() {
    testing.assertTrue(isSecret("api_key"));
    testing.assertTrue(isSecret("access_token"));
    testing.assertTrue(isSecret("request_token"));
    testing.assertTrue(isSecret("session_id"));
    testing.assertFalse(isSecret("page"));
    testing.assertFalse(isSecret("query"));
}

func testRequestLineRedactsCredentials() {
    def line as string init requestLine(
        "GET",
        API_BASE + "/3/movie/550",
        {"api_key": "supersecret", "language": "en-US"});
    testing.assertContains($line, "api_key=<redacted>");
    testing.assertContains($line, "language=en-US");
    testing.assertFalse(strings.contains($line, "supersecret"));
}

func testRequestLineWithoutParameters() {
    testing.assertEqual(
        requestLine("GET", API_BASE + "/3/configuration", {}),
        "GET " + API_BASE + "/3/configuration");
}

func testRequestLineFormEncodesValues() {
    testing.assertContains(
        requestLine("GET", API_BASE + "/3/search/movie", {"query": "blade runner"}),
        "query=blade+runner");
}

func testQueryString() {
    testing.assertEqual(queryString({}), "");
    testing.assertEqual(queryString({"page": "2"}), "?page=2");
}

func testLocaleAndPageParams() {
    def c as Client init withRegion(client("t"), "DE");
    testing.assertEqual(localeParams($c)["language"], DEFAULT_LANGUAGE);
    testing.assertEqual(pageParams($c, 3)["page"], "3");
    testing.assertEqual(regionParams($c, 1)["region"], "DE");
    # no region set means the parameter is omitted, not sent empty
    testing.assertFalse(maps.has(regionParams(client("t"), 1), "region"));
    # a client with no language sends none
    def bare as Client init client("t");
    $bare.language = "";
    testing.assertEqual(len(localeParams($bare)), 0);
}

func testEnsurePageBounds() {
    testing.assertEqual(ensurePage(1), 1);
    testing.assertEqual(ensurePage(MAX_PAGE), MAX_PAGE);
    testing.assertThrows("pageZero", "tmdb");
    testing.assertThrows("pageBeyondTheCeiling", "tmdb");
}

func pageZero() {
    ensurePage(0);
}

func pageBeyondTheCeiling() {
    ensurePage(MAX_PAGE + 1);
}

func testEnsureIdAndNumber() {
    testing.assertEqual(ensureId(550, "movie"), 550);
    testing.assertThrows("idZero", "tmdb");
    # season 0 is the specials, so a 0 is legal where an id is not
    testing.assertEqual(ensureNumber(0, "season"), 0);
    testing.assertThrows("negativeSeason", "tmdb");
}

func idZero() {
    ensureId(0, "movie");
}

func negativeSeason() {
    ensureNumber(-1, "season");
}

func testEnsureText() {
    testing.assertEqual(ensureText("  hi  ", "thing"), "hi");
    testing.assertThrows("blankText", "tmdb");
}

func blankText() {
    ensureText("\t\n ", "thing");
}

func testEnsurePathAcceptsRealPaths() {
    testing.assertEqual(ensurePath("/3/movie/550"), "/3/movie/550");
    testing.assertEqual(ensurePath("  /4/list/1/items  "), "/4/list/1/items");
}

func testEnsurePathRefusesUnsafePaths() {
    testing.assertThrows("blankPath", "tmdb");
    testing.assertThrows("pathWithoutLeadingSlash", "tmdb");
    testing.assertThrows("pathWithProtocolRelativeHost", "tmdb");
    testing.assertThrows("pathWithTraversal", "tmdb");
    testing.assertThrows("pathWithQuery", "tmdb");
    testing.assertThrows("pathWithFragment", "tmdb");
    testing.assertThrows("pathWithSpace", "tmdb");
    testing.assertThrows("pathWithAnEncodedSlash", "tmdb");
    testing.assertThrows("pathWithAnEncodedDot", "tmdb");
    testing.assertThrows("pathWithABackslash", "tmdb");
}

func pathWithAnEncodedSlash() {
    ensurePath("/3/review/x%2Faccount");
}

func pathWithAnEncodedDot() {
    ensurePath("/3/%2e%2E/4/account");
}

func pathWithABackslash() {
    ensurePath('/3/x\y');
}

func blankPath() {
    ensurePath("  ");
}

func pathWithoutLeadingSlash() {
    ensurePath("3/movie/550");
}

func pathWithProtocolRelativeHost() {
    ensurePath("//evil.example/3/movie/550");
}

func pathWithTraversal() {
    ensurePath("/3/../4/account");
}

func pathWithQuery() {
    ensurePath("/3/movie/550?api_key=leak");
}

func pathWithFragment() {
    ensurePath("/3/movie/550#x");
}

func pathWithSpace() {
    ensurePath("/3/movie/5 50");
}

func testCallRefusesAnUnsafePath() {
    testing.assertThrows("callWithTraversal", "tmdb");
}

func callWithTraversal() {
    call(client("t"), "/3/../4/account/x/lists", {});
}

func testIsCountryCode() {
    testing.assertTrue(isCountryCode("US"));
    testing.assertTrue(isCountryCode("de"));
    testing.assertFalse(isCountryCode("USA"));
    testing.assertFalse(isCountryCode("U"));
    testing.assertFalse(isCountryCode("U1"));
    testing.assertFalse(isCountryCode(""));
}

func testIsLanguageTag() {
    testing.assertTrue(isLanguageTag("en"));
    testing.assertTrue(isLanguageTag("en-US"));
    testing.assertTrue(isLanguageTag("cmn"));
    testing.assertFalse(isLanguageTag("e"));
    testing.assertFalse(isLanguageTag("engl"));
    testing.assertFalse(isLanguageTag("en-USA"));
    testing.assertFalse(isLanguageTag("en-US-x"));
}

func testIsLetterAndIsDigits() {
    testing.assertTrue(isLetter("a"));
    testing.assertTrue(isLetter("Z"));
    testing.assertFalse(isLetter("1"));
    testing.assertFalse(isLetter("-"));
    testing.assertTrue(isDigits("0"));
    testing.assertTrue(isDigits("1977"));
    testing.assertFalse(isDigits(""));
    testing.assertFalse(isDigits("19a7"));
}

func testMediaKindNames() {
    testing.assertEqual(mediaKindName(MediaKind.Movie), "movie");
    testing.assertEqual(mediaKindName(MediaKind.Show), "tv");
    testing.assertEqual(mediaKindName(MediaKind.Person), "person");
    testing.assertEqual(mediaKindName(MediaKind.Episode), "tv_episode");
    testing.assertEqual(mediaKindName(MediaKind.Season), "tv_season");
    testing.assertEqual(mediaKindName(MediaKind.Unknown), "");
}

func testParseMediaKind() {
    testing.assertTrue(parseMediaKind("movie") == MediaKind.Movie);
    testing.assertTrue(parseMediaKind("TV") == MediaKind.Show);
    testing.assertTrue(parseMediaKind("  person  ") == MediaKind.Person);
    testing.assertTrue(parseMediaKind("tv_episode") == MediaKind.Episode);
    testing.assertTrue(parseMediaKind("tv_season") == MediaKind.Season);
    # an unrecognized discriminator must not abort a page fold
    testing.assertTrue(parseMediaKind("podcast") == MediaKind.Unknown);
    testing.assertTrue(parseMediaKind("") == MediaKind.Unknown);
}

func testMediaKindRoundTrip() {
    for (def kind in ["movie", "tv", "person", "tv_episode", "tv_season"]) {
        testing.assertEqual(mediaKindName(parseMediaKind($kind)), $kind);
    }
}

func testYear() {
    testing.assertEqual(year("1999-10-15"), "1999");
    testing.assertEqual(year("  1977-05-25 "), "1977");
    # "" is what TMDB writes for an unknown date; it must not throw
    testing.assertEqual(year(""), "");
    testing.assertEqual(year("199"), "");
    testing.assertEqual(year("nope-10-15"), "");
}

func testBoolParamAndBoolToInt() {
    testing.assertEqual(boolParam(true), "true");
    testing.assertEqual(boolParam(false), "false");
    testing.assertEqual(boolToInt(true), 1);
    testing.assertEqual(boolToInt(false), 0);
}

func testTruthyWord() {
    for (def word in ["1", "true", "TRUE", " yes ", "on"]) {
        testing.assertTrue(truthyWord($word));
    }
    for (def word in ["0", "false", "no", "", "maybe"]) {
        testing.assertFalse(truthyWord($word));
    }
}

func testParseIntOrZero() {
    testing.assertEqual(parseIntOrZero(" 42 "), 42);
    testing.assertEqual(parseIntOrZero("nope"), 0);
    testing.assertEqual(parseIntOrZero(""), 0);
}

func testParseFloatOrZero() {
    testing.assertEqual(parseFloatOrZero(" 8.4 "), 8.4);
    testing.assertEqual(parseFloatOrZero("nope"), 0.0);
}

func testFloatToIntOrZero() {
    testing.assertEqual(floatToIntOrZero(8.9), 8);
    testing.assertEqual(floatToIntOrZero(-2.5), -2);
    # a JSON number wider than int64 answers 0 rather than aborting the fold
    testing.assertEqual(floatToIntOrZero(1.0e300), 0);
}

func testItemPointerAndPointerToken() {
    testing.assertEqual(itemPointer("/results", 3), "/results/3");
    testing.assertEqual(itemPointer("", 0), "/0");
    testing.assertEqual(pointerToken("US"), "US");
    testing.assertEqual(pointerToken("CA-QC"), "CA-QC");
    testing.assertEqual(pointerToken("a/b"), "a~1b");
    testing.assertEqual(pointerToken("a~b"), "a~0b");
}

func testNodeStringCoercions() {
    def doc as json.Value init json.decode('{
        "s": "text", "i": 42, "f": 1.5, "b": true, "n": null, "l": [1]
    }');
    testing.assertEqual(nodeString($doc, "/s"), "text");
    testing.assertEqual(nodeString($doc, "/i"), "42");
    testing.assertEqual(nodeString($doc, "/b"), "true");
    testing.assertEqual(nodeString($doc, "/n"), "");
    testing.assertEqual(nodeString($doc, "/l"), "");
    testing.assertEqual(nodeString($doc, "/missing"), "");
}

func testNodeIntCoercions() {
    def doc as json.Value init json.decode('{
        "i": 42, "f": 8.9, "s": "7", "bad": "x", "b": true, "n": null
    }');
    testing.assertEqual(nodeInt($doc, "/i"), 42);
    testing.assertEqual(nodeInt($doc, "/f"), 8);
    testing.assertEqual(nodeInt($doc, "/s"), 7);
    testing.assertEqual(nodeInt($doc, "/bad"), 0);
    testing.assertEqual(nodeInt($doc, "/b"), 1);
    testing.assertEqual(nodeInt($doc, "/n"), 0);
    testing.assertEqual(nodeInt($doc, "/missing"), 0);
}

func testNodeFloatCoercions() {
    def doc as json.Value init json.decode('{"f": 8.4, "i": 8, "s": "7.5", "bad": "x"}');
    testing.assertEqual(nodeFloat($doc, "/f"), 8.4);
    testing.assertEqual(nodeFloat($doc, "/i"), 8.0);
    testing.assertEqual(nodeFloat($doc, "/s"), 7.5);
    testing.assertEqual(nodeFloat($doc, "/bad"), 0.0);
    testing.assertEqual(nodeFloat($doc, "/missing"), 0.0);
}

func testNodeBoolAcceptsBothV3AndV4Spellings() {
    def doc as json.Value init json.decode('{
        "t": true, "f": false, "one": 1, "zero": 0, "s": "true", "n": null, "fl": 1.0
    }');
    testing.assertTrue(nodeBool($doc, "/t"));
    testing.assertFalse(nodeBool($doc, "/f"));
    # the v4 list endpoints write their flags as 1 / 0
    testing.assertTrue(nodeBool($doc, "/one"));
    testing.assertFalse(nodeBool($doc, "/zero"));
    testing.assertTrue(nodeBool($doc, "/s"));
    testing.assertTrue(nodeBool($doc, "/fl"));
    testing.assertFalse(nodeBool($doc, "/n"));
    testing.assertFalse(nodeBool($doc, "/missing"));
}

func testNodeLengthAndItem() {
    def doc as json.Value init json.decode('{"l": [{"id": 1}, {"id": 2}], "s": "x"}');
    testing.assertEqual(nodeLength($doc, "/l"), 2);
    testing.assertEqual(nodeLength($doc, "/s"), 0);
    testing.assertEqual(nodeLength($doc, "/missing"), 0);
    testing.assertEqual(nodeInt(nodeItem($doc, "/l", 1), "/id"), 2);
}

func testNodeStringAndIntLists() {
    def doc as json.Value init json.decode('{"names": ["a", "b"], "ids": [1, 2, 3]}');
    testing.assertEqual(nodeStringList($doc, "/names"), ["a", "b"]);
    testing.assertEqual(nodeIntList($doc, "/ids"), [1, 2, 3]);
    testing.assertEqual(nodeStringList($doc, "/missing"), []);
    testing.assertEqual(nodeIntList($doc, "/missing"), []);
}

func testNodeFieldList() {
    def doc as json.Value init json.decode('{"rows": [{"name": "a"}, {"name": "b"}]}');
    testing.assertEqual(nodeFieldList($doc, "/rows", "name"), ["a", "b"]);
}

func testNodeKeys() {
    def doc as json.Value init json.decode('{"results": {"US": 1, "CA-QC": 2}, "l": [1]}');
    testing.assertEqual(nodeKeys($doc, "/results"), ["US", "CA-QC"]);
    testing.assertEqual(nodeKeys($doc, "/l"), []);
    testing.assertEqual(nodeKeys($doc, "/missing"), []);
}

func testStatusMessagePrefersTmdbsOwnSentence() {
    testing.assertEqual(
        statusMessage('{"success": false, "status_code": 7, "status_message": "Invalid API key."}'),
        "Invalid API key.");
    testing.assertEqual(statusMessage("<html>gateway timeout</html>"), "");
    testing.assertEqual(statusMessage('{}'), "");
}

func testStatusHint() {
    testing.assertContains(statusHint(401), "token");
    testing.assertContains(statusHint(404), "no such resource");
    testing.assertContains(statusHint(429), "rate limited");
    testing.assertContains(statusHint(503), "retry later");
    testing.assertEqual(statusHint(418), "unexpected status");
}

func testFailureTextUsesTheBodyWhenThereIsOne() {
    def spoken as rest.Response init rest.Response{
        status: 401,
        headers: {},
        body: '{"status_code": 7, ' +
            '"status_message": "Invalid API key: You must be granted a valid key."}'
    };
    def said as string init failureText($spoken);
    testing.assertContains($said, "HTTP 401");
    testing.assertContains($said, "Invalid API key");
    def silent as rest.Response init rest.Response{status: 502, headers: {}, body: "<html>"};
    testing.assertContains(failureText($silent), "TMDB is having trouble");
}

func testDecodeCheckedPassesA2xxThrough() {
    def ok as rest.Response init rest.Response{status: 200, headers: {}, body: '{"id": 550}'};
    testing.assertEqual(nodeInt(decodeChecked($ok, "GET /3/movie/550"), "/id"), 550);
}

func testDecodeCheckedRefusesAnUnhappyStatus() {
    testing.assertThrows("decodeAnUnauthorizedReply", "tmdb");
    testing.assertThrows("decodeANonJsonReply", "tmdb");
}

func decodeAnUnauthorizedReply() {
    decodeChecked(
        rest.Response{status: 401, headers: {}, body: '{"status_message": "no"}'},
        "GET /3/movie/550");
}

func decodeANonJsonReply() {
    decodeChecked(rest.Response{status: 200, headers: {}, body: "not json"}, "GET /3/movie/550");
}

# A refusal is a TmdbError with the HTTP status and TMDB's status_code.
func testARefusalIsATmdbError() {
    try {
        decodeChecked(
            rest.Response{
                status: 401,
                headers: {},
                body: '{"success": false, "status_code": 7, "status_message": "Invalid API key."}'
            },
            "GET /3/movie/550");
        throw Error{kind: "missed", message: "decodeChecked did not throw"};
    } catch (e) {
        testing.assertEqual($e.kind, "tmdb");
        testing.assertEqual($e.status, 401);
        testing.assertEqual($e.statusCode, 7);
        testing.assertEqual($e.message, "GET /3/movie/550 failed: HTTP 401: Invalid API key.");
    }
    try {
        decodeChecked(rest.Response{status: 502, headers: {}, body: "<html></html>"}, "GET /3/x");
        throw Error{kind: "missed", message: "decodeChecked did not throw"};
    } catch (e) {
        testing.assertEqual($e.status, 502);
        testing.assertEqual($e.statusCode, 0);
    }
    try {
        rethrown("GET /3/x", "limit", "too big");
        throw Error{kind: "missed", message: "rethrown did not throw"};
    } catch (e) {
        testing.assertEqual($e.kind, "limit");
    }
    try {
        raiseError("local");
        throw Error{kind: "missed", message: "raiseError did not throw"};
    } catch (e) {
        testing.assertEqual($e.status, 0);
    }
}

# The transport's generic kinds pass on, the request in front of the message.
func testRethrownKeepsTheGenericKinds() {
    for (def kind in ["limit", "timeout", "closed", "cancelled"]) {
        try {
            rethrown("GET /3/x", $kind, "why");
            throw Error{kind: "missed", message: "rethrown did not throw"};
        } catch (e) {
            testing.assertEqual($e.kind, $kind);
            testing.assertEqual($e.message, "GET /3/x failed: why");
        }
    }
    testing.assertThrows("rethrowAnHttpError", "tmdb");
}

func rethrowAnHttpError() {
    rethrown("GET /3/x", "http", "malformed");
}

func testDecodeBodyKeepsTheNestingLimit() {
    testing.assertThrows("decodeADeepBody", "limit");
}

func decodeADeepBody() {
    decodeBody(strings.replicate("[", 20000) + strings.replicate("]", 20000), "GET /3/x");
}

# TMDB's text reaches a terminal or a log as one short line.
func testStatusMessageIsCleaned() {
    def said as string init statusMessage(json.encode(json.set(
        json.map(),
        "/status_message",
        "no\u001b[2J\r\nforged: line\u0085" + strings.replicate("ä", 300000))));
    testing.assertEqual($said[..22], "no [2J forged: line ää");
    testing.assertEqual(len($said), 303);
    testing.assertFalse(regex.matches('\p{Cc}', $said));
    # nothing but control characters is no message
    testing.assertEqual(statusMessage('{"status_message": "\u0007"}'), "");
}

func testDecodeBodyNamesTheRequest() {
    testing.assertThrows("decodeGarbage", "tmdb");
}

func decodeGarbage() {
    decodeBody("<!doctype html>", "GET " + API_BASE + "/3/movie/550");
}

func testRequireBearerAndRequireUser() {
    # a bearer client passes the first gate but not the second
    requireBearer(client("t"), "test");
    testing.assertThrows("requireBearerOnAKeyClient", "tmdb");
    testing.assertThrows("requireUserWithoutAUserToken", "tmdb");
    requireUser(withUserToken(client("t"), "u"), "test");
}

func requireBearerOnAKeyClient() {
    requireBearer(clientFromApiKey("k"), "accountLists");
}

func requireUserWithoutAUserToken() {
    requireUser(client("t"), "accountLists");
}

# A client whose bearer token holds a line break. `http` builds and checks the
# request before it opens a socket, so any verb run with this client fails
# locally with the method and URL it would have requested. That is how the
# verbs with nothing else to validate are tested offline.
func unsendableClient() {
    return client("t\nx");
}

# Run a verb on the unsendable client and hand back the error it raised.
func refusalOf(verb as func) {
    try {
        $verb(unsendableClient());
    } catch (e) {
        return $e;
    }
    return TmdbError{kind: "", message: "the request was not refused", status: 0, statusCode: 0};
}

# Assert that a verb asked for `request` (method and full URL) before it was
# stopped.
func assertRequested(verb as func, request as string) {
    def e as TmdbError init refusalOf($verb);
    testing.assertEqual($e.kind, "tmdb");
    testing.assertContains($e.message, $request + " failed: ");
}

func testUnsendableClientNeverReachesTheSocket() {
    def e as TmdbError init refusalOf(callLists);
    testing.assertContains($e.message, "control character");
}

func callLists(c as Client) {
    call($c, "/3/movie/550/lists", {"page": "1"});
}

func testCallVerbsSendTheMethodAndPathTheyName() {
    assertRequested(callLists, "GET " + API_BASE + "/3/movie/550/lists");
    assertRequested(callPostList, "POST " + API_BASE + "/4/list");
    assertRequested(callPutList, "PUT " + API_BASE + "/4/list/7");
    assertRequested(callDeleteItems, "DELETE " + API_BASE + "/4/list/7/items");
}

func callPostList(c as Client) {
    callPost($c, "/4/list", json.map());
}

func callPutList(c as Client) {
    callPut($c, "/4/list/7", json.map());
}

func callDeleteItems(c as Client) {
    callDelete($c, "/4/list/7/items", json.map());
}

func testBodyCallVerbsRefuseAnUnsafePath() {
    testing.assertThrows("callPostWithAQuery", "tmdb");
    testing.assertThrows("callPutWithoutASlash", "tmdb");
    testing.assertThrows("callDeleteToAnotherHost", "tmdb");
}

func callPostWithAQuery() {
    callPost(client("t"), "/4/list?api_key=x", json.map());
}

func callPutWithoutASlash() {
    callPut(client("t"), "4/list/7", json.map());
}

func callDeleteToAnotherHost() {
    callDelete(client("t"), "//evil.example/4/list/7", json.map());
}

# clientFromEnv reads six variables. Each test below sets all six and puts
# the previous values back; an unset variable comes back set to "", which
# getEnv reads the same way.
func tmdbEnv() {
    def saved as map of string to string init {};
    for (def name in [
        "TMDB_ACCESS_TOKEN",
        "TMDB_API_KEY",
        "TMDB_USER_TOKEN",
        "TMDB_LANGUAGE",
        "TMDB_REGION",
        "TMDB_VERBOSE"
    ]) {
        $saved[$name] = os.getEnv($name);
    }
    return $saved;
}

func restoreEnv(saved as map of string to string) {
    for (def name in $saved) {
        os.setEnv($name, $saved[$name]);
    }
}

func setTmdbEnv(token as string, key as string, user as string, lang as string, region as string) {
    os.setEnv("TMDB_ACCESS_TOKEN", $token);
    os.setEnv("TMDB_API_KEY", $key);
    os.setEnv("TMDB_USER_TOKEN", $user);
    os.setEnv("TMDB_LANGUAGE", $lang);
    os.setEnv("TMDB_REGION", $region);
    os.setEnv("TMDB_VERBOSE", "");
}

func testClientFromEnvPrefersTheAccessToken() {
    def saved as map of string to string init tmdbEnv();
    defer restoreEnv($saved);
    setTmdbEnv(" eyJ.app ", "k3y", " eyJ.user ", " de-DE ", "at");
    def c as Client init clientFromEnv();
    testing.assertEqual($c.token, "eyJ.app");
    testing.assertEqual($c.apiKey, "");
    testing.assertEqual($c.userToken, "eyJ.user");
    testing.assertEqual($c.language, "de-DE");
    testing.assertEqual($c.region, "AT");
    testing.assertFalse($c.verbose);
    testing.assertEqual($c.timeoutMs, DEFAULT_TIMEOUT_MS);
}

func testClientFromEnvFallsBackToTheApiKey() {
    def saved as map of string to string init tmdbEnv();
    defer restoreEnv($saved);
    setTmdbEnv("  ", "k3y", "", "", "");
    def c as Client init clientFromEnv();
    testing.assertEqual($c.token, "");
    testing.assertEqual($c.apiKey, "k3y");
    testing.assertFalse(hasBearer($c));
    # unset optional variables leave the defaults alone
    testing.assertEqual($c.userToken, "");
    testing.assertEqual($c.language, DEFAULT_LANGUAGE);
    testing.assertEqual($c.region, "");
}

func testClientFromEnvReadsTheVerboseFlag() {
    def saved as map of string to string init tmdbEnv();
    defer restoreEnv($saved);
    setTmdbEnv("t", "", "", "", "");
    for (def word in ["1", "true", "YES", " on "]) {
        os.setEnv("TMDB_VERBOSE", $word);
        testing.assertTrue(clientFromEnv().verbose);
    }
    for (def word in ["0", "false", "no", ""]) {
        os.setEnv("TMDB_VERBOSE", $word);
        testing.assertFalse(clientFromEnv().verbose);
    }
}

func testClientFromEnvRefusesAMissingOrBadSetting() {
    def saved as map of string to string init tmdbEnv();
    defer restoreEnv($saved);
    setTmdbEnv(" ", " ", "u", "", "");
    testing.assertThrows("clientFromEnvAsIs", "tmdb");
    setTmdbEnv("t", "", "", "english", "");
    testing.assertThrows("clientFromEnvAsIs", "tmdb");
    setTmdbEnv("t", "", "", "", "USA");
    testing.assertThrows("clientFromEnvAsIs", "tmdb");
}

func clientFromEnvAsIs() {
    clientFromEnv();
}

func testAnUnreachableServerIsANetError() {
    # a closed loopback port refuses the connection; the http module's
    # net.NetError comes through unchanged, its fields readable
    def r as rest.Client init rest.client("http://127.0.0.1:1");
    $r.options = requestPolicy(client("eyJhbGciOiJIUzI1NiJ9.token"));
    try {
        runGet($r, "/3/movie/550", {}, "http://127.0.0.1:1/3/movie/550", 60000, true);
        throw Error{kind: "missed", message: "runGet did not throw"};
    } catch (e) {
        testing.assertEqual($e.kind, "net");
        testing.assertEqual($e.reason, "refused");
        testing.assertEqual($e.op, "connect");
        testing.assertFalse($e.sent);
        testing.assertFalse($e.replied);
    }
}

/**
 * Send one GET to a loopback server that answers a canned reply.
 *
 * @param status {int} the status it answers
 * @param body {bytes} the body it answers
 * @return {rest.Response} the reply `runGet` read
 */
func getFrom(status as int, body as bytes) {
    def srv as httpd.Server init httpd.listen("127.0.0.1:0");
    def t as task of null init spawn {
        httpd.respond(httpd.accept($srv), $status, $body);
        return null;
    };
    def r as rest.Client init rest.client("http://" + httpd.address($srv));
    def reply as rest.Response;
    try {
        $reply = runGet($r, "/3/movie/550", {"page": "1"}, "http://x/3/movie/550", 60000, true);
    } catch (e) {
        task.wait($t);
        httpd.shutdown($srv);
        throw $e;
    }
    task.wait($t);
    httpd.shutdown($srv);
    return $reply;
}

# A refusal keeps its status whatever the encoding of its body.
func testRefusalsThatAreNotUtf8KeepTheirStatus() {
    def latin as bytes init encoding.encode("iso-8859-1", "für heute zu viel");
    def reply as rest.Response init getFrom(429, $latin);
    testing.assertEqual($reply.status, 429);
    testing.assertEqual($reply.body, "");
    testing.assertEqual(failureText($reply), "HTTP 429: the credential is being rate limited");
    try {
        getFrom(200, $latin);
        throw Error{kind: "missed", message: "a reply that is not UTF-8 passed"};
    } catch (e) {
        testing.assertEqual($e.kind, "tmdb");
        testing.assertContains($e.message, "the reply is not UTF-8");
    }
    testing.assertEqual(getFrom(200, encoding.encode("utf-8", "[1]")).body, "[1]");
}

# Numbers outside int64 follow the readers' rule: the digits as text, the
# nearest float, 0 as an int.
func testIntegersOutsideInt64() {
    def v as json.Value init json.decode('{"n": 18446744073709551615}');
    testing.assertEqual(nodeString($v, "/n"), "18446744073709551615");
    testing.assertEqual(nodeInt($v, "/n"), 0);
    testing.assertEqual(nodeFloat($v, "/n"), 18446744073709551615.0);
    testing.assertTrue(nodeBool($v, "/n"));
}

/**
 * A loopback server that answers one status after the other, the last one
 * from then on, until `stopAnswering`.
 *
 * @field srv {httpd.Server} the server
 * @field t {task of int} the task serving it; its result is the number of requests
 */
def struct Answering {
    srv as httpd.Server,
    t as task of int
};

/**
 * Start a server that answers statuses.
 *
 * @param statuses {list of int} the statuses, in order
 * @param retryAfter {string} the `Retry-After` header of each answer, "" for none
 * @return {Answering} the server
 */
func answering(statuses as list of int, retryAfter as string) {
    def srv as httpd.Server init httpd.listen("127.0.0.1:0");
    def t as task of int init spawn {
        def served as int init 0;
        while (true) {
            def req as httpd.Request;
            try {
                $req = httpd.accept($srv);
            } catch (e) {
                return $served;
            }
            if ($retryAfter != "") {
                httpd.setHeader($req, "Retry-After", $retryAfter);
            }
            def at as int init math.min($served, len($statuses) - 1);
            httpd.respond($req, $statuses[$at], '{}');
            $served = $served + 1;
        }
        return $served;
    };
    return Answering{srv: $srv, t: $t};
}

/**
 * Stop a server.
 *
 * @param a {Answering} the server
 * @return {int} how many requests it answered
 */
func stopAnswering(a as Answering) {
    httpd.shutdown($a.srv);
    return task.wait($a.t);
}

/**
 * A REST client of a server, with 2 retries 1 ms apart.
 *
 * @param a {Answering} the server
 * @return {rest.Client} the client
 */
func retryingClient(a as Answering) {
    def r as rest.Client init rest.client("http://" + httpd.address($a.srv));
    $r.options = requestPolicy(withBackoff(client("eyJ"), 1));
    return $r;
}

/**
 * Send a write to a server.
 *
 * @param a {Answering} the server
 * @param method {string} the HTTP method
 * @return {rest.Response} the reply
 */
func writeTo(a as Answering, method as string) {
    return exchangeRetrying(retryingClient($a), $method, "/4/list", {}, '{}', 60000, false);
}

/**
 * GET from a server.
 *
 * @param a {Answering} the server
 * @param repeatable {bool} whether a 5xx is retried
 * @return {rest.Response} the reply
 */
func getOf(a as Answering, repeatable as bool) {
    return runGet(retryingClient($a), "/3/x", {}, "http://x", 60000, $repeatable);
}

# A write that failed on a 5xx may have taken effect, so it is sent once.
func testWritesAreNotRetriedOnServerErrors() {
    for (def method in ["POST", "PUT", "DELETE"]) {
        def a as Answering init answering([502, 200], "");
        testing.assertEqual(writeTo($a, $method).status, 502);
        testing.assertEqual(stopAnswering($a), 1);
    }
}

func testGetIsRetriedOnServerErrors() {
    def a as Answering init answering([502, 503, 200], "");
    testing.assertEqual(getOf($a, true).status, 200);
    testing.assertEqual(stopAnswering($a), 3);
}

# TMDB did not process a request it answered with 429.
func testWritesAreRetriedWhenThrottled() {
    def a as Answering init answering([429, 429, 200], "0");
    testing.assertEqual(writeTo($a, "POST").status, 200);
    testing.assertEqual(stopAnswering($a), 3);
    # the budget runs out, and a 5xx after a 429 ends it
    $a = answering([429], "");
    testing.assertEqual(writeTo($a, "POST").status, 429);
    testing.assertEqual(stopAnswering($a), 3);
    $a = answering([429, 500, 200], "");
    testing.assertEqual(writeTo($a, "POST").status, 500);
    testing.assertEqual(stopAnswering($a), 2);
}

func testWriteDelay() {
    testing.assertEqual(retryDelayMs({}, 0, 500), 500);
    testing.assertEqual(retryDelayMs({}, 2, 500), 2000);
    testing.assertEqual(retryDelayMs({}, 60, 500), 30000);
    testing.assertEqual(retryDelayMs({"retry-after": "3"}, 0, 500), 3000);
    testing.assertEqual(retryDelayMs({"retry-after": "0"}, 0, 500), 500);
    testing.assertEqual(retryDelayMs({"retry-after": "99999999999999999999"}, 0, 500), 30000);
    testing.assertEqual(retryDelayMs({"retry-after": "soon"}, 0, 500), 500);
}

# A GET that writes (clearing a list) keeps to the rule of the writes.
func testAGetThatWritesIsNotRetriedOnServerErrors() {
    def a as Answering init answering([502, 200], "");
    testing.assertEqual(getOf($a, false).status, 502);
    testing.assertEqual(stopAnswering($a), 1);
    $a = answering([429, 200], "0");
    testing.assertEqual(getOf($a, false).status, 200);
    testing.assertEqual(stopAnswering($a), 2);
}

/**
 * GET from a server that sends one byte of its reply every 20 ms and never
 * ends it.
 *
 * @param idleMs {int} the idle timeout
 * @param deadlineMs {int} the whole-request deadline
 * @return {TmdbError} the kind and message of the failure
 */
func trickled(idleMs as int, deadlineMs as int) {
    def srv as net.Listener init net.listen("127.0.0.1:0");
    def t as task of null init spawn {
        def conn as net.Conn init net.accept($srv);
        try {
            net.writeBytes(
                $conn,
                encoding.encode("utf-8", "HTTP/1.1 200 OK\r\nContent-Length: 1000\r\n\r\n"));
            for (def i in 0..500) {
                net.writeBytes($conn, encoding.encode("utf-8", " "));
                time.sleep(time.fromMilliseconds(20));
            }
        } catch (e) {
            # the client gave up
            testing.assertContains(["net", "closed"], $e.kind);
        }
        net.close($conn);
        return null;
    };
    def r as rest.Client init rest.client("http://" + net.address($srv));
    $r.options = requestPolicy(withTimeout(client("eyJ"), $idleMs));
    def out as TmdbError;
    try {
        runGet($r, "/3/x", {}, "http://x/3/x", $deadlineMs, true);
    } catch (e) {
        $out.kind = $e.kind;
        $out.message = $e.message;
    }
    task.wait($t);
    net.close($srv);
    return $out;
}

func testATricklingReplyEndsAtTheDeadline() {
    def started as time.Time init time.now();
    def e as TmdbError init trickled(5000, 200);
    testing.assertEqual($e.kind, "timeout");
    testing.assertEqual($e.message, "GET http://x/3/x failed: no complete reply within 200 ms");
    # the socket is closed with it, or the server would write for 10 s
    testing.assertTrue(time.milliseconds(time.sub(time.now(), $started)) < 5000);
}

func testAnIdleTimeoutKeepsItsKind() {
    def e as TmdbError init trickled(5, 60000);
    testing.assertEqual($e.kind, "timeout");
    testing.assertContains($e.message, "GET http://x/3/x failed: ");
}

func testACancelledTaskKeepsItsKind() {
    def a as Answering init answering([429], "20");
    def r as rest.Client init retryingClient($a);
    def t as task of null init spawn {
        runGet($r, "/3/x", {}, "http://x", 60000, true);
        return null;
    };
    time.sleep(time.fromMilliseconds(100));
    task.cancel($t);
    try {
        task.wait($t);
        throw Error{kind: "missed", message: "the task was not cancelled"};
    } catch (e) {
        testing.assertEqual($e.kind, "cancelled");
    }
    testing.assertEqual(stopAnswering($a), 1);
}
