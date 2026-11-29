import Darwin

enum HostNetworkAddress {
    static func localIPv4() -> String? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let head else { return nil }
        defer { freeifaddrs(head) }
        var cursor: UnsafeMutablePointer<ifaddrs>? = head
        var candidates: [(String, String)] = []
        while let entry = cursor {
            cursor = entry.pointee.ifa_next
            let item = entry.pointee
            guard let socket = item.ifa_addr, socket.pointee.sa_family == UInt8(AF_INET),
                  item.ifa_flags & UInt32(IFF_UP | IFF_RUNNING) == UInt32(IFF_UP | IFF_RUNNING),
                  item.ifa_flags & UInt32(IFF_LOOPBACK) == 0 else { continue }
            let name = String(cString: item.ifa_name)
            guard name.hasPrefix("en") else { continue }
            var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(socket, socklen_t(socket.pointee.sa_len), &buffer,
                              socklen_t(buffer.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let address = String(cString: buffer)
            guard !address.hasPrefix("169.254."), address != "0.0.0.0" else { continue }
            candidates.append((name, address))
        }
        return candidates.sorted { $0.0 == $1.0 ? $0.1 < $1.1 : $0.0 < $1.0 }.first?.1
    }
}
