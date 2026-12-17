/// Dimensions sent to the Windows virtual-display driver.
struct VirtualDisplaySpec: Equatable {
    var width: Int = 1920
    var height: Int = 1080
    var hz: Int = 60

    /// 超级屏 supports 720p through 8K (long side 1280–7680, short side 720–4320), 60–240 Hz.
    static let minLongSide = 1280
    static let maxLongSide = 7680
    static let minShortSide = 720
    static let maxShortSide = 4320
    static let minHz = 60
    static let maxHz = 240

    /// Match the host's validation in either orientation.
    var isValid: Bool {
        (Self.minLongSide...Self.maxLongSide).contains(max(width, height)) &&
            (Self.minShortSide...Self.maxShortSide).contains(min(width, height)) &&
            (Self.minHz...Self.maxHz).contains(hz)
    }

    /// The driver uses even dimensions; do not swap or landscape-lock the user's custom size.
    var evenDimensions: Self { Self(width: width & ~1, height: height & ~1, hz: hz) }

    /// Match upstream's follow-controller size: native landscape dimensions, bounded by the driver.
    static func followingController(width: Int, height: Int, hz: Int) -> Self {
        let long = max(width, height)
        let short = min(width, height)
        let refresh = min(max(hz, Self.minHz), Self.maxHz)
        guard long >= 640, short >= 480 else { return Self(hz: refresh) }
        return Self(
            width: min(max(long, Self.minLongSide), Self.maxLongSide),
            height: min(max(short, Self.minShortSide), Self.maxShortSide),
            hz: refresh
        ).evenDimensions
    }
}
