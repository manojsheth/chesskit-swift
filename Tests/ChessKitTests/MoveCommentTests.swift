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
