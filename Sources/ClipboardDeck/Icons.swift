import SwiftUI

/// Minimal SVG path-data parser (M, L, H, V, C, A, Z and relative forms),
/// used to draw Clipboard Deck's own 16 × 16 symbolic icons.
enum SVGPath {
    private enum Token {
        case command(Character)
        case number(CGFloat)
    }

    static func parse(_ data: String) -> Path {
        let tokens = tokenize(data)
        var path = Path()
        var index = 0
        var command: Character = "M"
        var current = CGPoint.zero
        var start = CGPoint.zero

        func nextNumber() -> CGFloat {
            guard index < tokens.count, case let .number(value) = tokens[index] else {
                return 0
            }
            index += 1
            return value
        }

        while index < tokens.count {
            if case let .command(character) = tokens[index] {
                command = character
                index += 1
                if character == "Z" || character == "z" {
                    path.closeSubpath()
                    current = start
                    continue
                }
            } else if command == "Z" || command == "z" {
                index += 1
                continue
            }

            let relative = command.isLowercase
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                relative ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
            }

            switch command {
            case "M", "m":
                let target = point(nextNumber(), nextNumber())
                path.move(to: target)
                current = target
                start = target
                command = relative ? "l" : "L"
            case "L", "l":
                let target = point(nextNumber(), nextNumber())
                path.addLine(to: target)
                current = target
            case "H", "h":
                let x = nextNumber()
                current = CGPoint(x: relative ? current.x + x : x, y: current.y)
                path.addLine(to: current)
            case "V", "v":
                let y = nextNumber()
                current = CGPoint(x: current.x, y: relative ? current.y + y : y)
                path.addLine(to: current)
            case "C", "c":
                let control1 = point(nextNumber(), nextNumber())
                let control2 = point(nextNumber(), nextNumber())
                let target = point(nextNumber(), nextNumber())
                path.addCurve(to: target, control1: control1, control2: control2)
                current = target
            case "A", "a":
                let rx = abs(nextNumber())
                let ry = abs(nextNumber())
                let rotation = nextNumber() * .pi / 180
                let largeArc = nextNumber() != 0
                let sweep = nextNumber() != 0
                let target = point(nextNumber(), nextNumber())
                addArc(
                    to: &path, from: current, to: target, rx: rx, ry: ry,
                    rotation: rotation, largeArc: largeArc, sweep: sweep
                )
                current = target
            default:
                index += 1
            }
        }
        return path
    }

    private static func tokenize(_ data: String) -> [Token] {
        var tokens: [Token] = []
        let characters = Array(data)
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if character.isLetter && character != "e" && character != "E" {
                tokens.append(.command(character))
                index += 1
            } else if character.isNumber || character == "-" || character == "+" || character == "." {
                var text = String(character)
                var seenDot = character == "."
                var seenExponent = false
                index += 1
                while index < characters.count {
                    let next = characters[index]
                    if next.isNumber {
                        text.append(next)
                    } else if next == "." && !seenDot && !seenExponent {
                        seenDot = true
                        text.append(next)
                    } else if (next == "e" || next == "E") && !seenExponent {
                        seenExponent = true
                        text.append(next)
                    } else if (next == "-" || next == "+") && (text.last == "e" || text.last == "E") {
                        text.append(next)
                    } else {
                        break
                    }
                    index += 1
                }
                tokens.append(.number(CGFloat(Double(text) ?? 0)))
            } else {
                index += 1
            }
        }
        return tokens
    }

    /// Endpoint-to-center arc conversion from the SVG specification (F.6.5).
    private static func addArc(
        to path: inout Path,
        from p1: CGPoint,
        to p2: CGPoint,
        rx inputRX: CGFloat,
        ry inputRY: CGFloat,
        rotation phi: CGFloat,
        largeArc: Bool,
        sweep: Bool
    ) {
        guard inputRX > 0, inputRY > 0, p1 != p2 else {
            path.addLine(to: p2)
            return
        }
        var rx = inputRX
        var ry = inputRY
        let cosPhi = cos(phi)
        let sinPhi = sin(phi)
        let dx = (p1.x - p2.x) / 2
        let dy = (p1.y - p2.y) / 2
        let x1 = cosPhi * dx + sinPhi * dy
        let y1 = -sinPhi * dx + cosPhi * dy

        let lambda = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
        if lambda > 1 {
            rx *= sqrt(lambda)
            ry *= sqrt(lambda)
        }

        let numerator = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
        let denominator = rx * rx * y1 * y1 + ry * ry * x1 * x1
        let sign: CGFloat = largeArc != sweep ? 1 : -1
        let coefficient = sign * sqrt(max(0, numerator / denominator))
        let cxPrime = coefficient * rx * y1 / ry
        let cyPrime = coefficient * -ry * x1 / rx
        let cx = cosPhi * cxPrime - sinPhi * cyPrime + (p1.x + p2.x) / 2
        let cy = sinPhi * cxPrime + cosPhi * cyPrime + (p1.y + p2.y) / 2

        func angle(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
            atan2(ux * vy - uy * vx, ux * vx + uy * vy)
        }
        let startAngle = angle(1, 0, (x1 - cxPrime) / rx, (y1 - cyPrime) / ry)
        var delta = angle(
            (x1 - cxPrime) / rx, (y1 - cyPrime) / ry,
            (-x1 - cxPrime) / rx, (-y1 - cyPrime) / ry
        )
        if !sweep && delta > 0 {
            delta -= 2 * .pi
        } else if sweep && delta < 0 {
            delta += 2 * .pi
        }

        let transform = CGAffineTransform(translationX: cx, y: cy)
            .rotated(by: phi)
            .scaledBy(x: rx, y: ry)
        path.addArc(
            center: .zero,
            radius: 1,
            startAngle: .radians(Double(startAngle)),
            endAngle: .radians(Double(startAngle + delta)),
            clockwise: delta < 0,
            transform: transform
        )
    }
}

