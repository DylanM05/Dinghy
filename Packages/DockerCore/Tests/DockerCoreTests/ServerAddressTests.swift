import DockerCore
import Testing

@Test(arguments: [
    "https://NAS.local.:65535", "http://localhost:2375", "https://nas.example.com:9443/proxy/docker/",
    "http://192.168.1.10", "http://[::1]:8080/api", "https://[2001:db8::1]/proxy%2Fdocker"
]) func acceptsServerAddresses(_ input: String) throws {
    let address = try #require(ServerAddress("  \(input)\n"))
    #expect(address.url.absoluteString == input)
}

@Test(arguments: [
    "", "localhost:2375", "ftp://host", "http:///path", "http://", "http://user@host",
    "http://user:pass@host", "http://host?", "http://host#", "http://host/path?query=1",
    "http://host/path#fragment", "http://host:", "http://host:0", "http://host:65536",
    "http://host:-1", "http://host:abc", "http://host:80:90", "http://[::1",
    "http://[not-ipv6]", "http://::1", "http://999.1.1.1", "http://bad host",
    "http://host:99999999999999999999999", "http://[::1]:", "http://host..local",
    "http://%41.test", "http://127.1", "http://-bad.example", "http://host/path%ZZ", "http://host/path with space"
]) func rejectsInvalidServerAddresses(_ input: String) {
    #expect(ServerAddress(input) == nil)
}
