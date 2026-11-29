#!/usr/bin/swift
//
// hp-resolution.swift
//
// Lists and sets the display mode of the "Screen Sharing Virtual Display"
// that macOS creates on the remote Mac during a High Performance screen
// sharing session, and can watch for that display and apply a preferred
// mode every time a session starts.
//
// Usage:
//   hp-resolution list                      [--display ID]
//   hp-resolution set   WIDTHxHEIGHT [--hidpi|--1x] [--display ID]
//   hp-resolution watch WIDTHxHEIGHT [--hidpi|--1x]
//   hp-resolution ensure WIDTHxHEIGHT [--hidpi|--1x]   (one pass of watch)
//
// WIDTHxHEIGHT is the logical size ("looks like"). Without --hidpi or --1x
// the HiDPI variant is preferred when it exists, otherwise the 1x one.
// Without --display, `list` and `set` act on every Screen Sharing virtual
// display, falling back to the main display when none is online.
//
// Run directly with `swift hp-resolution.swift ...`, or compile once with
// `swiftc -O -o hp-resolution hp-resolution.swift` (install.sh does this).

import CoreGraphics
import Foundation

// The virtual display reports synthetic IDs: vendor "aapl", model 0x1234.
let virtualVendor: UInt32 = 0x6161_706C
let virtualModel: UInt32 = 0x1234

enum Scale { case any, hidpi, oneX }

struct Options {
    var command = ""
    var width = 0
    var height = 0
    var scale = Scale.any
    var display: CGDirectDisplayID?
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("hp-resolution: \(message)\n".utf8))
    exit(1)
}

func log(_ message: String) {
    let stamp = ISO8601DateFormatter().string(from: Date())
    print("\(stamp) \(message)")
    fflush(stdout)
}

func usage() -> Never {
    print("""
    usage: hp-resolution list [--display ID]
           hp-resolution set WIDTHxHEIGHT [--hidpi|--1x] [--display ID]
           hp-resolution watch WIDTHxHEIGHT [--hidpi|--1x]
           hp-resolution ensure WIDTHxHEIGHT [--hidpi|--1x]
    """)
    exit(2)
}

func parse(_ args: [String]) -> Options {
    var opts = Options()
    var rest = args.makeIterator()
    guard let command = rest.next() else { usage() }
    opts.command = command
    while let arg = rest.next() {
        switch arg {
        case "--hidpi": opts.scale = .hidpi
        case "--1x": opts.scale = .oneX
        case "--display":
            guard let value = rest.next(), let id = UInt32(value) else { fail("--display needs a numeric display ID") }
            opts.display = id
        case "-h", "--help": usage()
        default:
            let parts = arg.lowercased().split(separator: "x")
            guard parts.count == 2, let w = Int(parts[0]), let h = Int(parts[1]) else { fail("unexpected argument '\(arg)'") }
            opts.width = w
            opts.height = h
        }
    }
    if opts.command != "list" && opts.width == 0 { fail("\(opts.command) needs a size such as 2880x1620") }
    return opts
}

func onlineDisplays() -> [CGDirectDisplayID] {
    var count: UInt32 = 0
    CGGetOnlineDisplayList(0, nil, &count)
    var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
    CGGetOnlineDisplayList(count, &ids, &count)
    return Array(ids.prefix(Int(count)))
}

func isVirtual(_ id: CGDirectDisplayID) -> Bool {
    CGDisplayVendorNumber(id) == virtualVendor && CGDisplayModelNumber(id) == virtualModel && CGDisplayIsBuiltin(id) == 0
}

func targets(_ opts: Options) -> [CGDirectDisplayID] {
    if let id = opts.display { return [id] }
    let virtual = onlineDisplays().filter(isVirtual)
    return virtual.isEmpty ? [CGMainDisplayID()] : virtual
}

func modes(_ id: CGDirectDisplayID) -> [CGDisplayMode] {
    let options = [kCGDisplayShowDuplicateLowResolutionModes as String: true] as CFDictionary
    return (CGDisplayCopyAllDisplayModes(id, options) as? [CGDisplayMode]) ?? []
}

func isHiDPI(_ mode: CGDisplayMode) -> Bool { mode.pixelWidth > mode.width }

func describe(_ mode: CGDisplayMode) -> String {
    let tag = isHiDPI(mode) ? "HiDPI" : "1x"
    return "\(mode.width)x\(mode.height) \(tag) (pixels \(mode.pixelWidth)x\(mode.pixelHeight)) @\(Int(mode.refreshRate))Hz"
}

func findMode(_ id: CGDirectDisplayID, _ opts: Options) -> CGDisplayMode? {
    let matches = modes(id).filter { mode in
        guard mode.isUsableForDesktopGUI(), mode.width == opts.width, mode.height == opts.height else { return false }
        switch opts.scale {
        case .any: return true
        case .hidpi: return isHiDPI(mode)
        case .oneX: return !isHiDPI(mode)
        }
    }
    // Prefer HiDPI, then the highest refresh rate.
    return matches.max { a, b in
        (isHiDPI(a) ? 1 : 0, a.refreshRate) < (isHiDPI(b) ? 1 : 0, b.refreshRate)
    }
}