/// A path drawn in a 16 × 16 (or custom) view box and scaled to fit.
struct VectorShape: Shape {
    let path: Path
    var viewBox: CGFloat = 16

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / viewBox
        let offsetX = rect.minX + (rect.width - viewBox * scale) / 2
        let offsetY = rect.minY + (rect.height - viewBox * scale) / 2
        return path.applying(
            CGAffineTransform(translationX: offsetX, y: offsetY).scaledBy(x: scale, y: scale)
        )
    }
}

private enum IconPaths {
    static let archive = SVGPath.parse("M1 2h14v3H1V2Zm1 4h12v8H2V6Zm4 2v1.5h4V8H6Z")
    static let close = SVGPath.parse("m4 4 8 8m0-8-8 8")
    static let hash = SVGPath.parse(
        "M5.2 1h1.5l-.5 3H10l.5-3H12l-.5 3H14v1.5h-2.8l-.8 5H13V12h-2.8l-.5 3H8.2l.5-3H4.9l-.5 3H2.9l.5-3H1v-1.5h2.7l.8-5H2V4h2.8l.4-3zm.7 4.5-.8 5H9l.8-5H5.9z"
    )
    static let help = SVGPath.parse(
        "M8 1.5a6.5 6.5 0 1 1 0 13 6.5 6.5 0 0 1 0-13Zm-1.8 4.7A1.9 1.9 0 0 1 9.9 7c0 1.5-1.9 1.7-1.9 3.1m0 2.1h.01"
    )
    static let binBody = SVGPath.parse(
        "M3.4 5.2h9.2l-.7 8.2a1 1 0 0 1-1 .9H5.1a1 1 0 0 1-1-.9l-.7-8.2ZM5 1.7h6l.7 1.7H13v1H3v-1h1.3L5 1.7Z"
    )
    static let binArrows = SVGPath.parse(
        "M6.1 9.2A2.15 2.15 0 0 1 9.7 8.1l.55.65M9.9 11.4a2.15 2.15 0 0 1-3.6 1.05l-.55-.65"
    )
    static let binArrowHeads = SVGPath.parse(
        "m9.55 7.45 1.15 1.35-1.75.2.6-1.55ZM6.45 13.1 5.3 11.75l1.75-.2-.6 1.55Z"
    )
    static let pin: Path = {
        var path = Path()
        path.addLines([
            CGPoint(x: 5, y: 1.5), CGPoint(x: 11, y: 1.5), CGPoint(x: 9.6, y: 5.5),
            CGPoint(x: 12, y: 7.8), CGPoint(x: 12, y: 8.8), CGPoint(x: 8.8, y: 8.8),
            CGPoint(x: 8.8, y: 14), CGPoint(x: 8, y: 15), CGPoint(x: 7.2, y: 14),
            CGPoint(x: 7.2, y: 8.8), CGPoint(x: 4, y: 8.8), CGPoint(x: 4, y: 7.8),
            CGPoint(x: 6.4, y: 5.5),
        ])
        path.closeSubpath()
        return path
    }()
}

/// Every icon used by the popup. Custom GNOME icons are drawn from their
/// original SVG paths; GNOME stock icons map to the closest SF Symbols.
enum DeckIcon {
    case help, pause, clear, restoreAll, recycleBin, settings
    case archive, restore, hash, edit, pin(filled: Bool), delete
    case close, reset, keyboard
}

struct DeckIconView: View {
    let icon: DeckIcon
    var size: CGFloat = 16

    var body: some View {
        Group {
            switch icon {
            case .help:
                VectorShape(path: IconPaths.help)
                    .stroke(style: StrokeStyle(lineWidth: 1.4 * size / 16, lineCap: .round, lineJoin: .round))
            case .archive:
                VectorShape(path: IconPaths.archive)
            case .hash:
                VectorShape(path: IconPaths.hash)
            case .close:
                VectorShape(path: IconPaths.close)
                    .stroke(style: StrokeStyle(lineWidth: 1.5 * size / 16, lineCap: .round))
            case .recycleBin:
                ZStack {
                    VectorShape(path: IconPaths.binBody)
                        .stroke(style: StrokeStyle(lineWidth: 1.15 * size / 16, lineJoin: .round))
                    VectorShape(path: IconPaths.binArrows)
                        .stroke(style: StrokeStyle(lineWidth: 1.05 * size / 16, lineCap: .round, lineJoin: .round))
                    VectorShape(path: IconPaths.binArrowHeads)
                }
            case let .pin(filled):
                Group {
                    if filled {
                        VectorShape(path: IconPaths.pin)
                    } else {
                        VectorShape(path: IconPaths.pin)
                            .stroke(style: StrokeStyle(lineWidth: 1.4 * size / 16, lineCap: .round, lineJoin: .round))
                    }
                }
                .rotationEffect(.degrees(45))
            case .pause:
                symbol("pause.fill")
            case .clear:
                symbol("nosign")
            case .restoreAll:
                symbol("arrow.counterclockwise")
            case .settings:
                symbol("gearshape.fill")
            case .restore, .reset:
                symbol("arrow.uturn.backward")
            case .edit:
                symbol("pencil")
            case .delete:
                symbol("trash.fill")
            case .keyboard:
                symbol("keyboard")
            }
        }
        .frame(width: size, height: size)
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .fontWeight(.semibold)
            .padding(size * 0.06)
    }
}
