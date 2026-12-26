import Foundation

/// 轻量 LaTeX 美化：把常见的 $...$ / $$...$$ 公式转成可读的 Unicode 数学文本。
/// 不是完整排版引擎，只处理分式、根号、上下标、希腊字母和常用符号。
func renderMath(in text: String) -> String {
    var s = text
    s = replaceMathBlocks(in: s)
    s = replaceInlineMath(in: s)
    return s
}

private func replaceMathBlocks(in text: String) -> String {
    let pattern = "(?s)\\$\\$(.+?)\\$\\$"
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
    let ns = NSMutableString(string: text)
    let matches = regex.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length))
    for m in matches.reversed() {
        guard m.numberOfRanges > 1, let r = Range(m.range(at: 1), in: text) else { continue }
        let expr = String(text[r])
        let converted = convertMath(expr)
        ns.replaceCharacters(in: m.range, with: "\n\(converted)\n")
    }
    return ns as String
}

private func replaceInlineMath(in text: String) -> String {
    let pattern = "(?<!\\$)\\$(?!\\$)([^$\\n]+?)\\$(?!\\$)"
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
    let ns = NSMutableString(string: text)
    let matches = regex.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length))
    for m in matches.reversed() {
        guard m.numberOfRanges > 1, let r = Range(m.range(at: 1), in: text) else { continue }
        let expr = String(text[r])
        guard looksLikeMath(expr) else { continue }
        ns.replaceCharacters(in: m.range, with: convertMath(expr))
    }
    return ns as String
}

private func looksLikeMath(_ s: String) -> Bool {
    let t = s.trimmingCharacters(in: .whitespaces)
    guard !t.isEmpty else { return false }
    if t.contains("\\") || t.contains("^") || t.contains("_") || t.contains("{") || t.contains("=") { return true }
    let letters = t.unicodeScalars.filter { CharacterSet.letters.contains($0) }
    return !letters.isEmpty && !t.contains(" ")
}

private let mathCommands: [String: String] = [
    "alpha": "α", "beta": "β", "gamma": "γ", "delta": "δ", "epsilon": "ε", "varepsilon": "ε",
    "zeta": "ζ", "eta": "η", "theta": "θ", "iota": "ι", "kappa": "κ", "lambda": "λ",
    "mu": "μ", "nu": "ν", "xi": "ξ", "pi": "π", "rho": "ρ", "sigma": "σ", "tau": "τ",
    "upsilon": "υ", "phi": "φ", "varphi": "φ", "chi": "χ", "psi": "ψ", "omega": "ω",
    "Gamma": "Γ", "Delta": "Δ", "Theta": "Θ", "Lambda": "Λ", "Xi": "Ξ", "Pi": "Π",
    "Sigma": "Σ", "Phi": "Φ", "Psi": "Ψ", "Omega": "Ω",
    "times": "×", "cdot": "·", "div": "÷", "pm": "±", "mp": "∓",
    "le": "≤", "leq": "≤", "ge": "≥", "geq": "≥", "ne": "≠", "neq": "≠", "approx": "≈",
    "equiv": "≡", "sim": "∼", "propto": "∝", "infty": "∞",
    "to": "→", "rightarrow": "→", "leftarrow": "←", "leftrightarrow": "↔", "Rightarrow": "⇒",
    "sum": "∑", "prod": "∏", "int": "∫", "partial": "∂", "nabla": "∇",
    "angle": "∠", "triangle": "△", "perp": "⊥", "parallel": "∥", "degree": "°", "circ": "∘",
    "sin": "sin", "cos": "cos", "tan": "tan", "cot": "cot", "sec": "sec", "csc": "csc",
    "log": "log", "ln": "ln", "lim": "lim", "max": "max", "min": "min",
    "in": "∈", "notin": "∉", "subset": "⊂", "subseteq": "⊆", "cup": "∪", "cap": "∩",
    "forall": "∀", "exists": "∃", "emptyset": "∅", "therefore": "∴", "because": "∵",
    "cdots": "…", "ldots": "…", "dots": "…", "quad": " ", "qquad": " ",
    "left": "", "right": "", "displaystyle": "", "limits": "", "overline": "", "vec": ""
]

