//
//  AnsiScreen.swift
//  AppForClaude
//
//  A pragmatic VT100/xterm screen emulator.
//
//  Parses raw bytes from a PTY (including ANSI escape sequences) into a
//  mutable screen model and renders it as an NSAttributedString with colors,
//  bold/italic/underline, and cursor/scroll handling. Supports the alternate
//  screen buffer used by full-screen apps (vim, less, htop).
//

import Foundation
import AppKit

// MARK: - Colors

/// A terminal color: the default fg/bg, an index into the 256-color palette,
/// or a truecolor RGB value.
enum TerminalColor: Equatable {
    case `default`
    case palette(Int)
    case rgb(Int, Int, Int)
}

/// The standard xterm 256-color palette as RGB triples (0–255).
enum TerminalPalette {
    static let colors: [(Int, Int, Int)] = {
        var palette: [(Int, Int, Int)] = []

        // 16 base colors (index 0–15).
        let base: [(Int, Int, Int)] = [
            (0, 0, 0), (205, 0, 0), (0, 205, 0), (205, 205, 0),
            (0, 0, 238), (205, 0, 205), (0, 205, 205), (229, 229, 229),
            (127, 127, 127), (255, 0, 0), (0, 255, 0), (255, 255, 0),
            (92, 92, 255), (255, 0, 255), (0, 255, 255), (255, 255, 255)
        ]
        palette.append(contentsOf: base)

        // 6×6×6 color cube (index 16–231).
        let levels = [0, 95, 135, 175, 215, 255]
        for r in levels {
            for g in levels {
                for b in levels {
                    palette.append((r, g, b))
                }
            }
        }

        // 24-step grayscale ramp (index 232–255).
        for i in 0..<24 {
            let v = 8 + i * 10
            palette.append((v, v, v))
        }

        return palette
    }()
}

// MARK: - Attributes

/// The SGR text attributes applied to a cell.
struct TerminalCellAttributes: Equatable {
    var fg: TerminalColor = .default
    var bg: TerminalColor = .default
    var bold = false
    var dim = false
    var italic = false
    var underline = false
    var strikethrough = false
    var inverse = false
    var hidden = false

    static let `default` = TerminalCellAttributes()
}

/// A single character cell on the screen.
struct TerminalCell: Equatable {
    var character: Character
    var attributes: TerminalCellAttributes
}

// MARK: - Screen

/// Owns the terminal state (rows of cells, cursor, scroll region) and parses
/// escape sequences fed to it as raw bytes.
final class TerminalScreen {

    /// Hard cap on a row's width to avoid pathological runaway output
    /// creating giant attributed strings.
    private let maxColumns = 240

    /// Maximum number of scrolled-off lines kept above the visible screen.
    var maxScrollback = 2000

    // Visible buffer + scrollback + alternate screen.
    private(set) var rows: [[TerminalCell]] = [[]]
    private var scrollback: [[TerminalCell]] = []
    private var alternate: [[TerminalCell]]?

    // Cursor position.
    private(set) var currentRow = 0
    private(set) var currentCol = 0
    private var savedRow = 0
    private var savedCol = 0
    private var savedAttrs = TerminalCellAttributes.default

    // Scroll region (DECSTBM).
    private var scrollTop = 0
    private var scrollBottom = -1   // -1 means "bottom of screen"

    private var attrs = TerminalCellAttributes.default
    private var autowrap = true
    private var cursorVisible = true

    // Parser state.
    private enum ParseState { case normal, escape, csi, osc }
    private var state: ParseState = .normal
    private var csiBuffer = ""
    private var oscBuffer = ""
    private var pendingBytes = Data()

    /// The index of the bottom scrollable row.
    private var bottomRow: Int {
        scrollBottom >= 0 ? min(scrollBottom, rows.count - 1) : rows.count - 1
    }

    // MARK: - Input

    /// Feed raw bytes from the PTY into the screen. Multibyte UTF-8 sequences
    /// split across writes are buffered and reassembled.
    func process(_ data: Data) {
        pendingBytes.append(data)
        drain()
    }

    /// Convenience: feed a String (encoded as UTF-8).
    func process(_ text: String) {
        process(Data(text.utf8))
    }

    /// Reset the screen (also used for RIS).
    func clearAll() {
        rows = [[]]
        scrollback.removeAll()
        alternate = nil
        currentRow = 0
        currentCol = 0
        scrollTop = 0
        scrollBottom = -1
        attrs = .default
        autowrap = true
        cursorVisible = true
        state = .normal
        csiBuffer = ""
        oscBuffer = ""
        pendingBytes = Data()
    }

