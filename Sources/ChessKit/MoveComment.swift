//
//  MoveComment.swift
//  ChessKit
//

import Foundation

/// The parts of a move's comment.
///
/// The library's studies write the Coach's text and the engine and game data in tags; what is outside them is the
/// user's own note (PGN_COMMENT_SPEC.md in the generator's repository):
///
///     <%AI Develops the knight.> <%stats eval: 0.45 [Nf6] Games: 1200 (W: 48% B: 46%)> My own note
///
/// Comments written before the tags hold the same data as plain text. It goes to ``stats`` as well, and what is left
/// over is the note.
public struct MoveComment: Equatable, Sendable {

  /// The Coach's text, in English.
  public var coach: String
  /// The engine and game data, as text.
  public var stats: String
  /// The user's own note, with any `[%…]` commands the comment holds.
  public var note: String
  /// Whether the comment uses the tags. Without them the data is written back as plain text.
  public private(set) var isTagged: Bool

  /// Whether `comment` uses the tags.
  public static func isTagged(_ comment: String) -> Bool {
    comment.contains("<%AI") || comment.contains("<%stats")
  }

  public init(_ comment: String) {
    isTagged = Self.isTagged(comment)
    coach = ""
    stats = ""
    guard !comment.isEmpty else {
      note = ""
      return
    }
    var rest = comment
    if isTagged {
      coach = Self.take("<%AI", from: &rest)
      stats = Self.take("<%stats", from: &rest)
    } else if Self.mayHoldData(comment) {
      stats = Self.takeData(from: &rest)
    }
    // Text with nothing taken out is kept exactly as it was.
    note = rest == comment ? comment : Self.tidied(rest)
  }

  /// The comment as written in a PGN.
  public var text: String {
    let parts = isTagged
      ? [coach.isEmpty ? "" : "<%AI \(coach)>", stats.isEmpty ? "" : "<%stats \(stats)>", note]
      : [stats, note]
    return parts.filter { !$0.isEmpty }.joined(separator: " ")
  }

  /// The comment with `newNote` as the user's note; the Coach's text and the data stay.
  public func replacingNote(with newNote: String) -> MoveComment {
    var result = self
    result.note = Self.sanitized(newNote)
    return result
  }

  // MARK: Merging

  /// One comment from two on the same move: one Coach text, one block of data, and both notes. `nil` when neither
  /// uses the tags: such comments are merged as plain text. With `secondIsNewer`, a corrected Coach text and newer data
  /// replace the first comment's.
  static func merged(_ first: String, _ second: String, secondIsNewer: Bool = false) -> String? {
    guard isTagged(first) || isTagged(second) else { return nil }
    if first == second { return first }
    var result = MoveComment(first)
    let other = MoveComment(second)
    result.isTagged = true

    // The Coach's text and the data describe the same thing, so they are taken from the same comment. The one that
    // only points to another line gives way to the one with the explanation.
    let otherIsBetter = (result.coach.isEmpty && !other.coach.isEmpty)
      || (result.pointsElsewhere && !other.pointsElsewhere && !other.coach.isEmpty)
      || (secondIsNewer && result.coach.isEmpty == other.coach.isEmpty && result.pointsElsewhere == other.pointsElsewhere)
    if otherIsBetter {
      result.coach = other.coach
      if !other.stats.isEmpty { result.stats = other.stats }
    } else if result.stats.isEmpty {
      result.stats = other.stats
    }

    var notes = result.note.components(separatedBy: " -- ").filter { !$0.isEmpty }
    for note in other.note.components(separatedBy: " -- ") where !note.isEmpty && !notes.contains(note) {
      notes.append(note)
    }
    result.note = notes.joined(separator: " -- ")
    return result.text
  }

  private var pointsElsewhere: Bool { stats.contains("(see --") }

  // MARK: Reading

