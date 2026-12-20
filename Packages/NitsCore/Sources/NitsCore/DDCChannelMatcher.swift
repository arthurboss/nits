import Foundation

/// Identity fields used to pair a physical DDC channel with a CoreGraphics display.
public struct DDCChannelIdentity: Hashable, Sendable {
    public var vendor: UInt32
    public var model: UInt32
    public var serial: UInt32
    public var serialString: String?
    public var location: String?

    public init(
        vendor: UInt32,
        model: UInt32,
        serial: UInt32,
        serialString: String? = nil,
        location: String? = nil
    ) {
        self.vendor = vendor
        self.model = model
        self.serial = serial
        self.serialString = serialString
        self.location = location
    }

    public var normalizedSerialString: String? {
        guard let value = serialString?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty,
              value != "0"
        else { return nil }
        return value.uppercased()
    }
}

/// Pairs DDC channels (IORegistry traversal order) with external displays.
/// Every display gets at most one channel index, and every channel is used at
/// most once. Unmatched leftovers fall back to traversal order, which is only
/// safe when the counts line up.
public enum DDCChannelMatcher {
    public static func match(
        channels: [DDCChannelIdentity?],
        displays: [DDCChannelIdentity]
    ) -> [Int?] {
        var result = [Int?](repeating: nil, count: displays.count)
        var usedChannels = Set<Int>()

        for (displayIndex, display) in displays.enumerated() {
            var match: Int?
            if let location = display.location, !location.isEmpty {
                match = channels.indices.first { index in
                    !usedChannels.contains(index) && channels[index]?.location == location
                }
            }
            if match == nil, let serial = display.normalizedSerialString {
                match = channels.indices.first { index in
                    !usedChannels.contains(index) && channels[index]?.normalizedSerialString == serial
                }
            }
            if match == nil {
                match = channels.indices.first { index in
                    guard !usedChannels.contains(index),
                          let channel = channels[index],
                          channel.serial != 0,
                          display.serial != 0
                    else { return false }
                    return channel.vendor == display.vendor
                        && channel.model == display.model
                        && channel.serial == display.serial
                }
            }
            if match == nil {
                match = channels.indices.first { index in
                    guard !usedChannels.contains(index), let channel = channels[index] else { return false }
                    return channel.vendor == display.vendor && channel.model == display.model
                }
            }

            if let channelIndex = match {
                result[displayIndex] = channelIndex
                usedChannels.insert(channelIndex)
            }
        }

        let leftoverDisplays = result.indices.filter { result[$0] == nil }
        let leftoverChannels = channels.indices.filter { !usedChannels.contains($0) }
        for (offset, displayIndex) in leftoverDisplays.enumerated() where offset < leftoverChannels.count {
            result[displayIndex] = leftoverChannels[offset]
        }
        return result
    }
}
