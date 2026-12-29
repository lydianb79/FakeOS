// Writes the .DS_Store that gives the DMG window its size, background and icon positions.
// Usage: swift dmg/layout.swift <mounted volume>   (expects .background/background.tiff on it)
//
// Writing the file directly, instead of scripting Finder, needs no Automation permission, opens
// no windows and gives the same result every time. The format is a "buddy allocator" file holding
// a B-tree of (file name, code, value) records; ours are few enough to fit in one leaf node.
import CoreServices
import Foundation

struct Failure: Error, CustomStringConvertible { let description: String }

// Keep the sizes and positions in step with background.swift.
let titleBar = 32
let window = (x: 200, y: 300, width: 660, height: 440 + titleBar)
let positions = [("Applications", 480, 205), ("FakeOS.app", 180, 205)]

let volume = URL(fileURLWithPath: CommandLine.arguments[1])
let background = volume.appendingPathComponent(".background/background.tiff")

func be32(_ v: Int) -> Data { withUnsafeBytes(of: UInt32(v).bigEndian) { Data($0) } }
func plist(_ d: [String: Any]) throws -> Data {
    try PropertyListSerialization.data(fromPropertyList: d, format: .binary, options: 0)
}

/// Finder stores the background as a classic alias record. The calls that make one are still in
/// CoreServices but hidden from Swift, so look them up by name.
func aliasRecord(for url: URL) throws -> Data {
    typealias MakeRef = @convention(c) (UnsafePointer<CChar>, UnsafeMutableRawPointer, UnsafeMutableRawPointer?) -> Int32
    typealias NewAlias = @convention(c) (UnsafeRawPointer?, UnsafeRawPointer, UnsafeMutablePointer<UnsafeMutablePointer<UnsafeMutableRawPointer?>?>) -> Int16
    typealias AliasSize = @convention(c) (UnsafeMutablePointer<UnsafeMutableRawPointer?>) -> Int
    let lib = dlopen("/System/Library/Frameworks/CoreServices.framework/CoreServices", RTLD_NOW)
    guard let a = dlsym(lib, "FSPathMakeRef"), let b = dlsym(lib, "FSNewAlias"), let c = dlsym(lib, "GetAliasSize")
    else { throw Failure(description: "alias functions are missing from CoreServices") }
    var ref = [UInt8](repeating: 0, count: 80)   // FSRef
    var handle: UnsafeMutablePointer<UnsafeMutableRawPointer?>?
    guard unsafeBitCast(a, to: MakeRef.self)(url.path, &ref, nil) == 0,
          unsafeBitCast(b, to: NewAlias.self)(nil, ref, &handle) == 0,
          let h = handle, let bytes = h.pointee
    else { throw Failure(description: "could not make an alias to \(url.path)") }
    return Data(bytes: bytes, count: unsafeBitCast(c, to: AliasSize.self)(h))
}

// MARK: Records

func record(_ name: String, _ code: String, _ type: String, _ value: Data) -> Data {
    let utf16 = name.utf16.flatMap { [UInt8($0 >> 8), UInt8($0 & 0xff)] }
    return be32(name.utf16.count) + Data(utf16) + Data(code.utf8) + Data(type.utf8) + value
}
func blob(_ d: Data) -> Data { be32(d.count) + d }

let windowState = try plist([
    "WindowBounds": "{{\(window.x), \(window.y)}, {\(window.width), \(window.height)}}",
    "ShowSidebar": false, "ContainerShowSidebar": false, "ShowToolbar": false, "ShowStatusBar": false,
    "ShowPathbar": false, "ShowTabView": false, "PreviewPaneVisibility": false, "SidebarWidth": 180,
])
let iconView = try plist([
    "viewOptionsVersion": 1, "arrangeBy": "none", "iconSize": 128.0, "textSize": 13.0, "labelOnBottom": true,
    "showIconPreview": true, "showItemInfo": false, "gridSpacing": 100.0, "gridOffsetX": 0.0, "gridOffsetY": 0.0,
    "scrollPositionX": 0.0, "scrollPositionY": 0.0,
    "backgroundColorRed": 1.0, "backgroundColorGreen": 1.0, "backgroundColorBlue": 1.0,
    "backgroundType": 2, "backgroundImageAlias": try aliasRecord(for: background),
])
// Records must be sorted by name, then code.
var records = [
    record(".", "bwsp", "blob", blob(windowState)),
    record(".", "icvl", "type", Data("icnv".utf8)),
    record(".", "icvp", "blob", blob(iconView)),
    record(".", "pBBk", "blob", blob(try background.bookmarkData())),
    record(".", "vSrn", "long", be32(1)),
]
for (name, x, y) in positions {
    records.append(record(name, "Iloc", "blob", blob(be32(x) + be32(y) + Data([255, 255, 255, 255, 255, 255, 0, 0]))))
}

// MARK: File

func padded(_ d: Data, to size: Int) throws -> Data {
    guard d.count <= size else { throw Failure(description: "layout data is too large: \(d.count) > \(size)") }
    return d + Data(count: size - d.count)
}
// Fixed map: header at 0 (32 bytes), tree info at 32 (32), allocator at 2048 (2048), leaf at 4096 (4096).
let header = Data("Bud1".utf8) + be32(2048) + be32(2048) + be32(2048) + Data(count: 16)
let treeInfo = be32(2) + be32(0) + be32(records.count) + be32(1) + be32(4096)   // root is block 2, one level
let leaf = be32(0) + be32(records.count) + records.reduce(Data(), +)
var allocator = be32(3) + be32(0)
for address in [2048 | 11, 32 | 5, 4096 | 12] { allocator += be32(address) }     // offset | log2(size)
allocator += Data(count: (256 - 3) * 4)
allocator += be32(1) + Data([4]) + Data("DSDB".utf8) + be32(1)                    // the tree info is block 1
for power in 0..<32 {   // free space: one block of each size the map above leaves unused
    let isFree = (6...30).contains(power) && power != 11 && power != 12
    allocator += isFree ? be32(1) + be32(1 << power) : be32(0)
}
var file = be32(1)
file += try padded(header, to: 32) + padded(treeInfo, to: 2048 - 32)
file += try padded(allocator, to: 2048) + padded(leaf, to: 4096)
try file.write(to: volume.appendingPathComponent(".DS_Store"))