  /// Takes every `tag` block out of `text`; returns the first one's content.
  private static func take(_ tag: String, from text: inout String) -> String {
    var content: String?
    var from = text.startIndex
    while let open = text.range(of: tag, range: from..<text.endIndex) {
      guard let close = text[open.upperBound...].firstIndex(of: ">"),
            text[open.upperBound].isWhitespace || open.upperBound == close else {
        from = open.upperBound
        continue
      }
      let inside = text[open.upperBound..<close].trimmingCharacters(in: .whitespacesAndNewlines)
      if content == nil, !inside.isEmpty { content = inside }
      let offset = text.distance(from: text.startIndex, to: open.lowerBound)
      text.replaceSubrange(open.lowerBound...close, with: " ")
      from = text.index(text.startIndex, offsetBy: offset)
    }
    return content ?? ""
  }

  /// The generator's data in a comment without tags (spec §3): the eval and its line, the game counts, the labels,
  /// where the move comes from, the opening's name, the pointer to another line, the end of the game. The next four, the
  /// draws in the game counts and the longer labels are the wordings of the library's versions before November 2026.
  /// "[$6]" is a second mark that merging two games wrote into the comment.
  private static let data = try! NSRegularExpression(pattern: [
    #"\beval:\s*#?-?\d+(?:\.\d+)?(?:\s*\[[^\]]*\])?"#,
    #"\bGames:\s*\d+\s*\(W:\s*\d+%\s*B:\s*\d+%(?:\s*D:\s*\d+%)?\)"#,
    #"\[(?:Punishing Trap!|Dangerous!|Dangerous Sideline!|Conversion line|Engine move: no human line|Engine Prep|All human moves pruned\. Extrapolating Engine line\.)\]"#,
    #"\(Human(?: prep)?:\s*[^)]+\)"#,
    #"\(overwhelming advantage(?:, continuing best line)?\)"#,
    #"\[[A-E]\d{2}\s+[^\]]+\]"#,
    #"\(see\s*--\s*[^)]+\)"#,
    #"\bGame Over\b(?::\s*(?:1-0|0-1|1/2-1/2))?"#,
    #"\(Autopilot\)"#,
    #"\(Advantage stop:\s*[^)]+\)"#,
    #"\bEnd of DB\."#,
    #"\bno games in database\. continuing best line\."#,
    #"\[\$[1-9]\]"#,
  ].joined(separator: "|"))

  /// A quick check before the expression runs: most comments of imported studies hold none of it.
  private static func mayHoldData(_ comment: String) -> Bool {
    comment.contains("eval:") || comment.contains("Games:") || comment.contains("[") || comment.contains("(see")
      || comment.contains("(Human") || comment.contains("(overwhelming") || comment.contains("Game Over")
      || comment.contains("(Autopilot)") || comment.contains("(Advantage stop:") || comment.contains("End of DB.")
      || comment.contains("no games in database.")
  }

  private static func takeData(from text: inout String) -> String {
    let whole = text as NSString
    let matches = data.matches(in: text, range: NSRange(location: 0, length: whole.length))
    guard !matches.isEmpty else { return "" }
    var found: [String] = []
    var rest = ""
    var end = 0
    for match in matches {
      let piece = whole.substring(with: match.range)
      if !found.contains(piece) { found.append(piece) }
      rest += whole.substring(with: NSRange(location: end, length: match.range.location - end)) + " "
      end = NSMaxRange(match.range)
    }
    text = rest + whole.substring(from: end)
    return found.joined(separator: " ")
  }

  /// `text` without the double spaces, and the ` -- ` of a merge, left where something was taken out.
  private static func tidied(_ text: String) -> String {
    var words = text.split(whereSeparator: \.isWhitespace)
    while words.first == "--" { words.removeFirst() }
    while words.last == "--" { words.removeLast() }
    var kept: [Substring] = []
    for word in words where !(word == "--" && kept.last == "--") { kept.append(word) }
    return kept.joined(separator: " ")
  }

  /// A note that can't end the comment or start a tag.
  private static func sanitized(_ note: String) -> String {
    note.replacingOccurrences(of: "{", with: "(")
      .replacingOccurrences(of: "}", with: ")")
      .replacingOccurrences(of: "<%", with: "<")
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }
}
