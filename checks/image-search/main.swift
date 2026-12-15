import Foundation

typealias Provider = ChatModsImageSearchProvider
func reply(_ url: String, _ id: String = "12+3&z") -> Data {
    try! JSONSerialization.data(withJSONObject: ["blocks": [["params": ["originalImageUrl": url, "cbirId": id]]]])
}
let host = "https://avatars.mds.yandex.net/get-imgs/a+b?x=3&y=abc%20def"
let endpoints: [(Provider, String)] = [(.google, "lens.google.com"), (.bing, "www.bing.com"), (.tineye, "tineye.com"), (.yandex, "yandex.com")]
for (provider, domain) in endpoints {
    let result = provider.resultsURL(for: reply(host))!
    precondition(result.scheme == "https" && result.host == domain)
    let query = URLComponents(url: result, resolvingAgainstBaseURL: false)!.queryItems!
    let original = query.first(where: { $0.name == (provider == .bing ? "q" : "url") })!.value
    precondition(original == (provider == .bing ? "imgurl:" + host : host))
    precondition(!result.absoluteString.contains("+"))
    if provider == .yandex { precondition(query.first(where: { $0.name == "cbir_id" })?.value == "12+3&z") }
    for invalid in ["", "http://yandex.com/x", "file:///x", "https://yandex.com.example.org/x", "https://exampleyandex.net/x", "https://yandex.com@invalid.com/x", "https://name@yandex.com/x", "https://yandex.com:8080/a"] {
        precondition(provider.resultsURL(for: reply(invalid)) == nil)
    }
    precondition(provider.resultsURL(for: reply(host, "")) == nil)
    precondition(provider.resultsURL(for: Data("{}".utf8)) == nil)
    precondition(provider.resultsURL(for: Data(repeating: 1, count: Provider.maximumResponseSize + 1)) == nil)
}
precondition(Provider.uploadURL?.host == "yandex.com")
let jpeg = Data([255, 216, 0, 0, 255, 217])
let body = Provider.uploadBody(jpeg: jpeg, boundary: "safe-boundary")!
precondition(body.range(of: jpeg) != nil)
precondition(body.starts(with: Data("--safe-boundary\r\n".utf8)))
precondition(body.suffix(21) == Data("\r\n--safe-boundary--\r\n".utf8))
precondition(Provider.uploadBody(jpeg: jpeg, boundary: "\r\n") == nil)
precondition(Provider.uploadBody(jpeg: Data(), boundary: "test") == nil)
precondition(Provider.uploadBody(jpeg: Data(repeating: 1, count: Provider.maximumJPEGSize + 1), boundary: "test") == nil)
print("Image search provider, routing and response checks passed")

let request = ChatModsImageSearchUpload.request(jpeg: jpeg)!
precondition(request.httpShouldHandleCookies == false && request.httpMethod == "POST")
precondition(request.value(forHTTPHeaderField: "Cookie") == nil)
precondition(request.value(forHTTPHeaderField: "Authorization") == nil)
precondition(request.value(forHTTPHeaderField: "Content-Type")?.hasPrefix("multipart/form-data; boundary=") == true)
precondition(request.httpBody?.range(of: jpeg) != nil)
precondition(ChatModsImageSearchUpload.request(jpeg: Data()) == nil)
print("Image search upload request checks passed")
