@testable import DockerCore
import Foundation
import Testing

private func checkIsolation(_ config: URLSessionConfiguration) {
    #expect(!config.waitsForConnectivity)
    #expect(!config.httpShouldSetCookies)
    #expect(config.httpCookieStorage == nil)
    #expect(config.urlCache == nil)
    #expect(config.urlCredentialStorage == nil)
    #expect(config.requestCachePolicy == .reloadIgnoringLocalCacheData)
}

@Test func eachServerGetsFreshSessionSettings() {
    let first = URLSessionConfiguration.isolated()
    let second = URLSessionConfiguration.isolated(timeout: 12)
    #expect(first !== second)
    #expect(first.timeoutIntervalForRequest == 15)
    #expect(second.timeoutIntervalForRequest == 12)
    checkIsolation(first)
}

@Test func isolationPreservesCustomTimeoutAndLeavesTemplateUnchanged() {
    let template = URLSessionConfiguration.default
    template.timeoutIntervalForRequest = 7.5
    template.waitsForConnectivity = true
    template.httpShouldSetCookies = true
    template.requestCachePolicy = .returnCacheDataElseLoad

    let result = URLSessionConfiguration.isolated(copying: template, timeout: 12)
    checkIsolation(result)
    #expect(result !== template)
    #expect(result.timeoutIntervalForRequest == 7.5)
    #expect(template.waitsForConnectivity)
    #expect(template.httpShouldSetCookies)
    #expect(template.requestCachePolicy == .returnCacheDataElseLoad)
}

@Test func platformDefaultTimeoutYieldsToRequestedTimeout() {
    let template = URLSessionConfiguration.ephemeral
    let original = template.timeoutIntervalForRequest
    let result = URLSessionConfiguration.isolated(copying: template, timeout: 23)
    #expect(result.timeoutIntervalForRequest == 23)
    #expect(template.timeoutIntervalForRequest == original)
}
