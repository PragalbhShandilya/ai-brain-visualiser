import Foundation
@main struct ProbeRedirectTest {
    static func main() {
        guard CommandLine.arguments.count==2,let expected=URL(string:CommandLine.arguments[1]) else {fatalError("URL missing")}
        let configuration=URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest=1;configuration.timeoutIntervalForResource=2
        configuration.urlCache=nil;configuration.httpCookieStorage=nil;configuration.httpShouldSetCookies=false
        configuration.connectionProxyDictionary=[:]
        let delegate=NoWidgetRedirects()
        let session=URLSession(configuration:configuration,delegate:delegate,delegateQueue:nil)
        let finished=DispatchSemaphore(value:0)
        session.dataTask(with:expected){data,response,error in
            guard error==nil,let http=response as? HTTPURLResponse,http.statusCode==302,http.url==expected else {
                fatalError("redirect unexpectedly followed or wrong response")
            }
            print("PASS: startup-style ephemeral probe refuses local redirect")
            finished.signal()
        }.resume()
        guard finished.wait(timeout:.now()+5) == .success else{fatalError("probe timeout")}
        session.invalidateAndCancel()
    }
}
