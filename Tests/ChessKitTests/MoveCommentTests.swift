//
//  MoveCommentTests.swift
//  ChessKitTests
//

@testable import ChessKit
import Testing

struct MoveCommentTests {

  private let full = "<%AI Reinforces the knight.> <%stats eval: 0.38 [Qf6 c3] (Human: 52% of 1600/1800 rated, 71% of masters)> Watch out for Bxe3!"

  @Test func threeParts() {
    let comment = MoveComment(full)
    #expect(comment.coach == "Reinforces the knight.")
    #expect(comment.stats == "eval: 0.38 [Qf6 c3] (Human: 52% of 1600/1800 rated, 71% of masters)")
    #expect(comment.note == "Watch out for Bxe3!")
    #expect(comment.text == full)
  }

  @Test func theNoteCanBeAnywhere() {
    let comment = MoveComment("Mine <%AI A.> and <%stats Games: 10 (W: 40% B: 50%)> more")
    #expect(comment.coach == "A.")
    #expect(comment.note == "Mine and more")
    #expect(comment.text == "<%AI A.> <%stats Games: 10 (W: 40% B: 50%)> Mine and more")
  }

  @Test(arguments: ["", "A plain note", "  spaces   stay  ", "a > b, a < b", "[%rb] Most played", "Score [1-0] (see page 4)",
                    "two\nlines", "a -- b", "good eval: better"])
  func plainTextIsTheNoteAsItWas(text: String) {
    let comment = MoveComment(text)
    #expect(comment.note == text)
    #expect(comment.coach.isEmpty && comment.stats.isEmpty && !comment.isTagged)
    #expect(comment.text == text)
  }

  @Test func untaggedDataIsNotANote() {
    #expect(MoveComment("[B02 Alekhine Defense]").stats == "[B02 Alekhine Defense]")
    #expect(MoveComment("[B02 Alekhine Defense]").note.isEmpty)
    let old = MoveComment("eval: -0.20 [Nf6 e5] (Human prep: 12% of masters) -- my idea")
    #expect(old.stats == "eval: -0.20 [Nf6 e5] (Human prep: 12% of masters)")
    #expect(old.note == "my idea")
    #expect(!old.isTagged)
    #expect(old.text == "eval: -0.20 [Nf6 e5] (Human prep: 12% of masters) my idea")
  }

  /// The wordings of the library's versions before November 2026.
  @Test(arguments: [
    "Games: 18333451 (W: 49% B: 46% D: 3%)", "Games: 70 (W: 42% B: 54% D: 2%) [Dangerous Sideline!]",
    "eval: -1.85 [cxd4 Nxf4] (overwhelming advantage, continuing best line)",
    "eval: #-1 (overwhelming advantage, continuing best line) Game Over: 0-1", "eval: #1 Game Over: 1-0", "Game Over: 1/2-1/2",
    "no games in database. continuing best line. eval: -1.36", "(Autopilot)", "eval: -0.04 End of DB.",
    "eval: 1.72 [Bg7 Nc3] (Advantage stop: Eval +1.72, Mat +1)", "eval: #1 (Advantage stop: Eval +100.00, Mat +-3) Game Over: 1-0",
  ])
  func olderDataIsNotANoteEither(text: String) {
    let comment = MoveComment(text)
    #expect(comment.note.isEmpty)
    #expect(comment.stats == text)
    #expect(MoveComment(text + " my idea").note == "my idea")
    #expect(MoveComment.merged(text, "<%AI New.> <%stats eval: 0.1>", secondIsNewer: true) == "<%AI New.> <%stats eval: 0.1>")
  }

  @Test func brokenTagsAreText() {
    #expect(MoveComment("<%AI never closed").note == "<%AI never closed")
    #expect(MoveComment("<%AIR quality>").note == "<%AIR quality>")
    #expect(MoveComment("<%AI> x").coach.isEmpty)
  }

  @Test func aNewNoteKeepsTheRestAndCantBreakThePGN() throws {
    let edited = MoveComment(full).replacingNote(with: " {see} <%AI fake> ")
    #expect(edited.text == "<%AI Reinforces the knight.> <%stats eval: 0.38 [Qf6 c3] (Human: 52% of 1600/1800 rated, 71% of masters)> (see) <AI fake>")
    #expect(MoveComment(edited.text) == edited)
    let game = try PGNParser.parse(pgn: "1. e4 {\(edited.text)} e5 *")
    #expect(try PGNParser.parse(pgn: game.pgn) == game)
    #expect(game.pgn.contains(edited.text))
    #expect(MoveComment(full).replacingNote(with: "").text.hasSuffix("masters)>"))
  }

  // MARK: Merging

  @Test func mergingKeepsOneCoachTextOneBlockOfDataAndBothNotes() {
    let a = "<%AI A.> <%stats eval: 0.1> mine"
    let b = "<%AI B.> <%stats eval: 0.2> yours"
    #expect(MoveComment.merged(a, b) == "<%AI A.> <%stats eval: 0.1> mine -- yours")
    #expect(MoveComment.merged(a, a) == a)
    #expect(MoveComment.merged(MoveComment.merged(a, b)!, b) == "<%AI A.> <%stats eval: 0.1> mine -- yours")
    #expect(MoveComment.merged("mine", b) == "<%AI B.> <%stats eval: 0.2> mine -- yours")
    #expect(MoveComment.merged("eval: 0.5 [e5]", b) == "<%AI B.> <%stats eval: 0.2> yours")
    #expect(MoveComment.merged(b, "eval: 0.5 [e5] old") == "<%AI B.> <%stats eval: 0.2> yours -- old")
    #expect(MoveComment.merged("plain", "text") == nil)
  }

