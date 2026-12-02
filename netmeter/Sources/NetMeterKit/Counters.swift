import Darwin
import NetMeterCore

/// The byte counters the kernel keeps for each interface. Reads no traffic and needs no permission.
func readCounters() -> [String: Counter] {
    var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
    var size = 0
    guard sysctl(&mib, 6, nil, &size, nil, 0) == 0, size > 0 else { return [:] }
    size += size / 4                                     // the list may grow between the two calls
    var buffer = [UInt8](repeating: 0, count: size)
    guard sysctl(&mib, 6, &buffer, &size, nil, 0) == 0 else { return [:] }
    var out: [String: Counter] = [:]
    buffer.withUnsafeBytes { raw in
        var at = 0
        while at + MemoryLayout<if_msghdr>.size <= size {
            let head = raw.loadUnaligned(fromByteOffset: at, as: if_msghdr.self)
            guard head.ifm_msglen > 0 else { break }
            if Int32(head.ifm_type) == RTM_IFINFO2, at + MemoryLayout<if_msghdr2>.size <= size {
                let m = raw.loadUnaligned(fromByteOffset: at, as: if_msghdr2.self)
                var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                if if_indextoname(UInt32(m.ifm_index), &name) != nil {
                    let n = String(cString: name)
                    if Traffic.counts(n) { out[n] = Counter(down: m.ifm_data.ifi_ibytes, up: m.ifm_data.ifi_obytes) }
                }
            }
            at += Int(head.ifm_msglen)
        }
    }
    return out
}