@discardableResult
func apply(_ id: CGDirectDisplayID, _ opts: Options) -> Bool {
    guard let mode = findMode(id, opts) else {
        log("display \(id): no usable \(opts.width)x\(opts.height) mode, run `hp-resolution list` to see the options")
        return false
    }
    if let current = CGDisplayCopyDisplayMode(id), current.ioDisplayModeID == mode.ioDisplayModeID {
        log("display \(id): already \(describe(mode))")
        return true
    }
    var config: CGDisplayConfigRef?
    guard CGBeginDisplayConfiguration(&config) == .success, let config else {
        log("display \(id): could not begin display configuration")
        return false
    }
    CGConfigureDisplayWithDisplayMode(config, id, mode, nil)
    let result = CGCompleteDisplayConfiguration(config, .permanently)
    if result == .success {
        log("display \(id): set to \(describe(mode))")
        return true
    }
    log("display \(id): setting \(describe(mode)) failed with CGError \(result.rawValue)")
    return false
}

func list(_ opts: Options) {
    for id in targets(opts) {
        let kind = isVirtual(id) ? "Screen Sharing virtual display" : "display"
        let current = CGDisplayCopyDisplayMode(id)
        print("\(kind) \(id), current: \(current.map(describe) ?? "unknown")")
        var seen = Set<String>()
        for mode in modes(id) where mode.isUsableForDesktopGUI() {
            let line = describe(mode)
            if seen.insert(line).inserted {
                let marker = mode.ioDisplayModeID == current?.ioDisplayModeID ? "*" : " "
                print(" \(marker) \(line)")
            }
        }
    }
}

// A long-running process keeps the display list it saw at startup: after a
// Screen Sharing reconnect it neither sees the new virtual display nor gets
// reconfiguration callbacks. So `watch` never touches CoreGraphics itself and
// instead runs a short-lived `ensure` every couple of seconds, each with a
// fresh view of the displays. `ensure` remembers per display ID, in a small
// state file, whether that display has been switched, so each session is
// switched once and a mode picked by hand later in the session is left alone.

let pollInterval: UInt32 = 2
let maxAttempts = 5
let stateURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Caches/hp-resolution.state")

// State lines are "<display id> <attempts> <done 0|1>".
struct DisplayState: Equatable { var attempts = 0; var done = false }

func loadState() -> [CGDirectDisplayID: DisplayState] {
    guard let text = try? String(contentsOf: stateURL, encoding: .utf8) else { return [:] }
    var state: [CGDirectDisplayID: DisplayState] = [:]
    for line in text.split(separator: "\n") {
        let f = line.split(separator: " ")
        guard f.count == 3, let id = UInt32(f[0]), let n = Int(f[1]) else { continue }
        state[id] = DisplayState(attempts: n, done: f[2] == "1")
    }
    return state
}

func saveState(_ state: [CGDirectDisplayID: DisplayState]) {
    let text = state.map { "\($0.key) \($0.value.attempts) \($0.value.done ? 1 : 0)\n" }.joined()
    try? text.write(to: stateURL, atomically: true, encoding: .utf8)
}

func matches(_ id: CGDirectDisplayID, _ opts: Options) -> Bool {
    guard let mode = CGDisplayCopyDisplayMode(id), let wanted = findMode(id, opts) else { return false }
    return mode.ioDisplayModeID == wanted.ioDisplayModeID
}

func ensure(_ opts: Options) {
    let virtual = Set(onlineDisplays().filter(isVirtual))
    let old = loadState()
    // Forget displays that went away, so their IDs start fresh if reused.
    var state = old.filter { virtual.contains($0.key) }
    for id in virtual.sorted() {
        var s = state[id] ?? DisplayState()
        defer { state[id] = s }
        if s.done || s.attempts >= maxAttempts { continue }
        if state[id] == nil {
            // First sighting: give Screen Sharing one poll to finish its setup.
            log("display \(id): new Screen Sharing virtual display")
            continue
        }
        if matches(id, opts) { s.done = true; continue }
        s.attempts += 1
        guard apply(id, opts) else { continue }
        sleep(1)
        if matches(id, opts) {
            s.done = true
        } else {
            log("display \(id): mode was reset after switching, will retry (attempt \(s.attempts) of \(maxAttempts))")
        }
    }
    if state != old { saveState(state) }
}

func watch(_ opts: Options) -> Never {
    guard let me = Bundle.main.executablePath else { fail("cannot find my own executable") }
    var args = ["ensure", "\(opts.width)x\(opts.height)"]
    if opts.scale == .hidpi { args.append("--hidpi") }
    if opts.scale == .oneX { args.append("--1x") }
    log("watching for Screen Sharing virtual displays, preferred mode \(opts.width)x\(opts.height)")
    while true {
        let child = Process()
        child.executableURL = URL(fileURLWithPath: me)
        child.arguments = args
        do {
            try child.run()
            child.waitUntilExit()
        } catch {
            log("could not run ensure: \(error)")
        }
        sleep(pollInterval)
    }
}

let opts = parse(Array(CommandLine.arguments.dropFirst()))
switch opts.command {
case "list": list(opts)
case "set":
    let ok = targets(opts).map { apply($0, opts) }.allSatisfy { $0 }
    exit(ok ? 0 : 1)
case "ensure": ensure(opts)
case "watch": watch(opts)
default: usage()
}
