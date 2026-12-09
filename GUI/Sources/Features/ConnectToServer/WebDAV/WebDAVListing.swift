import FileModelKit
import Foundation

// MARK: - WebDAVListing
final class WebDAVListing: NSObject, XMLParserDelegate {
    private struct Properties {
        var status = ""
        var isDirectory = false
        var size: Int64 = 0
        var modified: Date?
    }

    private let directory: URL
    private var stack: [String] = []
    private var text = ""
    private var href = ""
    private var pending = Properties()
    private var successful: Properties?
    private var isMultistatus = false
    private var sawDirectory = false
    private var items: [String: RemoteFileItem] = [:]
    private let dateFormatter = DateFormatter()

    // MARK: - Initialize listing parser
    init(directory: URL) {
        self.directory = directory
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
    }

    // MARK: - Decode a depth-one listing
    func parse(_ data: Data) throws -> [RemoteFileItem] {
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        parser.delegate = self
        guard parser.parse(), isMultistatus, sawDirectory else { throw RemoteProviderError.listingFailed }
        return Array(items.values)
    }

    // MARK: - Start element
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        let element = namespaceURI == "DAV:" ? name : ""
        stack.append(element)
        text = ""
        switch stack {
            case ["multistatus"]: isMultistatus = true
            case ["multistatus", "response"]:
                href = ""
                successful = nil
            case ["multistatus", "response", "propstat"]: pending = Properties()
            case ["multistatus", "response", "propstat", "prop", "resourcetype", "collection"]: pending.isDirectory = true
            default: break
        }
    }

    // MARK: - Read element text
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    // MARK: - Finish element
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch stack {
            case ["multistatus", "response", "href"]: href = value
            case ["multistatus", "response", "propstat", "status"]: pending.status = value
            case ["multistatus", "response", "propstat", "prop", "getcontentlength"]: pending.size = Int64(value) ?? 0
            case ["multistatus", "response", "propstat", "prop", "getlastmodified"]: pending.modified = dateFormatter.date(from: value)
            case ["multistatus", "response", "propstat"]:
                if pending.status.split(separator: " ").dropFirst().first == "200" {
                    if let previous = successful {
                        pending.isDirectory = pending.isDirectory || previous.isDirectory
                        pending.size = max(pending.size, previous.size)
                        pending.modified = pending.modified ?? previous.modified
                    }
                    successful = pending
                }
            case ["multistatus", "response"]: appendResponse()
            default: break
        }
        stack.removeLast()
        text = ""
    }

    // MARK: - Accept only the requested collection and its direct children
    private func appendResponse() {
        guard let properties = successful, !href.isEmpty,
              let resolved = URL(string: href, relativeTo: directory)?.absoluteURL,
              resolved.scheme == directory.scheme, resolved.host?.lowercased() == directory.host?.lowercased(),
              (resolved.port ?? 443) == (directory.port ?? 443), resolved.user == nil,
              let components = URLComponents(url: resolved, resolvingAgainstBaseURL: true),
              components.query == nil, components.fragment == nil else { return }
        let parent = directory.path(percentEncoded: true).split(separator: "/").compactMap { $0.removingPercentEncoding }
        let encodedChild = components.percentEncodedPath.split(separator: "/")
        let child = encodedChild.compactMap { $0.removingPercentEncoding }
        guard child.count == encodedChild.count, child.allSatisfy({ !$0.contains("/") && !$0.contains("\0") && $0 != "." && $0 != ".." }) else { return }
        if child == parent {
            sawDirectory = properties.isDirectory
            return
        }
        guard child.count == parent.count + 1, child.starts(with: parent), let name = child.last else { return }
        let path = "/" + child.joined(separator: "/")
        items[path] = RemoteFileItem(name: name, path: path, isDirectory: properties.isDirectory,
                                     size: properties.size, modified: properties.modified, permissions: nil)
    }
}