    private func drain() {
        while true {
            if let text = String(data: pendingBytes, encoding: .utf8) {
                pendingBytes = Data()
                processText(text)
                break
            } else if pendingBytes.count > 8 {
                // Unrecoverable bytes — drop one and retry.
                pendingBytes.removeFirst()
            } else {
                break
            }
        }
    }

    private func processText(_ text: String) {
        for scalar in text.unicodeScalars {
            handle(scalar)
        }
    }

    // MARK: - Character handling

    private func handle(_ scalar: UnicodeScalar) {
        let value = scalar.value

        // OSC (operating system command) — consume until BEL or ESC \.
        if state == .osc {
            if value == 0x07 {
                endOSC()
            } else if value == 0x1B {
                state = .normal
            } else {
                oscBuffer.append(Character(scalar))
            }
            return
        }

        // CSI — collect until the final byte (0x40–0x7E).
        if state == .csi {
            if (0x40...0x7E).contains(value) {
                csiBuffer.append(Character(scalar))
                finalizeCSI()
            } else if (0x20...0x3F).contains(value) {
                csiBuffer.append(Character(scalar))
            } else {
                state = .normal
            }
            return
        }

        // ESC — dispatch single-byte escapes or enter CSI/OSC.
        if state == .escape {
            state = .normal
            switch value {
            case 0x5B: state = .csi; csiBuffer = ""                    // ESC [
            case 0x5D: state = .osc; oscBuffer = ""                    // ESC ]
            case 0x50, 0x5E, 0x5F:                                     // DCS / PM / APC
                state = .osc; oscBuffer = ""
            case 0x37: saveCursor()                                    // DECSC
            case 0x38: restoreCursor()                                 // DECRC
            case 0x63: clearAll()                                      // RIS
            case 0x44, 0x45: lineFeed(); currentCol = 0                // IND / NEL
            case 0x4D: reverseIndex()                                  // RI
            default:
                break
            }
            return
        }

        // Normal state.
        if value == 0x1B {
            state = .escape
        } else if (0x00...0x1F).contains(value) || value == 0x7F {
            handleControl(scalar)
        } else if (0x90...0x9F).contains(value) {
            // C1 controls.
            switch value {
            case 0x9B: state = .csi; csiBuffer = ""
            case 0x9D: state = .osc; oscBuffer = ""
            default: state = .normal
            }
        } else {
            writeCell(TerminalCell(character: Character(scalar), attributes: attrs))
            advance()
        }
    }

    private func handleControl(_ scalar: UnicodeScalar) {
        switch scalar.value {
        case 0x07: break                                          // BEL
        case 0x08: if currentCol > 0 { currentCol -= 1 }          // BS
        case 0x09: currentCol = (currentCol / 8 + 1) * 8          // TAB
        case 0x0A, 0x0B, 0x0C: lineFeed()                         // LF / VT / FF
        case 0x0D: currentCol = 0                                 // CR
        default:
            break
        }
    }

    private func endOSC() {
        state = .normal
        oscBuffer = ""
    }

    // MARK: - Cell writing

    private func blankCell() -> TerminalCell {
        TerminalCell(character: " ", attributes: .default)
    }

    private func blankRow() -> [TerminalCell] { [] }

    private func ensureCursorRow() {
        if currentRow >= rows.count {
            rows.append(blankRow())
        }
    }

    private func writeCell(_ cell: TerminalCell) {
        ensureCursorRow()
        var row = rows[currentRow]
        if currentCol >= row.count {
            row.append(contentsOf: repeatElement(blankCell(), count: currentCol - row.count + 1))
        }
        row[currentCol] = cell
        rows[currentRow] = row
    }

    private func advance() {
        currentCol += 1
        if currentCol >= maxColumns {
            if autowrap {
                currentCol = 0
                lineFeed()
            } else {
                currentCol = maxColumns - 1
            }
        }
    }

    // MARK: - Line feed & scrolling

    private func lineFeed() {
        if currentRow == bottomRow {
            scrollUp()
        } else {
            currentRow += 1
        }
    }

    private func reverseIndex() {
        if currentRow == scrollTop {
            scrollDown()
        } else if currentRow > 0 {
            currentRow -= 1
        }
    }