  @Test func anExplanationBeatsAPointerToAnotherLine() {
    let pointer = "<%AI Transposes to another line already covered in this study.> <%stats Games: 5 (W: 40% B: 40%) (see -- 8/8/8/8/8/8/8/8 w - -)>"
    let real = "<%AI Real.> <%stats Games: 5 (W: 40% B: 40%)>"
    #expect(MoveComment.merged(pointer, real) == real)
    #expect(MoveComment.merged(real, pointer) == real)
  }

  /// A study updated by merging: the newer version's text and data replace the older ones, the notes stay.
  @Test func aNewerVersionsTextWins() throws {
    let old = "<%AI A.> <%stats eval: 0.1> mine"
    let new = "<%AI B.> <%stats eval: 0.2>"
    #expect(MoveComment.merged(old, new, secondIsNewer: true) == "<%AI B.> <%stats eval: 0.2> mine")
    #expect(MoveComment.merged(old, "<%AI B.>", secondIsNewer: true) == "<%AI B.> <%stats eval: 0.1> mine")
    #expect(MoveComment.merged(old, "<%stats eval: 0.2>", secondIsNewer: true) == old)
    #expect(MoveComment.merged("<%stats eval: 0.1> mine", "<%stats eval: 0.2>", secondIsNewer: true) == "<%stats eval: 0.2> mine")
    let pointer = "<%AI Transposes to another line already covered in this study.> <%stats (see -- 8/8/8/8/8/8/8/8 w - -)>"
    #expect(MoveComment.merged(old, pointer, secondIsNewer: true) == old)
    #expect(MoveComment.merged(pointer, new, secondIsNewer: true) == new)

    var study = try PGNParser.parse(pgn: "1. e4 {\(old)} e5 (1... c5 {mine too}) *")
    let update = try PGNParser.parse(pgn: "1. e4 {\(new)} e5 {<%AI New.>} *")
    try PGNParser.merge(source: update, into: &study, sourceIsNewer: true)
    #expect(study.pgn.contains("1. e4 {<%AI B.> <%stats eval: 0.2> mine} e5 {<%AI New.>} (1... c5 {mine too})"))
  }

  /// Two versions that mark a move differently: the study keeps its mark, and no "[$6]" becomes the user's note.
  @Test func aDifferentMarkIsNotANote() throws {
    func game(_ mark: Move.Assessment, _ comment: String) throws -> Game {
      var game = try PGNParser.parse(pgn: "1. e4 *")
      game.annotate(moveAt: game.moves.future(for: game.moves.startIndex)[0], assessment: mark, comment: comment)
      return game
    }
    func merged(_ comment: String, _ other: String, isUpdate: Bool = false) throws -> Move? {
      var study = try game(.mistake, comment)
      try PGNParser.merge(source: game(.dubious, other), into: &study, sourceIsNewer: isUpdate)
      return study.moves[study.moves.future(for: study.moves.startIndex)[0]]
    }
    let updated = try merged("eval: 0.1 mine", "<%AI B.> <%stats eval: 0.2>", isUpdate: true)
    #expect(updated?.assessment == .mistake)
    #expect(updated?.comment == "<%AI B.> <%stats eval: 0.2> mine")
    #expect(try merged("", "", isUpdate: true)?.comment == "")

    // Two studies merged: the same where there are tags; without them the text is written as before, but isn't a note.
    #expect(try merged("<%AI A.>", "<%AI B.>")?.comment == "<%AI A.>")
    #expect(try merged("mine", "")?.comment == "mine [$6]")
    #expect(MoveComment("mine [$6]").note == "mine")
    // One written by an earlier merge goes with the older data.
    #expect(MoveComment.merged("eval: 0.1 [Nf6] [$6]", "<%AI B.> <%stats eval: 0.2>", secondIsNewer: true) == "<%AI B.> <%stats eval: 0.2>")
  }

  @Test func gamesWithTheSameMovesMergeByPart() throws {
    let pgn = """
      [Event "a"]

      1. e4 {<%AI A.> <%stats eval: 0.1 [e5]> mine} e5 *

      [Event "b"]

      1. e4 {<%AI B.> <%stats eval: 0.2 [c5]> yours} c5 *
      """
    let game = try PGNParser.parsePotentialMultipleGames(pgn: pgn).mergedGame
    let e4 = try #require(game.moves.variations(for: game.moves.startIndex).first)
    #expect(game.moves[e4]?.comment == "<%AI A.> <%stats eval: 0.1 [e5]> mine -- yours")
  }

  @Test func makingAMoveAgainMergesByPart() throws {
    var game = try PGNParser.parse(pgn: "1. e4 {<%AI A.> mine} *")
    let start = game.moves.startIndex
    let e4 = try #require(game.moves.variations(for: start).first)
    var move = try #require(game.moves[e4])
    move.comment = "<%AI B.> <%stats eval: 0.2>"
    game.make(move: move, from: start)
    #expect(game.moves[e4]?.comment == "<%AI A.> <%stats eval: 0.2> mine")
  }
}