private func convertMath(_ raw: String) -> String {
    var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    s = s.replacingOccurrences(of: "\\\\begin\\{[^}]*\\}", with: "", options: .regularExpression)
    s = s.replacingOccurrences(of: "\\\\end\\{[^}]*\\}", with: "", options: .regularExpression)
    for cmd in ["text", "mathrm", "mathbf", "mathit", "operatorname", "textbf"] {
        s = s.replacingOccurrences(of: "\\\\\(cmd)\\s*\\{([^{}]*)\\}", with: "$1", options: .regularExpression)
    }
    for _ in 0..<4 {
        let next = s.replacingOccurrences(of: "\\\\frac\\s*\\{([^{}]*)\\}\\s*\\{([^{}]*)\\}", with: "($1)/($2)", options: .regularExpression)
        if next == s { break }
        s = next
    }
    s = s.replacingOccurrences(of: "\\\\sqrt\\s*\\[([^\\]]*)\\]\\s*\\{([^{}]*)\\}", with: "$1√($2)", options: .regularExpression)
    s = s.replacingOccurrences(of: "\\\\sqrt\\s*\\{([^{}]*)\\}", with: "√($1)", options: .regularExpression)
    s = s.replacingOccurrences(of: "\\\\sqrt\\s+([a-zA-Z0-9])", with: "√$1", options: .regularExpression)
    s = replaceScripts(s, marker: "^", supers: true)
    s = replaceScripts(s, marker: "_", supers: false)
    if let regex = try? NSRegularExpression(pattern: "\\\\([a-zA-Z]+)\\s?") {
        let ns = NSMutableString(string: s)
        let text = s
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length))
        for m in matches.reversed() {
            guard let r = Range(m.range(at: 1), in: text) else { continue }
            let name = String(text[r])
            let rep = mathCommands[name] ?? ""
            ns.replaceCharacters(in: m.range, with: rep)
        }
        s = ns as String
    }
    s = s.replacingOccurrences(of: "\\\\,", with: " ")
    s = s.replacingOccurrences(of: "\\\\;", with: " ")
    s = s.replacingOccurrences(of: "\\\\!", with: "")
    s = s.replacingOccurrences(of: "\\\\ ", with: " ")
    s = s.replacingOccurrences(of: "\\\\{", with: "{")
    s = s.replacingOccurrences(of: "\\\\}", with: "}")
    s = s.replacingOccurrences(of: "\\\\", with: " ")
    s = s.replacingOccurrences(of: "&", with: " ")
    s = s.replacingOccurrences(of: "{", with: "")
    s = s.replacingOccurrences(of: "}", with: "")
    s = s.replacingOccurrences(of: "  ", with: " ")
    return s.trimmingCharacters(in: .whitespacesAndNewlines)
}

private func replaceScripts(_ text: String, marker: String, supers: Bool) -> String {
    let escaped = NSRegularExpression.escapedPattern(for: marker)
    let pattern = escaped + "\\s*(?:\\{([^{}]*)\\}|([A-Za-z0-9+\\(\\-\\)]))"
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
    let ns = NSMutableString(string: text)
    let matches = regex.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length))
    for m in matches.reversed() {
        var content = ""
        if m.range(at: 1).location != NSNotFound, let r = Range(m.range(at: 1), in: text) { content = String(text[r]) }
        else if m.range(at: 2).location != NSNotFound, let r = Range(m.range(at: 2), in: text) { content = String(text[r]) }
        guard !content.isEmpty else { continue }
        let converted = convertScript(content, supers: supers)
        ns.replaceCharacters(in: m.range, with: converted)
    }
    return ns as String
}

private func convertScript(_ s: String, supers: Bool) -> String {
    let supMap: [Character: Character] = ["0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴", "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹", "+": "⁺", "-": "⁻", "=": "⁼", "(": "⁽", ")": "⁾", "n": "ⁿ", "i": "ⁱ", "x": "ˣ"]
    let subMap: [Character: Character] = ["0": "₀", "1": "₁", "2": "₂", "3": "₃", "4": "₄", "5": "₅", "6": "₆", "7": "₇", "8": "₈", "9": "₉", "+": "₊", "-": "₋", "=": "₌", "(": "₍", ")": "₎", "n": "ₙ", "i": "ᵢ", "x": "ₓ"]
    let map = supers ? supMap : subMap
    var out = ""
    for ch in s {
        guard let mapped = map[ch] else {
            return supers ? "^(\(s))" : "_(\(s))"
        }
        out.append(mapped)
    }
    return out
}