    private func scrollUp(count: Int = 1) {
        let top = scrollTop
        let bottom = bottomRow
        guard bottom > top else { return }
        for _ in 0..<count {
            let removed = rows.remove(at: top)
            if top == 0 {
                addToScrollback(removed)
            }
            rows.insert(blankRow(), at: bottom)
        }
    }

    private func scrollDown(count: Int = 1) {
        let top = scrollTop
        let bottom = bottomRow
        guard bottom > top else { return }
        for _ in 0..<count {
            rows.remove(at: bottom)
            rows.insert(blankRow(), at: top)
        }
    }

    private func addToScrollback(_ row: [TerminalCell]) {
        scrollback.append(row)
        if scrollback.count > maxScrollback {
            scrollback.removeFirst(scrollback.count - maxScrollback)
        }
    }

    // MARK: - Cursor movement

    private func clampColumn(_ v: Int) -> Int {
        min(max(v, 0), maxColumns - 1)
    }

    private func cursorUp(_ n: Int) {
        currentRow = max(scrollTop, currentRow - max(n, 1))
    }

    private func cursorDown(_ n: Int) {
        currentRow = min(bottomRow, currentRow + max(n, 1))
    }

    private func cursorForward(_ n: Int) {
        currentCol = clampColumn(currentCol + max(n, 1))
    }

    private func cursorBack(_ n: Int) {
        currentCol = max(0, currentCol - max(n, 1))
    }

    private func cursorNextLine(_ n: Int) {
        cursorDown(n)
        currentCol = 0
    }

    private func cursorPrevLine(_ n: Int) {
        cursorUp(n)
        currentCol = 0
    }

    private func setColumn(_ n: Int) {
        currentCol = clampColumn(n - 1)
    }

    private func setRow(_ n: Int) {
        currentRow = min(max(scrollTop, n - 1), bottomRow)
    }

    private func cursorHome(_ r: Int, _ c: Int) {
        currentRow = min(max(scrollTop, r - 1), bottomRow)
        currentCol = clampColumn(c - 1)
    }

    private func saveCursor() {
        savedRow = currentRow
        savedCol = currentCol
        savedAttrs = attrs
    }

    private func restoreCursor() {
        currentRow = min(savedRow, bottomRow)
        currentCol = clampColumn(savedCol)
        attrs = savedAttrs
    }

    // MARK: - Erase

    private func eraseLine(_ mode: Int) {
        ensureCursorRow()
        var row = rows[currentRow]
        switch mode {
        case 0: // to end of line
            if currentCol < row.count {
                row.removeSubrange(currentCol..<row.count)
            }
        case 1: // to start of line
            if currentCol < row.count {
                row.replaceSubrange(0..<currentCol, with: repeatElement(blankCell(), count: currentCol))
            }
        default: // whole line
            row = blankRow()
        }
        rows[currentRow] = row
    }

    private func eraseDisplay(_ mode: Int) {
        switch mode {
        case 0: // cursor to end of screen
            eraseLine(0)
            if currentRow + 1 < rows.count {
                rows.replaceSubrange((currentRow + 1)..<rows.count, with: repeatElement(blankRow(), count: rows.count - currentRow - 1))
            }
        case 1: // start of screen to cursor
            if currentRow > 0 {
                rows.replaceSubrange(0..<currentRow, with: repeatElement(blankRow(), count: currentRow))
            }
            eraseLine(1)
        case 2: // whole screen
            rows = Array(repeating: blankRow(), count: max(rows.count, 1))
            currentRow = 0
            currentCol = 0
        case 3: // clear scrollback
            scrollback.removeAll()
        default:
            break
        }
    }

    // MARK: - Insert / delete

    private func insertLines(_ n: Int) {
        let top = currentRow
        let bottom = bottomRow
        guard n > 0, top <= bottom else { return }
        ensureCursorRow()
        for _ in 0..<min(n, bottom - top + 1) {
            rows.remove(at: bottom)
            rows.insert(blankRow(), at: top)
        }
    }

    private func deleteLines(_ n: Int) {
        let top = currentRow
        let bottom = bottomRow
        guard n > 0, top <= bottom else { return }
        ensureCursorRow()
        for _ in 0..<min(n, bottom - top + 1) {
            rows.remove(at: top)
            rows.insert(blankRow(), at: bottom)
        }
    }

    private func insertChars(_ n: Int) {
        guard n > 0 else { return }
        ensureCursorRow()
        var row = rows[currentRow]
        guard currentCol < row.count else { return }
        let count = min(n, row.count - currentCol)
        row.insert(contentsOf: repeatElement(blankCell(), count: count), at: currentCol)
        if row.count > maxColumns {
            row.removeLast(row.count - maxColumns)
        }
        rows[currentRow] = row
    }

