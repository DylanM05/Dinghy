import DockerCore
import Foundation
import Testing

@Test func credentialsDecodeLegacyFixture() throws {
    let data = Data(#"{"apiKey":"fixture-key","customHeaders":{"Example":"fixture-value"}}"#.utf8)
    let credentials = try JSONDecoder().decode(ServerCredentials.self, from: data)
    #expect(credentials.apiKey == "fixture-key")
    #expect(credentials.customHeaders == ["Example": "fixture-value"])
    #expect(credentials.password == nil)
    #expect(try JSONDecoder().decode(ServerCredentials.self, from: JSONEncoder().encode(credentials)) == credentials)
}

@Test func emptyCredentialsHaveDefaults() {
    #expect(ServerCredentials.empty == ServerCredentials())
    #expect(ServerCredentials.empty.customHeaders.isEmpty)
}

@Test func preservesCredentialRevisionAndAllSecretFields() throws {
    let data = Data(#"""
    {
      "revision":"C95B564D-58AB-4B67-B03A-387CD7FE046A",
      "apiKey":"key","apiSecret":"secret","username":"user","password":"password",
      "totpSecret":"otp","jwtToken":"token","customHeaders":{"X-Example":"value"},
      "tugtainerPassword":"update"
    }
    """#.utf8)
    let credentials = try JSONDecoder().decode(ServerCredentials.self, from: data)
    let encoded = try JSONEncoder().encode(credentials)
    let actual = try JSONSerialization.jsonObject(with: encoded) as? NSDictionary
    #expect(actual == (try JSONSerialization.jsonObject(with: data) as? NSDictionary))
}

@Test func credentialDiagnosticsHideValues() {
    let credentials = ServerCredentials(password: "fixture-password", customHeaders: ["X-Example": "fixture-header"])
    #expect(String(describing: credentials) == "ServerCredentials(redacted)")
    #expect(String(reflecting: credentials) == "ServerCredentials(redacted)")
    var output = ""
    dump(credentials, to: &output)
    #expect(!output.contains("fixture"))
}