    private func deleteChars(_ n: Int) {
        guard n > 0 else { return }
        ensureCursorRow()
        var row = rows[currentRow]
        if currentCol < row.count {
            let count = min(n, row.count - currentCol)
            row.removeSubrange(currentCol..<(currentCol + count))
            row.append(contentsOf: repeatElement(blankCell(), count: count))
        }
        rows[currentRow] = row
    }

    // MARK: - Scroll region & modes

    private func setScrollRegion(_ top: Int?, _ bottom: Int?) {
        scrollTop = top.map { max(0, min($0 - 1, rows.count - 1)) } ?? 0
        if let bottom {
            scrollBottom = min(max(bottom - 1, scrollTop), rows.count - 1)
        } else {
            scrollBottom = rows.count - 1
        }
        currentRow = 0
        currentCol = 0
    }

    private func setMode(on: Bool, params: [Int]) {
        for param in params {
            switch param {
            case 7: autowrap = on                                        // DECAWM
            case 25: cursorVisible = on                                  // DECTCEM
            case 1047, 1049:
                if on {
                    if param == 1049 { saveCursor() }
                    activateAlternate()
                } else {
                    deactivateAlternate()
                    if param == 1049 { restoreCursor() }
                }
            case 1048:
                if on { saveCursor() } else { restoreCursor() }
            default:
                break
            }
        }
    }

    private func activateAlternate() {
        if alternate == nil {
            alternate = rows
            rows = [[]]
            currentRow = 0
            currentCol = 0
        }
    }

    private func deactivateAlternate() {
        if let alt = alternate {
            rows = alt
            alternate = nil
            currentRow = 0
            currentCol = 0
        }
    }

    // MARK: - CSI parsing

    private func finalizeCSI() {
        let buffer = csiBuffer
        state = .normal
        csiBuffer = ""

        guard let final = buffer.last else { return }
        var body = String(buffer.dropLast())
        if body.hasPrefix("?") || body.hasPrefix(">") || body.hasPrefix("=") {
            body = String(body.dropFirst())
        }
        let params = parseParams(body)
        let p1 = params.count > 0 ? params[0] : 1
        let p2 = params.count > 1 ? params[1] : 1

        switch final {
        case "A": cursorUp(p1)
        case "B": cursorDown(p1)
        case "C": cursorForward(p1)
        case "D": cursorBack(p1)
        case "E": cursorNextLine(p1)
        case "F": cursorPrevLine(p1)
        case "G": setColumn(p1)
        case "H", "f": cursorHome(p1, p2)
        case "J": eraseDisplay(p1)
        case "K": eraseLine(p1)
        case "L": insertLines(p1)
        case "M": deleteLines(p1)
        case "P": deleteChars(p1)
        case "@": insertChars(p1)
        case "S": scrollUp(count: max(p1, 1))
        case "T": scrollDown(count: max(p1, 1))
        case "d": setRow(p1)
        case "m": setSGR(params)
        case "r":
            if params.count == 0 {
                setScrollRegion(nil, nil)
            } else if params.count == 1 {
                setScrollRegion(p1, nil)
            } else {
                setScrollRegion(p1, p2)
            }
        case "h": setMode(on: true, params: params.isEmpty ? [1] : params)
        case "l": setMode(on: false, params: params.isEmpty ? [1] : params)
        default:
            break
        }
    }

    private func parseParams(_ body: String) -> [Int] {
        guard !body.isEmpty else { return [] }
        return body.split(separator: ";").map { Int($0) ?? 0 }
    }

    // MARK: - SGR

    private func setSGR(_ params: [Int]) {
        if params.isEmpty {
            attrs = .default
            return
        }
        var i = 0
        while i < params.count {
            let code = params[i]
            switch code {
            case 0: attrs = .default
            case 1: attrs.bold = true
            case 2: attrs.dim = true
            case 3: attrs.italic = true
            case 4: attrs.underline = true
            case 5, 6: break                                    // blink
            case 7: attrs.inverse = true
            case 8: attrs.hidden = true
            case 9: attrs.strikethrough = true
            case 21: attrs.underline = true                     // double underline
            case 22: attrs.bold = false; attrs.dim = false
            case 23: attrs.italic = false
            case 24: attrs.underline = false
            case 27: attrs.inverse = false
            case 28: attrs.hidden = false
            case 29: attrs.strikethrough = false
            case 30...37: attrs.fg = .palette(code - 30)
            case 38, 48:
                if i + 1 < params.count {
                    let mode = params[i + 1]
                    if mode == 5, i + 2 < params.count {
                        let n = params[i + 2]
                        if code == 38 { attrs.fg = .palette(n) } else { attrs.bg = .palette(n) }
                        i += 2
                    } else if mode == 2, i + 4 < params.count {
                        let r = params[i + 2], g = params[i + 3], b = params[i + 4]
                        if code == 38 { attrs.fg = .rgb(r, g, b) } else { attrs.bg = .rgb(r, g, b) }
                        i += 4
                    }
                }
            case 39: attrs.fg = .default
            case 40...47: attrs.bg = .palette(code - 40)
            case 49: attrs.bg = .default
            case 90...97: attrs.fg = .palette(code - 90 + 8)
            case 100...107: attrs.bg = .palette(code - 100 + 8)
            default:
                break
            }
            i += 1
        }
    }

    // MARK: - Rendering

    /// Renders scrollback + visible screen as an attributed string.
    func renderAttributedString() -> NSAttributedString {
        let result = NSMutableAttributedString()
        let all = scrollback + rows
        for (index, row) in all.enumerated() {
            if index > 0 {
                result.append(NSAttributedString(string: "\n"))
            }
            appendRow(row, to: result)
        }
        return result
    }

    /// Plain-text rendering (used for change detection).
    func renderPlain() -> String {
        let all = scrollback + rows
        return all.map { row in
            String(row.map { $0.character })
        }.joined(separator: "\n")
    }

    private func appendRow(_ row: [TerminalCell], to result: NSMutableAttributedString) {
        // Trim trailing default-attribute spaces so lines don't force a
        // horizontal scrollbar, but keep styled padding intact.
        var lastIndex = -1
        for (i, cell) in row.enumerated() {
            if cell.character != " " || cell.attributes != .default {
                lastIndex = i
            }
        }

        var runText = ""
        var runAttrs = TerminalCellAttributes.default

        func flush() {
            guard !runText.isEmpty else { return }
            var displayText = runText
            if runAttrs.hidden {
                displayText = String(repeating: " ", count: runText.count)
            }
            result.append(NSAttributedString(string: displayText, attributes: runAttrs.attributedStringAttributes()))
            runText = ""
        }

        for (i, cell) in row.enumerated() {
            if i > lastIndex { break }
            if cell.attributes != runAttrs {
                flush()
                runAttrs = cell.attributes
            }
            runText.append(cell.character)
        }
        flush()
    }
}

// MARK: - Attributes → NSAttributedString

extension TerminalCellAttributes {

    func attributedStringAttributes() -> [NSAttributedString.Key: Any] {
        var result: [NSAttributedString.Key: Any] = [:]

        // Font (monospace, weight + italic traits).
        var font = NSFont.monospacedSystemFont(ofSize: 13, weight: bold ? .bold : .regular)
        if italic {
            font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
        }
        result[.font] = font

        // Colors.
        if let fg = resolvedForegroundColor() {
            var color = fg
            if dim { color = fg.withAlphaComponent(0.55) }
            result[.foregroundColor] = color
        }
        if let bg = resolvedBackgroundColor() {
            result[.backgroundColor] = bg
        }

        if underline {
            result[.underlineStyle] = NSUnderlineStyle.single.rawValue
        }
        if strikethrough {
            result[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
        }

        return result
    }

    private func resolvedForegroundColor() -> NSColor? {
        let effective = inverse ? bg : fg
        if effective == .default {
            return inverse ? NSColor.textBackgroundColor : nil
        }
        var color = resolve(effective)
        if bold, case .palette(let index) = effective, index < 8 {
            color = resolve(.palette(index + 8))
        }
        return color
    }

    private func resolvedBackgroundColor() -> NSColor? {
        let effective = inverse ? fg : bg
        if effective == .default {
            return inverse ? NSColor.labelColor : nil
        }
        return resolve(effective)
    }

    private func resolve(_ color: TerminalColor) -> NSColor? {
        switch color {
        case .default:
            return nil
        case .palette(let index):
            guard index < TerminalPalette.colors.count else { return nil }
            let (r, g, b) = TerminalPalette.colors[index]
            return NSColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
        case .rgb(let r, let g, let b):
            return NSColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
        }
    }
}
